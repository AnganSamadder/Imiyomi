#!/bin/bash
set -euo pipefail

scripts_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
test_script="${scripts_dir}/test.sh"
unit_test_script="${scripts_dir}/test-unit.sh"
timeout_runner="${scripts_dir}/run-with-timeout.sh"
session_supervisor="${scripts_dir}/session_supervisor.py"
session_supervisor_tests="${scripts_dir}/Tests/session-supervisor-tests.py"

# These contracts create their own explicit artifact-safety states. A job-level
# producer state must not change ordinary fixture semantics; preserve any parent
# supervisor latch so nested safety failures still propagate to its owner.
unset IOS_ARTIFACT_SAFETY_STATE

fail() {
  echo "FAIL: $*" >&2
  exit 1
}

assert_process_not_live() {
  local process_id="$1"
  local description="$2"
  local process_state

  process_state="$(/bin/ps -o stat= -p "${process_id}" | tr -d ' ' || true)"
  if [[ -n "${process_state}" && "${process_state}" != Z* ]]; then
    fail "${description} ${process_id} survived exact-session cleanup in state ${process_state}"
  fi
}

assert_process_live_with_identity() {
  local process_id="$1"
  local expected_session_id="$2"
  local expected_process_group_id="$3"
  local description="$4"
  local process_identity
  local actual_session_id
  local actual_process_group_id
  local process_state

  process_identity="$(python3 - "${process_id}" 2>/dev/null <<'PY' || true
import os
import sys

process_id = int(sys.argv[1])
print(os.getsid(process_id), os.getpgid(process_id))
PY
)"
  read -r actual_session_id actual_process_group_id _ <<<"${process_identity}"
  process_state="$(/bin/ps -o stat= -p "${process_id}" 2>/dev/null | tr -d ' ' || true)"
  if [[ ! "${actual_session_id:-}" =~ ^[0-9]+$ ]] ||
    [[ ! "${actual_process_group_id:-}" =~ ^[0-9]+$ ]] ||
    [[ -z "${process_state:-}" ]] ||
    [[ "${process_state}" == Z* ]] ||
    [[ "${actual_session_id}" != "${expected_session_id}" ]] ||
    [[ "${actual_process_group_id}" != "${expected_process_group_id}" ]]; then
    fail "${description} ${process_id} was not live with expected SID ${expected_session_id} and PGID ${expected_process_group_id}: identity=${process_identity:-missing} state=${process_state:-missing}"
  fi
}

assert_session_has_no_live_members() {
  local session_id="$1"
  local description="$2"

  if ! PYTHONDONTWRITEBYTECODE=1 python3 - "${session_supervisor}" "${session_id}" <<'PY'
import importlib.util
from pathlib import Path
import sys
import time

supervisor_path = Path(sys.argv[1]).resolve()
session_id = int(sys.argv[2])
specification = importlib.util.spec_from_file_location(
    "wanikani_session_supervisor_contract",
    supervisor_path,
)
if specification is None or specification.loader is None:
    raise SystemExit("unable to load session supervisor")
supervisor = importlib.util.module_from_spec(specification)
specification.loader.exec_module(supervisor)
members = supervisor.inspect_until_stable(
    session_id,
    deadline=time.monotonic() + 6,
)
if members:
    raise SystemExit(f"session {session_id} retained live members: {members}")
PY
  then
    fail "${description} session ${session_id} retained live members"
  fi
}

terminate_recorded_fixture_group() {
  local session_id="$1"
  local process_id="$2"
  local process_group_id="$3"
  local caller_session_id="$4"
  local caller_process_group_id="$5"

  PYTHONDONTWRITEBYTECODE=1 python3 - \
    "${session_supervisor}" \
    "${session_id}" \
    "${process_id}" \
    "${process_group_id}" \
    "${caller_session_id}" \
    "${caller_process_group_id}" <<'PY'
import importlib.util
from pathlib import Path
import signal
import sys

supervisor_path = Path(sys.argv[1]).resolve()
session_id, process_id, process_group_id, caller_session_id, caller_process_group_id = map(
    int,
    sys.argv[2:],
)
if (
    session_id <= 1
    or process_id <= 1
    or process_group_id <= 1
    or process_group_id in {caller_session_id, caller_process_group_id}
):
    raise SystemExit(0)
specification = importlib.util.spec_from_file_location(
    "wanikani_fixture_cleanup",
    supervisor_path,
)
if specification is None or specification.loader is None:
    raise SystemExit(0)
supervisor = importlib.util.module_from_spec(specification)
specification.loader.exec_module(supervisor)
supervisor.signal_recorded_session_if_owned(
    owned_session_id=session_id,
    anchor_process_id=process_id,
    anchor_process_group_id=process_group_id,
    forbidden_session_ids={caller_session_id},
    forbidden_group_ids={caller_process_group_id},
    signal_number=signal.SIGKILL,
)
PY
}

terminate_recorded_fixture_process() {
  local session_id="$1"
  local process_id="$2"
  local process_group_id="$3"

  python3 - "${session_id}" "${process_id}" "${process_group_id}" <<'PY'
import os
import signal
import sys

session_id, process_id, process_group_id = map(int, sys.argv[1:])
if process_id <= 1:
    raise SystemExit(0)
try:
    if os.getsid(process_id) != session_id or os.getpgid(process_id) != process_group_id:
        raise SystemExit(0)
    os.kill(process_id, signal.SIGKILL)
except (ProcessLookupError, PermissionError):
    pass
PY
}

assert_contains() {
  local file="$1"
  local pattern="$2"
  rg -q "${pattern}" "${file}" || fail "${file} does not contain ${pattern}"
}

for script in "${test_script}" "${unit_test_script}"; do
  assert_contains "${script}" 'IOS_DERIVED_DATA_PATH'
  assert_contains "${script}" 'IOS_RESULT_BUNDLE'
  assert_contains "${script}" 'IOS_TEST_OUTPUT_LOG'
  assert_contains "${script}" 'IOS_FIXTURE_STORE_PATH'
  assert_contains "${script}" 'IOS_SIMULATOR_UDID'

  if rg -q 'pkill' "${script}"; then
    fail "${script} must never terminate processes by a broad pattern"
  fi
done
assert_contains "${unit_test_script}" 'WANIKANI_IOS_UNIT_TEST_ORCHESTRATED'
assert_contains "${unit_test_script}" 'IOS_TEST_ORCHESTRATION_BUDGET_SECONDS'

[[ -x "${timeout_runner}" ]] || fail "missing executable process-group timeout runner"
[[ -f "${session_supervisor}" ]] || fail "missing shared process-session supervisor"
for process_script in "${timeout_runner}" "${session_supervisor}"; do
  if rg -q 'pkill' "${process_script}"; then
    fail "${process_script} must never terminate processes by a broad pattern"
  fi
done
assert_contains "${timeout_runner}" 'kill_verification_seconds=5'
assert_contains "${timeout_runner}" 'session_supervisor.py'
assert_contains "${session_supervisor}" 'start_new_session=True'
assert_contains "${session_supervisor}" '\["/bin/ps", "-axo", "pid=,pgid=,stat="\]'
assert_contains "${session_supervisor}" 'get_session_id=os.getsid'
assert_contains "${session_supervisor}" 'get_process_group_id=os.getpgid'
assert_contains "${session_supervisor}" 'read -r -u "\$command_gate_fd" command_gate'
assert_contains "${session_supervisor}" 'eval "exec \$\{command_gate_fd\}<&-"'
assert_contains "${session_supervisor}" 'set -o pipefail'
assert_contains "${session_supervisor}" 'process inspection deadline expired'

PYTHONDONTWRITEBYTECODE=1 python3 "${session_supervisor_tests}"

temporary_dir="$(cd "$(mktemp -d)" && pwd -P)"
unrelated_pid=""
unrelated_pgid=""
unrelated_sid=""
term_resistant_pid=""
term_resistant_pgid=""
term_resistant_sid=""
detached_child_pid=""
detached_child_pgid=""
detached_child_state=""
guard_resistant_pid=""
guard_resistant_pgid=""
guard_session_id=""
signal_fixture_pid=""
signal_fixture_session_id=""
signal_fixture_state=""
signal_runner_pid=""
signal_runner_pgid=""
signal_runner_sid=""
escaped_process_pid=""
escaped_process_pgid=""
escaped_process_sid=""
nested_child_pid=""
nested_child_pgid=""
nested_child_sid=""
test_shell_pgid="$(ps -o pgid= -p $$ | tr -d ' ')"
test_shell_session_id="$(python3 -c 'import os; print(os.getsid(0))')"
cleanup() {
  if [[ ! "${detached_child_pgid}" =~ ^[0-9]+$ ]] &&
    [[ -n "${detached_child_state}" && -s "${detached_child_state}" ]]; then
    read -r detached_session_id detached_child_pid detached_child_pgid \
      <"${detached_child_state}"
  fi
  if [[ ! "${signal_fixture_session_id}" =~ ^[0-9]+$ ]] &&
    [[ -n "${signal_fixture_state}" && -s "${signal_fixture_state}" ]]; then
    read -r signal_fixture_session_id signal_fixture_pid <"${signal_fixture_state}"
  fi
  if [[ "${term_resistant_sid}" =~ ^[0-9]+$ ]] &&
    [[ "${term_resistant_pid}" =~ ^[0-9]+$ ]] &&
    [[ "${term_resistant_pgid}" =~ ^[0-9]+$ ]]; then
    terminate_recorded_fixture_group \
      "${term_resistant_sid}" \
      "${term_resistant_pid}" \
      "${term_resistant_pgid}" \
      "${test_shell_session_id}" \
      "${test_shell_pgid}" || true
  fi
  if [[ "${detached_session_id:-}" =~ ^[0-9]+$ ]] &&
    [[ "${detached_child_pid}" =~ ^[0-9]+$ ]] &&
    [[ "${detached_child_pgid}" =~ ^[0-9]+$ ]]; then
    terminate_recorded_fixture_group \
      "${detached_session_id}" \
      "${detached_child_pid}" \
      "${detached_child_pgid}" \
      "${test_shell_session_id}" \
      "${test_shell_pgid}" || true
  fi
  if [[ "${guard_session_id}" =~ ^[0-9]+$ ]] &&
    [[ "${guard_resistant_pid}" =~ ^[0-9]+$ ]] &&
    [[ "${guard_resistant_pgid}" =~ ^[0-9]+$ ]]; then
    terminate_recorded_fixture_group \
      "${guard_session_id}" \
      "${guard_resistant_pid}" \
      "${guard_resistant_pgid}" \
      "${test_shell_session_id}" \
      "${test_shell_pgid}" || true
    terminate_recorded_fixture_group \
      "${guard_session_id}" \
      "${guard_session_id}" \
      "${guard_session_id}" \
      "${test_shell_session_id}" \
      "${test_shell_pgid}" || true
  fi
  if [[ "${signal_fixture_session_id}" =~ ^[0-9]+$ ]] &&
    [[ "${signal_fixture_pid}" =~ ^[0-9]+$ ]]; then
    terminate_recorded_fixture_group \
      "${signal_fixture_session_id}" \
      "${signal_fixture_pid}" \
      "${signal_fixture_session_id}" \
      "${test_shell_session_id}" \
      "${test_shell_pgid}" || true
  fi
  if [[ "${signal_runner_sid}" =~ ^[0-9]+$ ]] &&
    [[ "${signal_runner_pid}" =~ ^[0-9]+$ ]] &&
    [[ "${signal_runner_pgid}" =~ ^[0-9]+$ ]]; then
    terminate_recorded_fixture_process \
      "${signal_runner_sid}" \
      "${signal_runner_pid}" \
      "${signal_runner_pgid}" || true
    wait "${signal_runner_pid}" >/dev/null 2>&1 || true
  fi
  if [[ "${unrelated_sid}" =~ ^[0-9]+$ ]] &&
    [[ "${unrelated_pid}" =~ ^[0-9]+$ ]] &&
    [[ "${unrelated_pgid}" =~ ^[0-9]+$ ]]; then
    terminate_recorded_fixture_process \
      "${unrelated_sid}" \
      "${unrelated_pid}" \
      "${unrelated_pgid}" || true
    wait "${unrelated_pid}" >/dev/null 2>&1 || true
  fi
  if [[ "${escaped_process_sid}" =~ ^[0-9]+$ ]] &&
    [[ "${escaped_process_pid}" =~ ^[0-9]+$ ]] &&
    [[ "${escaped_process_pgid}" =~ ^[0-9]+$ ]]; then
    terminate_recorded_fixture_process \
      "${escaped_process_sid}" \
      "${escaped_process_pid}" \
      "${escaped_process_pgid}" || true
  fi
  if [[ "${nested_child_sid}" =~ ^[0-9]+$ ]] &&
    [[ "${nested_child_pid}" =~ ^[0-9]+$ ]] &&
    [[ "${nested_child_pgid}" =~ ^[0-9]+$ ]]; then
    terminate_recorded_fixture_process \
      "${nested_child_sid}" \
      "${nested_child_pid}" \
      "${nested_child_pgid}" || true
  fi
  find "${temporary_dir}" -depth -delete
}
trap cleanup EXIT

sleep 120 &
unrelated_pid=$!
unrelated_sid="$(python3 -c 'import os, sys; print(os.getsid(int(sys.argv[1])))' "${unrelated_pid}")"
unrelated_pgid="$(python3 -c 'import os, sys; print(os.getpgid(int(sys.argv[1])))' "${unrelated_pid}")"

term_resistant_state="${temporary_dir}/term-resistant-state"
set +e
IOS_TEST_TERMINATION_GRACE_SECONDS=1 \
  "${timeout_runner}" 1 "${temporary_dir}/timeout.log" "Fixture test" bash -c '
    state_file="$1"
    ready_file="${state_file}.ready"
    python3 -c '\''
import pathlib
import signal
import sys

signal.signal(signal.SIGTERM, signal.SIG_IGN)
signal.signal(signal.SIGHUP, signal.SIG_IGN)
pathlib.Path(sys.argv[1]).touch()
signal.pause()
'\'' "${ready_file}" &
    resistant_pid=$!
    while [[ ! -e "${ready_file}" ]]; do sleep 0.01; done
    resistant_pgid="$(ps -o pgid= -p "${resistant_pid}" | tr -d " ")"
    resistant_sid="$(python3 -c '\''import os, sys; print(os.getsid(int(sys.argv[1])))'\'' "${resistant_pid}")"
    printf "%s %s %s\n" "${resistant_sid}" "${resistant_pid}" "${resistant_pgid}" >"${state_file}"
    wait "${resistant_pid}"
  ' _ "${term_resistant_state}" >/dev/null 2>&1
timeout_status=$?
set -e

[[ -s "${term_resistant_state}" ]] || fail "TERM-resistant descendant did not publish its identity"
read -r term_resistant_sid term_resistant_pid term_resistant_pgid <"${term_resistant_state}"

[[ "${timeout_status}" -eq 143 ]] || fail "timed-out command returned ${timeout_status}, expected 143"
assert_process_live_with_identity \
  "${unrelated_pid}" "${unrelated_sid}" "${unrelated_pgid}" \
  "timeout runner unrelated process"
rg -q 'Timed out after 1s' "${temporary_dir}/timeout.log" || fail "timeout was not recorded"
assert_process_not_live "${term_resistant_pid}" "TERM-resistant descendant"
term_resistant_pid=""
term_resistant_pgid=""

nested_state="${temporary_dir}/nested-timeout-state"
set +e
IOS_TEST_TERMINATION_GRACE_SECONDS=42 \
  "${timeout_runner}" 5 "${temporary_dir}/nested-outer.log" \
  "Nested outer timeout fixture" \
  env IOS_TEST_TERMINATION_GRACE_SECONDS=1 \
  "${timeout_runner}" 60 "${temporary_dir}/nested-inner.log" \
  "Nested inner cleanup fixture" \
  python3 -c '
import os
from pathlib import Path
import signal
import sys

Path(sys.argv[1]).write_text(
    f"{os.getsid(0)} {os.getpid()} {os.getpgid(0)}\n",
    encoding="utf-8",
)
signal.signal(signal.SIGTERM, signal.SIG_IGN)
signal.signal(signal.SIGHUP, signal.SIG_IGN)
signal.pause()
' "${nested_state}" >/dev/null 2>&1
nested_status=$?
set -e
[[ "${nested_status}" -eq 143 ]] ||
  fail "nested outer timeout returned ${nested_status}, expected 143"
[[ -s "${nested_state}" ]] || fail "nested timeout child did not publish its identity"
read -r nested_child_sid nested_child_pid nested_child_pgid <"${nested_state}"
assert_process_not_live "${nested_child_pid}" "nested timeout child"
assert_session_has_no_live_members "${nested_child_sid}" "nested timeout child"
nested_child_pid=""
nested_child_pgid=""
nested_child_sid=""

set +e
IOS_TEST_TERMINATION_GRACE_SECONDS=2 \
  "${timeout_runner}" 1 "${temporary_dir}/shutdown-output.log" \
  "Shutdown output fixture" bash -c '
    trap "echo shutdown-after-timeout; exit 0" TERM
    while true; do sleep 0.1; done
  ' >/dev/null 2>&1
shutdown_output_status=$?
set -e
[[ "${shutdown_output_status}" -eq 143 ]] ||
  fail "shutdown-output timeout returned ${shutdown_output_status}, expected 143"
rg -q 'Timed out after 1s' "${temporary_dir}/shutdown-output.log" ||
  fail "shutdown output overwrote the timeout diagnostic"
rg -q 'shutdown-after-timeout' "${temporary_dir}/shutdown-output.log" ||
  fail "shutdown output was not retained after the timeout diagnostic"

"${timeout_runner}" 10 "${temporary_dir}/success.log" "Fixture test" bash -c 'echo isolated-success'
rg -q 'isolated-success' "${temporary_dir}/success.log" || fail "successful output was not captured"
"${timeout_runner}" 10 "${temporary_dir}/inherited-fd.log" \
  "Inherited descriptor fixture" python3 -c '
import os

unexpected = []
for descriptor in range(3, 64):
    try:
        os.fstat(descriptor)
    except OSError:
        continue
    unexpected.append(descriptor)
if unexpected:
    raise SystemExit(f"unexpected inherited descriptors: {unexpected}")
' 3</dev/null

artifact_safety_state="${temporary_dir}/artifact-safety/runner.state"
IOS_ARTIFACT_SAFETY_STATE="${artifact_safety_state}" \
  "${timeout_runner}" 10 "${temporary_dir}/artifact-safety.log" \
  "Artifact-safety inheritance fixture" python3 -c '
import fcntl
import os
import stat

if "IOS_ARTIFACT_SAFETY_STATE" in os.environ:
    raise SystemExit("artifact-safety state path leaked into command environment")
unsafe_latch_value = os.environ.get("WANIKANI_ARTIFACT_UNSAFE_LATCH_FD", "")
if not unsafe_latch_value.isdigit():
    raise SystemExit("artifact-safety unsafe latch was not propagated")
unsafe_latch_descriptor = int(unsafe_latch_value)
unsafe_latch_status = os.fstat(unsafe_latch_descriptor)
if not stat.S_ISFIFO(unsafe_latch_status.st_mode):
    raise SystemExit("artifact-safety unsafe latch was not a pipe")
access_mode = fcntl.fcntl(unsafe_latch_descriptor, fcntl.F_GETFL) & os.O_ACCMODE
if access_mode != os.O_WRONLY:
    raise SystemExit("artifact-safety unsafe latch was not write-only")
if not fcntl.fcntl(unsafe_latch_descriptor, fcntl.F_GETFL) & os.O_NONBLOCK:
    raise SystemExit("artifact-safety unsafe latch was blocking")
unexpected = []
for descriptor in range(3, 64):
    if descriptor == unsafe_latch_descriptor:
        continue
    try:
        os.fstat(descriptor)
    except OSError:
        continue
    unexpected.append(descriptor)
if unexpected:
    raise SystemExit(f"unexpected inherited descriptors: {unexpected}")
' 3</dev/null
python3 "${session_supervisor}" \
  --validate-artifact-safety-state "${artifact_safety_state}" ||
  fail "successful exact-session cleanup did not publish safe artifact state"

parent_latch_safety_state="${temporary_dir}/artifact-safety/parent-latch.state"
parent_latch_outer_log="${temporary_dir}/artifact-safety-parent-latch-outer.log"
parent_latch_inner_log="${temporary_dir}/artifact-safety-parent-latch-inner.log"
parent_latch_inner_state="${temporary_dir}/artifact-safety/parent-latch-inner.state"
set +e
IOS_ARTIFACT_SAFETY_STATE="${parent_latch_safety_state}" \
  "${timeout_runner}" 10 "${parent_latch_outer_log}" \
  "Inherited artifact-safety latch fixture" bash -c '
    unset IOS_ARTIFACT_SAFETY_STATE
    [[ "${WANIKANI_ARTIFACT_UNSAFE_LATCH_FD:-}" =~ ^[0-9]+$ ]] || exit 71
    set +e
    IOS_ARTIFACT_SAFETY_STATE="$3" \
      "$1" 10 "$2" "Nested denial fixture" bash -c '\''
        rm -f "$1"
        /usr/bin/touch "$1"
      '\'' _ "$2" >/dev/null 2>&1
    inner_status=$?
    set -e
    [[ "${inner_status}" -eq 70 ]]
  ' _ "${timeout_runner}" "${parent_latch_inner_log}" \
  "${parent_latch_inner_state}" >/dev/null 2>&1
parent_latch_status=$?
set -e
[[ "${parent_latch_status}" -eq 70 ]] ||
  fail "inherited latch denial returned ${parent_latch_status}, expected 70"
if python3 "${session_supervisor}" \
  --validate-artifact-safety-state "${parent_latch_safety_state}" >/dev/null 2>&1; then
  fail "nested denial did not invalidate the inherited artifact-safety latch"
fi

nested_safety_state="${temporary_dir}/artifact-safety/nested.state"
nested_outer_log="${temporary_dir}/artifact-safety-nested-outer.log"
nested_inner_log="${temporary_dir}/artifact-safety-nested-inner.log"
set +e
IOS_ARTIFACT_SAFETY_STATE="${nested_safety_state}" \
  "${timeout_runner}" 10 "${nested_outer_log}" \
  "Nested artifact-safety outer fixture" \
  "${timeout_runner}" 10 "${nested_inner_log}" \
  "Nested artifact-safety inner fixture" bash -c '
    output_path="$1"
    rm -f "${output_path}"
    /usr/bin/touch "${output_path}"
  ' _ "${nested_inner_log}" >/dev/null 2>&1
nested_safety_status=$?
set -e
[[ "${nested_safety_status}" -eq 70 ]] ||
  fail "nested integrity failure returned ${nested_safety_status}, expected 70"
if python3 "${session_supervisor}" \
  --validate-artifact-safety-state "${nested_safety_state}" >/dev/null 2>&1; then
  fail "nested integrity failure published a safe outer artifact state"
fi

escaped_latch_state="${temporary_dir}/artifact-safety/escaped-latch-process.state"
escaped_latch_safety_state="${temporary_dir}/artifact-safety/escaped-latch.state"
set +e
IOS_ARTIFACT_SAFETY_STATE="${escaped_latch_safety_state}" \
  "${timeout_runner}" 10 "${temporary_dir}/artifact-safety-escaped-latch.log" \
  "Escaped artifact-safety latch fixture" bash -c '
    python3 -c '\''
import os
from pathlib import Path
import sys
import time

os.setsid()
Path(sys.argv[1]).write_text(
    f"{os.getsid(0)} {os.getpid()} {os.getpgid(0)}\n",
    encoding="utf-8",
)
time.sleep(30)
'\'' "$1" </dev/null >/dev/null 2>&1 &
    while [[ ! -s "$1" ]]; do sleep 0.01; done
  ' _ "${escaped_latch_state}" >/dev/null 2>&1
escaped_latch_status=$?
set -e
read -r escaped_process_sid escaped_process_pid escaped_process_pgid \
  <"${escaped_latch_state}"
[[ "${escaped_latch_status}" -eq 70 ]] ||
  fail "escaped latch holder returned ${escaped_latch_status}, expected 70"
assert_process_live_with_identity \
  "${escaped_process_pid}" "${escaped_process_sid}" "${escaped_process_pgid}" \
  "escaped artifact-safety latch holder"
if python3 "${session_supervisor}" \
  --validate-artifact-safety-state "${escaped_latch_safety_state}" >/dev/null 2>&1; then
  fail "escaped latch holder published a safe artifact state"
fi
terminate_recorded_fixture_process \
  "${escaped_process_sid}" \
  "${escaped_process_pid}" \
  "${escaped_process_pgid}"
ready_deadline=$((SECONDS + 10))
while /bin/kill -0 "${escaped_process_pid}" >/dev/null 2>&1; do
  ((SECONDS < ready_deadline)) ||
    fail "escaped artifact-safety latch holder did not terminate"
  sleep 0.01
done
escaped_process_pid=""
escaped_process_pgid=""
escaped_process_sid=""

for ordinary_status in 70 73; do
  ordinary_safety_state="${temporary_dir}/artifact-safety/ordinary-${ordinary_status}.state"
  set +e
  IOS_ARTIFACT_SAFETY_STATE="${ordinary_safety_state}" \
    "${timeout_runner}" 10 "${temporary_dir}/ordinary-${ordinary_status}.log" \
    "Ordinary status ${ordinary_status} fixture" bash -c "exit ${ordinary_status}" \
    >/dev/null 2>&1
  ordinary_result=$?
  set -e
  [[ "${ordinary_result}" -eq "${ordinary_status}" ]] ||
    fail "ordinary command status ${ordinary_status} became ${ordinary_result}"
  python3 "${session_supervisor}" \
    --validate-artifact-safety-state "${ordinary_safety_state}" ||
    fail "ordinary command status ${ordinary_status} was misclassified as unsafe"
done

timeout_safety_state="${temporary_dir}/artifact-safety/timeout.state"
set +e
IOS_ARTIFACT_SAFETY_STATE="${timeout_safety_state}" \
  "${timeout_runner}" 1 "${temporary_dir}/artifact-safety-timeout.log" \
  "Artifact-safety timeout fixture" bash -c 'while true; do sleep 0.1; done' \
  >/dev/null 2>&1
timeout_safety_status=$?
set -e
[[ "${timeout_safety_status}" -eq 143 ]] ||
  fail "artifact-safety timeout returned ${timeout_safety_status}, expected 143"
python3 "${session_supervisor}" \
  --validate-artifact-safety-state "${timeout_safety_state}" ||
  fail "verified timeout cleanup did not publish safe artifact state"

missing_safety_state="${temporary_dir}/artifact-safety/missing.state"
if python3 "${session_supervisor}" \
  --validate-artifact-safety-state "${missing_safety_state}" >/dev/null 2>&1; then
  fail "missing artifact-safety state was accepted"
fi
malformed_safety_state="${temporary_dir}/artifact-safety/malformed.state"
mkdir -p "$(dirname "${malformed_safety_state}")"
printf 'safe\ntrailing-data\n' >"${malformed_safety_state}"
chmod 0600 "${malformed_safety_state}"
if python3 "${session_supervisor}" \
  --validate-artifact-safety-state "${malformed_safety_state}" >/dev/null 2>&1; then
  fail "malformed artifact-safety state was accepted"
fi

invalid_safety_state="${temporary_dir}/artifact-safety/invalid-state-directory"
invalid_safety_command_state="${temporary_dir}/artifact-safety/invalid-command-ran"
mkdir "${invalid_safety_state}"
set +e
IOS_ARTIFACT_SAFETY_STATE="${invalid_safety_state}" \
  "${timeout_runner}" 10 "${temporary_dir}/invalid-artifact-safety.log" \
  "Invalid artifact-safety setup fixture" \
  /usr/bin/touch "${invalid_safety_command_state}" >/dev/null 2>&1
invalid_safety_status=$?
set -e
[[ "${invalid_safety_status}" -eq 73 ]] ||
  fail "invalid artifact-safety setup returned ${invalid_safety_status}, expected 73"
[[ ! -e "${invalid_safety_command_state}" ]] ||
  fail "command ran despite invalid artifact-safety setup"

set +e
"${timeout_runner}" 10 "${temporary_dir}/command-failure.log" \
  "Command failure fixture" bash -c 'echo partial-command-output; exit 37' >/dev/null 2>&1
command_failure_status=$?
set -e
[[ "${command_failure_status}" -eq 37 ]] ||
  fail "nonzero command returned ${command_failure_status}, expected 37"
rg -q 'partial-command-output' "${temporary_dir}/command-failure.log" ||
  fail "nonzero command did not retain partial output"

set +e
"${timeout_runner}" 10 "${temporary_dir}/command-signal.log" \
  "Command signal fixture" bash -c 'kill -TERM $$' >/dev/null 2>&1
command_signal_status=$?
set -e
[[ "${command_signal_status}" -eq 143 ]] ||
  fail "TERM-signaled command returned ${command_signal_status}, expected 143"

replacement_log_target="${temporary_dir}/replacement-log-target"
printf 'preserve-me\n' >"${replacement_log_target}"
set +e
"${timeout_runner}" 10 "${temporary_dir}/replaced-success.log" \
  "Successful log-replacement fixture" bash -c '
    rm -f "$1"
    ln -s "$2" "$1"
  ' _ "${temporary_dir}/replaced-success.log" "${replacement_log_target}" \
  >/dev/null 2>&1
replaced_success_status=$?
set -e
[[ "${replaced_success_status}" -eq 70 ]] ||
  fail "successful log replacement returned ${replaced_success_status}, expected fail-closed status 70"
[[ "$(<"${replacement_log_target}")" == 'preserve-me' ]] ||
  fail "output-log identity diagnostic followed the replacement symlink"
[[ -L "${temporary_dir}/replaced-success.log" ]] ||
  fail "successful-command output symlink was not preserved for diagnosis"

set +e
"${timeout_runner}" 10 "${temporary_dir}/replaced-failure.log" \
  "Failed log-replacement fixture" bash -c '
    rm -f "$1"
    ln -s "$2" "$1"
    exit 37
  ' _ "${temporary_dir}/replaced-failure.log" "${replacement_log_target}" \
  >/dev/null 2>&1
replaced_failure_status=$?
set -e
[[ "${replaced_failure_status}" -eq 37 ]] ||
  fail "failed log replacement returned ${replaced_failure_status}, expected primary status 37"
[[ "$(<"${replacement_log_target}")" == 'preserve-me' ]] ||
  fail "failed-command identity diagnostic followed the replacement symlink"
[[ -L "${temporary_dir}/replaced-failure.log" ]] ||
  fail "failed-command output symlink was not preserved for diagnosis"

for replacement_kind in deleted regular fifo directory; do
  replacement_output="${temporary_dir}/replaced-${replacement_kind}.log"
  set +e
  "${timeout_runner}" 10 "${replacement_output}" \
    "${replacement_kind} log-replacement fixture" bash -c '
      replacement_kind="$1"
      output_path="$2"
      rm -f "${output_path}"
      case "${replacement_kind}" in
        deleted) ;;
        regular) /usr/bin/touch "${output_path}" ;;
        fifo) mkfifo "${output_path}" ;;
        directory)
          mkdir "${output_path}"
          /usr/bin/touch "${output_path}/preserve-me"
          ;;
        *) exit 64 ;;
      esac
    ' _ "${replacement_kind}" "${replacement_output}" >/dev/null 2>&1
  replacement_status=$?
  set -e
  [[ "${replacement_status}" -eq 70 ]] ||
    fail "${replacement_kind} log replacement returned ${replacement_status}, expected fail-closed status 70"
  case "${replacement_kind}" in
    deleted)
      [[ ! -e "${replacement_output}" && ! -L "${replacement_output}" ]] ||
        fail "deleted output-log replacement was unexpectedly recreated"
      ;;
    regular)
      [[ -f "${replacement_output}" && ! -s "${replacement_output}" ]] ||
        fail "replacement regular file was modified or removed"
      ;;
    fifo)
      [[ -p "${replacement_output}" ]] ||
        fail "replacement FIFO was modified or removed"
      ;;
    directory)
      [[ -f "${replacement_output}/preserve-me" ]] ||
        fail "replacement directory contents were modified or removed"
      ;;
  esac
done

replaced_state_path="${temporary_dir}/artifact-safety/replaced.state"
set +e
IOS_ARTIFACT_SAFETY_STATE="${replaced_state_path}" \
  "${timeout_runner}" 10 "${temporary_dir}/replaced-artifact-safety.log" \
  "Artifact-safety replacement fixture" bash -c '
    state_path="$1"
    rm -f "${state_path}"
    printf "wanikani-artifact-safe-v1\n" >"${state_path}"
  ' _ "${replaced_state_path}" >/dev/null 2>&1
replaced_state_status=$?
set -e
[[ "${replaced_state_status}" -eq 70 ]] ||
  fail "artifact-safety replacement returned ${replaced_state_status}, expected 70"
if python3 "${session_supervisor}" \
  --validate-artifact-safety-state "${replaced_state_path}" >/dev/null 2>&1; then
  fail "substituted artifact-safety state was accepted"
fi

unsafe_output_state="${temporary_dir}/artifact-safety/replaced-output.state"
unsafe_output_log="${temporary_dir}/unsafe-output.log"
set +e
IOS_ARTIFACT_SAFETY_STATE="${unsafe_output_state}" \
  "${timeout_runner}" 10 "${unsafe_output_log}" \
  "Artifact-safety output replacement fixture" bash -c '
    output_path="$1"
    rm -f "${output_path}"
    /usr/bin/touch "${output_path}"
  ' _ "${unsafe_output_log}" >/dev/null 2>&1
unsafe_output_status=$?
set -e
[[ "${unsafe_output_status}" -eq 70 ]] ||
  fail "artifact-safety output replacement returned ${unsafe_output_status}, expected 70"
if python3 "${session_supervisor}" \
  --validate-artifact-safety-state "${unsafe_output_state}" >/dev/null 2>&1; then
  fail "output-integrity failure published a safe artifact state"
fi

receipt_log_directory="${temporary_dir}/receipt-logs"
receipt_output="${receipt_log_directory}/output.log"
mkdir "${receipt_log_directory}"
set +e
"${timeout_runner}" 10 "${receipt_output}" \
  "Integrity-receipt fixture" bash -c '
    rm -f "$1"
    /usr/bin/touch "$1"
  ' _ "${receipt_output}" >/dev/null 2>&1
receipt_command_status=$?
set -e
[[ "${receipt_command_status}" -eq 70 ]] ||
  fail "integrity-receipt command returned ${receipt_command_status}, expected 70"
[[ -f "${receipt_output}" && ! -s "${receipt_output}" ]] ||
  fail "integrity-receipt fixture modified or removed the replacement regular file"
set +e
receipt_validation_output="$(
  python3 "${session_supervisor}" \
    --validate-log-artifacts "${receipt_log_directory}" 2>&1
)"
receipt_validation_status=$?
set -e
[[ "${receipt_validation_status}" -eq 73 ]] ||
  fail "integrity-receipt log validation returned ${receipt_validation_status}, expected 73"
rg -q 'integrity-failure receipt' <<<"${receipt_validation_output}" ||
  fail "log validation did not explain the output-integrity receipt"

receipt_failure_directory="${temporary_dir}/receipt-failure-logs"
receipt_failure_output="${receipt_failure_directory}/output.log"
mkdir "${receipt_failure_directory}"
set +e
receipt_failure_console="$({
  "${timeout_runner}" 10 "${receipt_failure_output}" \
    "Integrity-receipt failure fixture" bash -c '
      output_path="$1"
      output_directory="$2"
      rm -f "${output_path}"
      /usr/bin/touch "${output_path}"
      chmod 0555 "${output_directory}"
    ' _ "${receipt_failure_output}" "${receipt_failure_directory}"
} 2>&1)"
receipt_failure_status=$?
set -e
chmod 0755 "${receipt_failure_directory}"
[[ "${receipt_failure_status}" -eq 70 ]] ||
  fail "integrity-receipt creation failure returned ${receipt_failure_status}, expected 70"
rg -q 'Unable to record output-log integrity failure' <<<"${receipt_failure_console}" ||
  fail "receipt-creation failure was not reported to the console"
[[ -f "${receipt_failure_output}" && ! -s "${receipt_failure_output}" ]] ||
  fail "receipt-creation failure modified or removed the replacement regular file"
python3 "${session_supervisor}" \
  --validate-log-artifacts "${receipt_failure_directory}" ||
  fail "receipt-creation failure fixture unexpectedly left a validation receipt"

parent_swap_root="${temporary_dir}/parent-swap-root"
parent_swap_logs="${parent_swap_root}/logs"
parent_swap_original="${parent_swap_root}/logs.original"
mkdir -p "${parent_swap_logs}"
set +e
"${timeout_runner}" 10 "${parent_swap_logs}/output.log" \
  "Successful output-parent replacement fixture" bash -c '
    logs="$1"
    original="$2"
    mv "${logs}" "${original}"
    mkdir "${logs}"
    printf "replacement\n" >"${logs}/exfil.log"
    printf "trusted-output\n"
  ' _ "${parent_swap_logs}" "${parent_swap_original}" >/dev/null 2>&1
parent_swap_status=$?
set -e
[[ "${parent_swap_status}" -eq 70 ]] ||
  fail "successful output-parent replacement returned ${parent_swap_status}, expected fail-closed status 70"
rg -q 'trusted-output' "${parent_swap_original}/output.log" ||
  fail "output-parent replacement lost the retained output log"
[[ "$(<"${parent_swap_logs}/exfil.log")" == 'replacement' ]] ||
  fail "output-parent validation modified replacement data"
set +e
python3 "${session_supervisor}" \
  --validate-log-artifacts "${parent_swap_logs}" >/dev/null 2>&1
parent_swap_published_validation_status=$?
set -e
[[ "${parent_swap_published_validation_status}" -eq 73 ]] ||
  fail "replacement output parent remained eligible for artifact upload"
set +e
python3 "${session_supervisor}" \
  --validate-log-artifacts "${parent_swap_original}" >/dev/null 2>&1
parent_swap_original_validation_status=$?
set -e
[[ "${parent_swap_original_validation_status}" -eq 73 ]] ||
  fail "renamed trusted output parent did not retain its integrity-failure receipt"

failed_parent_swap_root="${temporary_dir}/failed-parent-swap-root"
failed_parent_swap_logs="${failed_parent_swap_root}/logs"
failed_parent_swap_original="${failed_parent_swap_root}/logs.original"
mkdir -p "${failed_parent_swap_logs}"
set +e
"${timeout_runner}" 10 "${failed_parent_swap_logs}/output.log" \
  "Failed output-parent replacement fixture" bash -c '
    logs="$1"
    original="$2"
    mv "${logs}" "${original}"
    mkdir "${logs}"
    printf "replacement\n" >"${logs}/exfil.log"
    printf "trusted-output\n"
    exit 37
  ' _ "${failed_parent_swap_logs}" "${failed_parent_swap_original}" >/dev/null 2>&1
failed_parent_swap_status=$?
set -e
[[ "${failed_parent_swap_status}" -eq 37 ]] ||
  fail "failed output-parent replacement returned ${failed_parent_swap_status}, expected primary status 37"
rg -q 'trusted-output' "${failed_parent_swap_original}/output.log" ||
  fail "failed output-parent replacement lost the retained output log"
[[ "$(<"${failed_parent_swap_logs}/exfil.log")" == 'replacement' ]] ||
  fail "failed output-parent validation modified replacement data"
set +e
python3 "${session_supervisor}" \
  --validate-log-artifacts "${failed_parent_swap_logs}" >/dev/null 2>&1
failed_parent_swap_published_validation_status=$?
set -e
[[ "${failed_parent_swap_published_validation_status}" -eq 73 ]] ||
  fail "failed-command replacement parent remained eligible for artifact upload"

symlink_parent_swap_root="${temporary_dir}/symlink-parent-swap-root"
symlink_parent_swap_logs="${symlink_parent_swap_root}/logs"
symlink_parent_swap_original="${symlink_parent_swap_root}/logs.original"
symlink_parent_swap_target="${symlink_parent_swap_root}/replacement-target"
mkdir -p "${symlink_parent_swap_logs}" "${symlink_parent_swap_target}"
set +e
"${timeout_runner}" 10 "${symlink_parent_swap_logs}/output.log" \
  "Symlink output-parent replacement fixture" bash -c '
    logs="$1"
    original="$2"
    target="$3"
    mv "${logs}" "${original}"
    ln -s "${target}" "${logs}"
    printf "trusted-output\n"
  ' _ "${symlink_parent_swap_logs}" "${symlink_parent_swap_original}" \
  "${symlink_parent_swap_target}" >/dev/null 2>&1
symlink_parent_swap_status=$?
set -e
[[ "${symlink_parent_swap_status}" -eq 70 ]] ||
  fail "symlink output-parent replacement returned ${symlink_parent_swap_status}, expected fail-closed status 70"
rg -q 'trusted-output' "${symlink_parent_swap_original}/output.log" ||
  fail "symlink output-parent replacement lost the retained output log"
[[ -z "$(find "${symlink_parent_swap_target}" -mindepth 1 -print -quit)" ]] ||
  fail "symlink output-parent validation modified replacement target data"

failed_symlink_parent_swap_root="${temporary_dir}/failed-symlink-parent-swap-root"
failed_symlink_parent_swap_logs="${failed_symlink_parent_swap_root}/logs"
failed_symlink_parent_swap_original="${failed_symlink_parent_swap_root}/logs.original"
failed_symlink_parent_swap_target="${failed_symlink_parent_swap_root}/replacement-target"
mkdir -p "${failed_symlink_parent_swap_logs}" "${failed_symlink_parent_swap_target}"
set +e
"${timeout_runner}" 10 "${failed_symlink_parent_swap_logs}/output.log" \
  "Failed symlink output-parent replacement fixture" bash -c '
    logs="$1"
    original="$2"
    target="$3"
    mv "${logs}" "${original}"
    ln -s "${target}" "${logs}"
    printf "trusted-output\n"
    exit 37
  ' _ "${failed_symlink_parent_swap_logs}" "${failed_symlink_parent_swap_original}" \
  "${failed_symlink_parent_swap_target}" >/dev/null 2>&1
failed_symlink_parent_swap_status=$?
set -e
[[ "${failed_symlink_parent_swap_status}" -eq 70 ]] ||
  fail "failed symlink output-parent replacement returned ${failed_symlink_parent_swap_status}, expected integrity status 70"
rg -q 'trusted-output' "${failed_symlink_parent_swap_original}/output.log" ||
  fail "failed symlink output-parent replacement lost the retained output log"
[[ -z "$(find "${failed_symlink_parent_swap_target}" -mindepth 1 -print -quit)" ]] ||
  fail "failed symlink output-parent validation modified replacement target data"

assert_supervisor_signal_status() {
  local signal_name="$1"
  local expected_status="$2"
  local signal_slug
  local ready_deadline
  local signal_status

  signal_slug="$(tr '[:upper:]' '[:lower:]' <<<"${signal_name}")"
  signal_fixture_state="${temporary_dir}/${signal_slug}-signal-state"
  "${timeout_runner}" 30 "${temporary_dir}/${signal_slug}-signal.log" \
    "${signal_name} fixture" python3 -c '
import os
from pathlib import Path
import signal
import sys

Path(sys.argv[1]).write_text(
    f"{os.getsid(0)} {os.getpid()}\n",
    encoding="utf-8",
)
signal.pause()
' "${signal_fixture_state}" >/dev/null 2>&1 &
  signal_runner_pid=$!
  signal_runner_sid="$(python3 -c 'import os, sys; print(os.getsid(int(sys.argv[1])))' "${signal_runner_pid}")"
  signal_runner_pgid="$(python3 -c 'import os, sys; print(os.getpgid(int(sys.argv[1])))' "${signal_runner_pid}")"

  ready_deadline=$((SECONDS + 15))
  while [[ ! -s "${signal_fixture_state}" ]]; do
    kill -0 "${signal_runner_pid}" >/dev/null 2>&1 ||
      fail "${signal_name} fixture runner exited before publishing state"
    ((SECONDS < ready_deadline)) || fail "${signal_name} fixture did not publish state"
    sleep 0.01
  done
  read -r signal_fixture_session_id signal_fixture_pid <"${signal_fixture_state}"
  kill "-${signal_name}" "${signal_runner_pid}"

  set +e
  wait "${signal_runner_pid}"
  signal_status=$?
  set -e
  signal_runner_pid=""
  signal_runner_sid=""
  signal_runner_pgid=""

  [[ "${signal_status}" -eq "${expected_status}" ]] ||
    fail "${signal_name} returned ${signal_status}, expected ${expected_status}"
  assert_process_not_live "${signal_fixture_pid}" "${signal_name} fixture command"
  assert_session_has_no_live_members \
    "${signal_fixture_session_id}" \
    "${signal_name} fixture"
  assert_process_live_with_identity \
    "${unrelated_pid}" "${unrelated_sid}" "${unrelated_pgid}" \
    "${signal_name} cleanup unrelated process"
  rg -q 'Received signal; stopping' "${temporary_dir}/${signal_slug}-signal.log" ||
    fail "${signal_name} interruption was not recorded"
  signal_fixture_pid=""
  signal_fixture_session_id=""
  signal_fixture_state=""
}

assert_supervisor_signal_status INT 130
assert_supervisor_signal_status TERM 143
assert_supervisor_signal_status HUP 129

signal_fixture_state="${temporary_dir}/signal-storm-state"
signal_storm_log="${temporary_dir}/signal-storm.log"
IOS_TEST_TERMINATION_GRACE_SECONDS=2 \
  "${timeout_runner}" 30 "${signal_storm_log}" \
  "Signal storm fixture" python3 -c '
import os
from pathlib import Path
import signal
import sys

Path(sys.argv[1]).write_text(
    f"{os.getsid(0)} {os.getpid()}\n",
    encoding="utf-8",
)
for signal_number in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP):
    signal.signal(signal_number, signal.SIG_IGN)
signal.pause()
' "${signal_fixture_state}" >/dev/null 2>&1 &
signal_runner_pid=$!
signal_runner_sid="$(python3 -c 'import os, sys; print(os.getsid(int(sys.argv[1])))' "${signal_runner_pid}")"
signal_runner_pgid="$(python3 -c 'import os, sys; print(os.getpgid(int(sys.argv[1])))' "${signal_runner_pid}")"

ready_deadline=$((SECONDS + 15))
while [[ ! -s "${signal_fixture_state}" ]]; do
  kill -0 "${signal_runner_pid}" >/dev/null 2>&1 ||
    fail "signal-storm fixture runner exited before publishing state"
  ((SECONDS < ready_deadline)) || fail "signal-storm fixture did not publish state"
  sleep 0.01
done
read -r signal_fixture_session_id signal_fixture_pid <"${signal_fixture_state}"
kill -TERM "${signal_runner_pid}"
ready_deadline=$((SECONDS + 15))
while ! rg -q 'Received signal; stopping' "${signal_storm_log}"; do
  kill -0 "${signal_runner_pid}" >/dev/null 2>&1 ||
    fail "signal-storm fixture runner exited before latching TERM"
  ((SECONDS < ready_deadline)) || fail "signal-storm fixture did not latch TERM"
  sleep 0.01
done
python3 - "${signal_runner_pid}" <<'PY'
import os
import signal
import sys

process_id = int(sys.argv[1])
signal_storm = (signal.SIGINT, signal.SIGTERM, signal.SIGHUP)
for index in range(200):
    try:
        os.kill(process_id, signal_storm[index % len(signal_storm)])
    except ProcessLookupError:
        break
PY

set +e
wait "${signal_runner_pid}"
signal_storm_status=$?
set -e
signal_runner_pid=""
signal_runner_sid=""
signal_runner_pgid=""

[[ "${signal_storm_status}" -eq 143 ]] ||
  fail "signal storm returned ${signal_storm_status}, expected 143"
assert_process_not_live "${signal_fixture_pid}" "signal-storm fixture command"
assert_session_has_no_live_members \
  "${signal_fixture_session_id}" \
  "signal-storm fixture"
assert_process_live_with_identity \
  "${unrelated_pid}" "${unrelated_sid}" "${unrelated_pgid}" \
  "signal-storm cleanup unrelated process"
signal_fixture_pid=""
signal_fixture_session_id=""
signal_fixture_state=""

assert_cleanup_signal_status() {
  local signal_name="$1"
  local expected_status="$2"
  local signal_slug
  local cleanup_state
  local cleanup_log
  local cleanup_runner_pid
  local cleanup_status
  local ready_deadline

  signal_slug="$(tr '[:upper:]' '[:lower:]' <<<"${signal_name}")"
  cleanup_state="${temporary_dir}/cleanup-${signal_slug}-state"
  cleanup_log="${temporary_dir}/cleanup-${signal_slug}.log"
  IOS_TEST_TERMINATION_GRACE_SECONDS=4 \
    "${timeout_runner}" 30 "${cleanup_log}" "Cleanup ${signal_name} fixture" \
    python3 -c '
import os
from pathlib import Path
import signal
import subprocess
import sys
import time

state = Path(sys.argv[1])
ready = state.with_suffix(".ready")
child = subprocess.Popen(
    [sys.executable, "-c", """
import os
from pathlib import Path
import signal
import sys

state = Path(sys.argv[1])
def handle_term(_signal, _frame):
    state.with_suffix(".term").touch()
signal.signal(signal.SIGTERM, handle_term)
state.write_text(f"{os.getsid(0)} {os.getpid()} {os.getpgid(0)}\\n", encoding="utf-8")
state.with_suffix(".ready").touch()
while True:
    signal.pause()
""", str(state)],
    stdin=subprocess.DEVNULL,
    stdout=subprocess.DEVNULL,
    stderr=subprocess.DEVNULL,
)
deadline = time.monotonic() + 5
while not ready.exists():
    return_code = child.poll()
    if return_code is not None:
        raise SystemExit(f"cleanup child exited before readiness: {return_code}")
    if time.monotonic() >= deadline:
        raise SystemExit("cleanup child did not become ready")
    time.sleep(0.01)
' "${cleanup_state}" >/dev/null 2>&1 &
  cleanup_runner_pid=$!

  ready_deadline=$((SECONDS + 45))
  while [[ ! -e "${cleanup_state%.state}.term" ]]; do
    kill -0 "${cleanup_runner_pid}" >/dev/null 2>&1 ||
      fail "cleanup ${signal_name} runner exited before cleanup began"
    ((SECONDS < ready_deadline)) || fail "cleanup ${signal_name} fixture did not enter cleanup"
    sleep 0.01
  done
  kill "-${signal_name}" "${cleanup_runner_pid}"
  set +e
  wait "${cleanup_runner_pid}"
  cleanup_status=$?
  set -e
  [[ "${cleanup_status}" -eq "${expected_status}" ]] ||
    fail "cleanup-phase ${signal_name} returned ${cleanup_status}, expected ${expected_status}"
  read -r cleanup_session_id cleanup_process_id _ <"${cleanup_state}"
  assert_process_not_live "${cleanup_process_id}" "cleanup ${signal_name} descendant"
  assert_session_has_no_live_members "${cleanup_session_id}" "cleanup ${signal_name} fixture"
  rg -q 'Received signal during cleanup' "${cleanup_log}" ||
    fail "cleanup-phase ${signal_name} was not recorded"
}

assert_cleanup_signal_status INT 130
assert_cleanup_signal_status TERM 143
assert_cleanup_signal_status HUP 129

detached_child_state="${temporary_dir}/detached-child-state"
set +e
IOS_TEST_TERMINATION_GRACE_SECONDS=1 \
  "${timeout_runner}" 10 "${temporary_dir}/detached-child.log" \
  "Detached child fixture" bash -c '
    state_file="$1"
    ready_file="${state_file}.ready"
    set -m
    python3 -c '\''
import pathlib
import signal
import sys

signal.signal(signal.SIGTERM, signal.SIG_IGN)
signal.signal(signal.SIGHUP, signal.SIG_IGN)
pathlib.Path(sys.argv[1]).touch()
signal.pause()
'\'' "${ready_file}" </dev/null >/dev/null 2>&1 &
    child_pid=$!
    while [[ ! -e "${ready_file}" ]]; do sleep 0.01; done
    child_pgid="$(python3 -c '\''import os, sys; print(os.getpgid(int(sys.argv[1])))'\'' "${child_pid}")"
    session_id="$(python3 -c '\''import os; print(os.getsid(0))'\'')"
    printf "%s %s %s\n" "${session_id}" "${child_pid}" "${child_pgid}" >"${state_file}"
    disown "${child_pid}"
    exit 0
  ' _ "${detached_child_state}" >/dev/null 2>&1
detached_status=$?
set -e

[[ "${detached_status}" -eq 0 ]] ||
  fail "successful command with detached child returned ${detached_status}, expected 0"
[[ -s "${detached_child_state}" ]] || fail "detached child did not publish its identity"
read -r _ detached_child_pid detached_child_pgid <"${detached_child_state}"
assert_process_not_live "${detached_child_pid}" "detached child"
read -r detached_session_id _ _ <"${detached_child_state}"
assert_session_has_no_live_members "${detached_session_id}" "detached-child runner"
assert_process_live_with_identity \
  "${unrelated_pid}" "${unrelated_sid}" "${unrelated_pgid}" \
  "detached-child cleanup unrelated process"
rg -q 'sending SIGKILL to owned process groups' "${temporary_dir}/detached-child.log" ||
  fail "detached-child cleanup did not record exact-session escalation"
detached_child_pid=""
detached_child_pgid=""
detached_child_state=""

escaped_state="${temporary_dir}/escaped-session-state"
"${timeout_runner}" 10 "${temporary_dir}/escaped-session.log" \
  "Escaped session boundary fixture" python3 -c '
import os
from pathlib import Path
import subprocess
import sys

state = Path(sys.argv[1])
owned_session = os.getsid(0)
subprocess.Popen(
    [sys.executable, "-c", """
import os
from pathlib import Path
import signal
import sys

Path(sys.argv[1]).write_text(
    f"{os.getsid(0)} {os.getpid()} {os.getpgid(0)} {sys.argv[2]}\\n",
    encoding="utf-8",
)
signal.pause()
""", str(state), str(owned_session)],
    start_new_session=True,
    stdin=subprocess.DEVNULL,
    stdout=subprocess.DEVNULL,
    stderr=subprocess.DEVNULL,
)
deadline = __import__("time").monotonic() + 5
while not state.exists():
    if __import__("time").monotonic() >= deadline:
        raise SystemExit("escaped child did not publish state")
    __import__("time").sleep(0.01)
' "${escaped_state}" >/dev/null 2>&1
[[ -s "${escaped_state}" ]] || fail "escaped-session fixture did not publish identity"
read -r escaped_process_sid escaped_process_pid escaped_process_pgid escaped_owned_sid <"${escaped_state}"
[[ "${escaped_process_sid}" != "${escaped_owned_sid}" ]] ||
  fail "escaped-session fixture did not create a new session"
assert_process_live_with_identity \
  "${escaped_process_pid}" "${escaped_process_sid}" "${escaped_process_pgid}" \
  "escaped-session boundary process"
assert_session_has_no_live_members "${escaped_owned_sid}" "escaped-session owner"
assert_process_live_with_identity \
  "${unrelated_pid}" "${unrelated_sid}" "${unrelated_pgid}" \
  "escaped-session unrelated process"
terminate_recorded_fixture_process \
  "${escaped_process_sid}" \
  "${escaped_process_pid}" \
  "${escaped_process_pgid}"
for _ in {1..100}; do
  process_state="$(/bin/ps -o stat= -p "${escaped_process_pid}" | tr -d ' ' || true)"
  [[ -z "${process_state}" || "${process_state}" == Z* ]] && break
  sleep 0.01
done
assert_process_not_live "${escaped_process_pid}" "escaped-session fixture"
escaped_process_pid=""
escaped_process_pgid=""
escaped_process_sid=""

run_guarded() {
  local timeout_seconds="$1"
  local output_file="$2"
  local status
  shift 2

  set +e
  PYTHONDONTWRITEBYTECODE=1 python3 "${session_supervisor}" \
    "${timeout_seconds}" \
    1 \
    5 \
    124 \
    "${output_file}" \
    "Fixture guard" \
    "$@" >/dev/null 2>&1
  status=$?
  set -e
  printf "%s\n" "${status}"
}

fast_guard_output="${temporary_dir}/fast-guard-output"
for iteration in {1..10}; do
  fast_guard_status="$(run_guarded 10 "${fast_guard_output}" true)"
  [[ "${fast_guard_status}" == "0" ]] ||
    fail "fast guarded command returned ${fast_guard_status:-no status}, expected 0 (iteration ${iteration})"
done

guard_resistant_state="${temporary_dir}/guard-resistant-state"
guard_resistant_output="${temporary_dir}/guard-resistant-output"
guard_resistant_status="$(run_guarded 1 "${guard_resistant_output}" bash -c '
  state_file="$1"
  ready_file="${state_file}.ready"
  trap "" TERM
  set -m
  python3 -c '\''
import pathlib
import signal
import sys

signal.signal(signal.SIGTERM, signal.SIG_IGN)
signal.signal(signal.SIGHUP, signal.SIG_IGN)
pathlib.Path(sys.argv[1]).touch()
signal.pause()
'\'' "${ready_file}" </dev/null >/dev/null 2>&1 &
  child_pid=$!
  while [[ ! -e "${ready_file}" ]]; do sleep 0.01; done
  child_pgid="$(/bin/ps -o pgid= -p "${child_pid}" | tr -d " ")"
  session_id="$(python3 -c '\''import os; print(os.getsid(0))'\'')"
  printf "%s %s %s\n" "${session_id}" "${child_pid}" "${child_pgid}" >"${state_file}"
  wait "${child_pid}"
' _ "${guard_resistant_state}")"
if [[ -s "${guard_resistant_state}" ]]; then
  read -r guard_session_id guard_resistant_pid guard_resistant_pgid <"${guard_resistant_state}"
fi
if [[ "${guard_resistant_status}" -ne 124 ]]; then
  echo "$(<"${guard_resistant_output}")" >&2
  fail "separate-group guard fixture returned ${guard_resistant_status}, expected 124"
fi
[[ -s "${guard_resistant_state}" ]] || fail "separate-group guard fixture did not publish its identity"
[[ "${guard_session_id}" =~ ^[0-9]+$ ]] || fail "guard fixture published an invalid session ID"
[[ "${guard_resistant_pgid}" != "${guard_session_id}" ]] ||
  fail "guard fixture did not create a separate child process group"
assert_process_live_with_identity \
  "${unrelated_pid}" "${unrelated_sid}" "${unrelated_pgid}" \
  "guard timeout unrelated process"
for guard_process_id in "${guard_session_id}" "${guard_resistant_pid}"; do
  assert_process_not_live "${guard_process_id}" "guarded process"
done
assert_session_has_no_live_members "${guard_session_id}" "fixture guard"
guard_resistant_pid=""
guard_resistant_pgid=""
guard_session_id=""

invalid_output_log="${temporary_dir}/existing-output-directory"
invalid_output_command_state="${temporary_dir}/invalid-output-command-state"
mkdir "${invalid_output_log}"
invalid_output_result="${temporary_dir}/invalid-output-result"
invalid_output_status="$(run_guarded 3 "${invalid_output_result}" \
  "${timeout_runner}" 10 "${invalid_output_log}" "Invalid output fixture" bash -c '
    : >"$1"
  ' _ "${invalid_output_command_state}")"
[[ "${invalid_output_status}" -ne 0 && "${invalid_output_status}" -ne 124 ]] ||
  fail "existing-directory output path returned ${invalid_output_status}"
[[ ! -e "${invalid_output_command_state}" ]] || fail "command ran despite invalid output log path"
assert_process_live_with_identity \
  "${unrelated_pid}" "${unrelated_sid}" "${unrelated_pgid}" \
  "invalid-output unrelated process"

logger_stub_bin="${temporary_dir}/logger-bin"
logger_state="${temporary_dir}/logger-state"
logger_result="${temporary_dir}/logger-result"
mkdir "${logger_stub_bin}"
cat >"${logger_stub_bin}/tee" <<'STUB'
#!/bin/bash
set -euo pipefail

logger_pid="$$"
logger_pgid="$(/bin/ps -o pgid= -p "${logger_pid}" | tr -d ' ')"
logger_sid="$(python3 -c 'import os; print(os.getsid(0))')"
printf '%s %s %s\n' "${logger_pid}" "${logger_pgid}" "${logger_sid}" >"${WANIKANI_LOGGER_STATE}"
exit 74
STUB
chmod +x "${logger_stub_bin}/tee"

logger_failure_status="$(run_guarded 3 "${logger_result}" \
  env \
  PATH="${logger_stub_bin}:${PATH}" \
  WANIKANI_LOGGER_STATE="${logger_state}" \
  "${timeout_runner}" 10 "${temporary_dir}/logger-failure.log" "Logger failure fixture" true)"
[[ "${logger_failure_status}" -eq 74 ]] || fail "logger failure returned ${logger_failure_status}, expected 74"
rg -q 'Output logger failed with status 74' "${temporary_dir}/logger-failure.log" ||
  fail "logger failure did not record a logger-specific diagnostic"
[[ -s "${logger_state}" ]] || fail "logger failure fixture did not publish its identity"
read -r logger_pid _ logger_sid <"${logger_state}"
assert_process_not_live "${logger_pid}" "failed logger"
assert_session_has_no_live_members "${logger_sid}" "failed logger"
assert_process_live_with_identity \
  "${unrelated_pid}" "${unrelated_sid}" "${unrelated_pgid}" \
  "logger-failure unrelated process"

logger_and_command_failure_status="$(run_guarded 3 "${temporary_dir}/logger-command-result" \
  env \
  PATH="${logger_stub_bin}:${PATH}" \
  WANIKANI_LOGGER_STATE="${temporary_dir}/logger-command-state" \
  "${timeout_runner}" 10 "${temporary_dir}/logger-command-failure.log" \
  "Logger and command failure fixture" bash -c 'exit 37')"
[[ "${logger_and_command_failure_status}" -eq 37 ]] ||
  fail "combined command/logger failure returned ${logger_and_command_failure_status}, expected command status 37"
rg -q 'Output logger failed with status 74' "${temporary_dir}/logger-command-failure.log" ||
  fail "combined command/logger failure omitted the logger diagnostic"

stub_bin="${temporary_dir}/bin"
stub_capture="${temporary_dir}/xcodebuild-environment"
stub_app_container="${temporary_dir}/app-container"
mkdir -p "${stub_bin}" "${stub_app_container}"

cat >"${stub_bin}/xcodebuild" <<'STUB'
#!/bin/bash
set -euo pipefail

{
  printf 'args='
  printf ' %q' "$@"
  printf '\nderived=%s\nresult=%s\noutput=%s\nfixture=%s\nudid=%s\nrun_id=%s\n' \
    "${IOS_DERIVED_DATA_PATH:-}" \
    "${IOS_RESULT_BUNDLE:-}" \
    "${IOS_TEST_OUTPUT_LOG:-}" \
    "${IOS_FIXTURE_STORE_PATH:-}" \
    "${IOS_SIMULATOR_UDID:-}" \
    "${IOS_UI_TEST_RUN_ID:-}"
} >>"${WANIKANI_STUB_CAPTURE}"

if [[ " $* " == *" build-for-testing "* ]]; then
  if [[ "${WANIKANI_STUB_HANG_BUILD:-0}" == "1" ]]; then
    trap '' TERM
    while true; do sleep 1; done
  fi
  mkdir -p "${IOS_DERIVED_DATA_PATH}/Build/Products"
  : >"${IOS_DERIVED_DATA_PATH}/Build/Products/WaniKani-Unit_iphonesimulator-stub.xctestrun"
else
  mkdir -p "${IOS_RESULT_BUNDLE}"
  if [[ "${WANIKANI_STUB_CREATE_MARKER:-0}" == "1" ]]; then
    marker_directory="${WANIKANI_STUB_APP_CONTAINER}/Library/Application Support/WaniKaniUITesting"
    mkdir -p "${marker_directory}"
    printf 'blocked-external-request\n' >"${marker_directory}/network-policy-violation-${IOS_UI_TEST_RUN_ID}.marker"
  fi
  if [[ "${WANIKANI_STUB_SWAP_OUTPUT_TO_SYMLINK:-0}" == "1" ]]; then
    rm -f "${IOS_TEST_OUTPUT_LOG}"
    ln -s "${WANIKANI_STUB_LOG_REDIRECT_TARGET}" "${IOS_TEST_OUTPUT_LOG}"
  elif [[ "${WANIKANI_STUB_SWAP_OUTPUT_TO_FIFO:-0}" == "1" ]]; then
    rm -f "${IOS_TEST_OUTPUT_LOG}"
    mkfifo "${IOS_TEST_OUTPUT_LOG}"
  fi
  if [[ "${WANIKANI_STUB_SWAP_RESULT_TO_SYMLINK:-0}" == "1" ]]; then
    rmdir "${IOS_RESULT_BUNDLE}"
    ln -s "${WANIKANI_STUB_RESULT_REDIRECT_TARGET}" "${IOS_RESULT_BUNDLE}"
  fi
fi
if [[ -n "${WANIKANI_STUB_XCODEBUILD_FINISHED:-}" ]]; then
  : >"${WANIKANI_STUB_XCODEBUILD_FINISHED}"
fi
exit "${WANIKANI_STUB_XCODEBUILD_STATUS:-0}"
STUB

cat >"${stub_bin}/xcrun" <<'STUB'
#!/bin/bash
set -euo pipefail

hang_until_killed() {
  trap '' TERM
  while true; do sleep 1; done
}

if [[ "$*" == "simctl get_app_container "* ]]; then
  if [[ "${WANIKANI_STUB_CONTAINER_WARNING:-0}" == "1" ]]; then
    echo "CoreSimulator warning fixture" >&2
  fi
  if [[ "${WANIKANI_STUB_HANG_POSTFLIGHT:-0}" == "1" ]] &&
    [[ -e "${WANIKANI_STUB_XCODEBUILD_FINISHED:-/nonexistent}" ]]; then
    hang_until_killed
  fi
  if [[ "${WANIKANI_STUB_CONTAINER_FAIL:-0}" == "1" ]]; then
    exit 69
  fi
  printf '%s\n' "${WANIKANI_STUB_APP_CONTAINER}"
elif [[ "$*" == "xcresulttool get build-results "* ]]; then
  if [[ -n "${WANIKANI_STUB_XCRESULT_INSPECTION_STATE:-}" ]]; then
    : >"${WANIKANI_STUB_XCRESULT_INSPECTION_STATE}"
  fi
  printf '%s\n' '{"analyzerWarningCount":0,"warningCount":0,"analyzerWarnings":[],"warnings":[]}'
elif [[ "$*" == "xcresulttool get test-results tests "* ]]; then
  python3 - <<'PY'
import json

def bundle(name, node_type, prefix, count):
    return {
        "name": name,
        "nodeType": node_type,
        "children": [
            {"name": f"{prefix}_{index}", "nodeType": "Test Case", "result": "Passed"}
            for index in range(count)
        ],
    }

print(json.dumps({"testNodes": [
    bundle("WaniKaniTests", "Unit test bundle", "unit", 205),
    bundle("WaniKaniUITests", "UI test bundle", "ui", 4),
]}))
PY
elif [[ "$*" == "simctl bootstatus "* ]] &&
  [[ "${WANIKANI_STUB_HANG_BOOTSTATUS:-0}" == "1" ]]; then
  hang_until_killed
elif [[ "$*" == "simctl boot "* || "$*" == "simctl bootstatus "* ]]; then
  if [[ "$*" == "simctl boot "* ]] &&
    [[ "${WANIKANI_STUB_DENY_ARTIFACT_ON_BOOT:-0}" == "1" ]]; then
    latch_descriptor="${WANIKANI_ARTIFACT_UNSAFE_LATCH_FD:-}"
    [[ "${latch_descriptor}" =~ ^[0-9]+$ ]] || exit 70
    eval "printf unsafe >&${latch_descriptor}"
  fi
  exit 0
else
  echo "Unexpected xcrun arguments: $*" >&2
  exit 64
fi
STUB
chmod +x "${stub_bin}/xcodebuild" "${stub_bin}/xcrun"

assert_captured_path() {
  local key="$1"
  local value="$2"
  rg -Fq "${key}=${value}" "${stub_capture}" ||
    fail "test harness did not propagate ${key}=${value}"
}

budget_status="$(run_guarded 5 "${temporary_dir}/budget-guard.log" \
  bash -c 'cd "$1"; shift; exec "$@"' _ "${scripts_dir}/.." \
  env \
  PATH="${stub_bin}:${PATH}" \
  WANIKANI_STUB_CAPTURE="${stub_capture}" \
  WANIKANI_STUB_APP_CONTAINER="${stub_app_container}" \
  IOS_TEST_TIMEOUT_SECONDS=1405 \
  IOS_DESTINATION='platform=iOS Simulator,id=STUB-UDID' \
  IOS_SIMULATOR_UDID='STUB-UDID' \
  IOS_DERIVED_DATA_PATH="${temporary_dir}/budget-derived" \
  IOS_RESULT_BUNDLE="${temporary_dir}/budget-result.xcresult" \
  IOS_TEST_OUTPUT_LOG="${temporary_dir}/budget-output.log" \
  IOS_FIXTURE_STORE_PATH="${temporary_dir}/budget-fixture" \
  IOS_UI_TEST_RUN_ID='budget-run-111' \
  "${test_script}" -quiet)"
[[ "${budget_status}" -eq 64 ]] ||
  fail "over-budget orchestration returned ${budget_status}, expected configuration status 64"

full_derived="${temporary_dir}/full-derived"
full_result="${temporary_dir}/full-result.xcresult"
full_output="${temporary_dir}/full-output.log"
full_fixture="${temporary_dir}/full-fixture"
full_run_id="full-run-123"
stale_marker="${stub_app_container}/Library/Application Support/WaniKaniUITesting/network-policy-violation-${full_run_id}.marker"
mkdir -p "$(dirname "${stale_marker}")"
printf 'stale\n' >"${stale_marker}"
: >"${stub_capture}"
(
  cd "${scripts_dir}/.."
  PATH="${stub_bin}:${PATH}" \
    WANIKANI_STUB_CAPTURE="${stub_capture}" \
    WANIKANI_STUB_APP_CONTAINER="${stub_app_container}" \
    IOS_DESTINATION='platform=iOS Simulator,id=STUB-UDID' \
    IOS_SIMULATOR_UDID='STUB-UDID' \
    IOS_DERIVED_DATA_PATH="${full_derived}" \
    IOS_RESULT_BUNDLE="${full_result}" \
    IOS_TEST_OUTPUT_LOG="${full_output}" \
    IOS_FIXTURE_STORE_PATH="${full_fixture}" \
    IOS_UI_TEST_RUN_ID="${full_run_id}" \
    ./Scripts/test.sh -quiet >/dev/null
)
assert_captured_path derived "${full_derived}"
assert_captured_path result "${full_result}"
assert_captured_path output "${full_output}"
assert_captured_path fixture "${full_fixture}"
assert_captured_path udid 'STUB-UDID'
assert_captured_path run_id "${full_run_id}"

unit_derived="${temporary_dir}/unit-derived"
unit_result="${temporary_dir}/unit-result.xcresult"
unit_output="${temporary_dir}/unit-output.log"
unit_build_output="${temporary_dir}/unit-build-output.log"
unit_fixture="${temporary_dir}/unit-fixture"
: >"${stub_capture}"
(
  cd "${scripts_dir}/.."
  PATH="${stub_bin}:${PATH}" \
    WANIKANI_STUB_CAPTURE="${stub_capture}" \
    WANIKANI_STUB_APP_CONTAINER="${stub_app_container}" \
    IOS_DESTINATION='platform=iOS Simulator,id=STUB-UDID' \
    IOS_SIMULATOR_UDID='STUB-UDID' \
    IOS_DERIVED_DATA_PATH="${unit_derived}" \
    IOS_RESULT_BUNDLE="${unit_result}" \
    IOS_TEST_OUTPUT_LOG="${unit_output}" \
    IOS_BUILD_OUTPUT_LOG="${unit_build_output}" \
    IOS_FIXTURE_STORE_PATH="${unit_fixture}" \
    ./Scripts/test-unit.sh -quiet >/dev/null
)
assert_captured_path derived "${unit_derived}"
assert_captured_path result "${unit_result}"
assert_captured_path output "${unit_output}"
assert_captured_path fixture "${unit_fixture}"
assert_captured_path udid 'STUB-UDID'

sequential_unit_safety_state="${temporary_dir}/sequential-unit-safety.state"
set +e
(
  cd "${scripts_dir}/.."
  PATH="${stub_bin}:${PATH}" \
    WANIKANI_STUB_CAPTURE="${stub_capture}" \
    WANIKANI_STUB_APP_CONTAINER="${stub_app_container}" \
    WANIKANI_STUB_DENY_ARTIFACT_ON_BOOT=1 \
    IOS_ARTIFACT_SAFETY_STATE="${sequential_unit_safety_state}" \
    IOS_DESTINATION='platform=iOS Simulator,id=STUB-UDID' \
    IOS_SIMULATOR_UDID='STUB-UDID' \
    IOS_DERIVED_DATA_PATH="${temporary_dir}/sequential-unit-derived" \
    IOS_RESULT_BUNDLE="${temporary_dir}/sequential-unit-result.xcresult" \
    IOS_TEST_OUTPUT_LOG="${temporary_dir}/sequential-unit-output.log" \
    IOS_BUILD_OUTPUT_LOG="${temporary_dir}/sequential-unit-build.log" \
    IOS_FIXTURE_STORE_PATH="${temporary_dir}/sequential-unit-fixture" \
    ./Scripts/test-unit.sh -quiet >/dev/null 2>&1
)
sequential_unit_status=$?
set -e
[[ "${sequential_unit_status}" -eq 70 ]] ||
  fail "sequential unit safety denial returned ${sequential_unit_status}, expected 70"
if python3 "${session_supervisor}" \
  --validate-artifact-safety-state "${sequential_unit_safety_state}" >/dev/null 2>&1; then
  fail "later safe unit phases overwrote an earlier unsafe phase"
fi

set +e
marker_failure_output="$(
  (
    cd "${scripts_dir}/.."
    PATH="${stub_bin}:${PATH}" \
      WANIKANI_STUB_CAPTURE="${stub_capture}" \
      WANIKANI_STUB_APP_CONTAINER="${stub_app_container}" \
      WANIKANI_STUB_CONTAINER_WARNING=1 \
      WANIKANI_STUB_CREATE_MARKER=1 \
      IOS_DESTINATION='platform=iOS Simulator,id=STUB-UDID' \
      IOS_SIMULATOR_UDID='STUB-UDID' \
      IOS_DERIVED_DATA_PATH="${temporary_dir}/marker-derived" \
      IOS_RESULT_BUNDLE="${temporary_dir}/marker-result.xcresult" \
      IOS_TEST_OUTPUT_LOG="${temporary_dir}/marker-output.log" \
      IOS_FIXTURE_STORE_PATH="${temporary_dir}/marker-fixture" \
      IOS_UI_TEST_RUN_ID='marker-run-456' \
      ./Scripts/test.sh -quiet
  ) 2>&1
)"
marker_failure_status=$?
set -e
[[ "${marker_failure_status}" -ne 0 ]] || fail "caught network-policy violation did not fail test.sh"
rg -q 'UI test process attempted an external network request' <<<"${marker_failure_output}" ||
  fail "test.sh did not explain the caught network-policy violation"
rg -q 'UI test process attempted an external network request' \
  "${temporary_dir}/marker-output.log.policy.log" ||
  fail "test.sh did not retain the network-policy violation in the policy log"

set +e
failed_test_marker_output="$(
  (
    cd "${scripts_dir}/.."
    PATH="${stub_bin}:${PATH}" \
      WANIKANI_STUB_CAPTURE="${stub_capture}" \
      WANIKANI_STUB_APP_CONTAINER="${stub_app_container}" \
      WANIKANI_STUB_CREATE_MARKER=1 \
      WANIKANI_STUB_XCODEBUILD_STATUS=42 \
      IOS_DESTINATION='platform=iOS Simulator,id=STUB-UDID' \
      IOS_SIMULATOR_UDID='STUB-UDID' \
      IOS_DERIVED_DATA_PATH="${temporary_dir}/failed-marker-derived" \
      IOS_RESULT_BUNDLE="${temporary_dir}/failed-marker-result.xcresult" \
      IOS_TEST_OUTPUT_LOG="${temporary_dir}/failed-marker-output.log" \
      IOS_FIXTURE_STORE_PATH="${temporary_dir}/failed-marker-fixture" \
      IOS_UI_TEST_RUN_ID='failed-marker-run-321' \
      ./Scripts/test.sh -quiet
  ) 2>&1
)"
failed_test_marker_status=$?
set -e
[[ "${failed_test_marker_status}" -eq 42 ]] ||
  fail "failed xcodebuild plus network marker returned ${failed_test_marker_status}, expected 42"
rg -q 'UI test process attempted an external network request' <<<"${failed_test_marker_output}" ||
  fail "test.sh skipped the network-policy diagnostic after xcodebuild failed"
rg -q 'UI test process attempted an external network request' \
  "${temporary_dir}/failed-marker-output.log.policy.log" ||
  fail "failed xcodebuild did not retain the network-policy diagnostic in the policy log"

set +e
inspection_failure_output="$(
  (
    cd "${scripts_dir}/.."
    PATH="${stub_bin}:${PATH}" \
      WANIKANI_STUB_CAPTURE="${stub_capture}" \
      WANIKANI_STUB_APP_CONTAINER="${stub_app_container}" \
      WANIKANI_STUB_CONTAINER_FAIL=1 \
      IOS_DESTINATION='platform=iOS Simulator,id=STUB-UDID' \
      IOS_SIMULATOR_UDID='STUB-UDID' \
      IOS_DERIVED_DATA_PATH="${temporary_dir}/inspection-derived" \
      IOS_RESULT_BUNDLE="${temporary_dir}/inspection-result.xcresult" \
      IOS_TEST_OUTPUT_LOG="${temporary_dir}/inspection-output.log" \
      IOS_FIXTURE_STORE_PATH="${temporary_dir}/inspection-fixture" \
      IOS_UI_TEST_RUN_ID='inspection-run-789' \
      ./Scripts/test.sh -quiet
  ) 2>&1
)"
inspection_failure_status=$?
set -e
[[ "${inspection_failure_status}" -ne 0 ]] || fail "app-container inspection failure did not fail test.sh"
rg -q 'Unable to inspect the UI test app container' <<<"${inspection_failure_output}" ||
  fail "test.sh did not explain the app-container inspection failure"
rg -q 'Unable to inspect the UI test app container' \
  "${temporary_dir}/inspection-output.log.policy.log" ||
  fail "test.sh did not retain the app-container inspection failure in the policy log"

set +e
failed_preinstall_output="$(
  (
    cd "${scripts_dir}/.."
    PATH="${stub_bin}:${PATH}" \
      WANIKANI_STUB_CAPTURE="${stub_capture}" \
      WANIKANI_STUB_APP_CONTAINER="${stub_app_container}" \
      WANIKANI_STUB_CONTAINER_FAIL=1 \
      WANIKANI_STUB_XCODEBUILD_STATUS=42 \
      IOS_DESTINATION='platform=iOS Simulator,id=STUB-UDID' \
      IOS_SIMULATOR_UDID='STUB-UDID' \
      IOS_DERIVED_DATA_PATH="${temporary_dir}/preinstall-derived" \
      IOS_RESULT_BUNDLE="${temporary_dir}/preinstall-result.xcresult" \
      IOS_TEST_OUTPUT_LOG="${temporary_dir}/preinstall-output.log" \
      IOS_FIXTURE_STORE_PATH="${temporary_dir}/preinstall-fixture" \
      IOS_UI_TEST_RUN_ID='preinstall-run-654' \
      ./Scripts/test.sh -quiet
  ) 2>&1
)"
failed_preinstall_status=$?
set -e
[[ "${failed_preinstall_status}" -eq 42 ]] ||
  fail "pre-install xcodebuild failure returned ${failed_preinstall_status}, expected 42"
if rg -q 'Unable to inspect the UI test app container' <<<"${failed_preinstall_output}"; then
  fail "pre-install xcodebuild failure emitted a misleading network-policy error"
fi

hung_boot_result="${temporary_dir}/hung-boot-result.log"
hung_boot_status="$(run_guarded 15 "${hung_boot_result}" \
  bash -c 'cd "$1"; shift; exec "$@"' _ "${scripts_dir}/.." \
  env \
  PATH="${stub_bin}:${PATH}" \
  WANIKANI_STUB_CAPTURE="${stub_capture}" \
  WANIKANI_STUB_APP_CONTAINER="${stub_app_container}" \
  WANIKANI_STUB_HANG_BOOTSTATUS=1 \
  IOS_SIMULATOR_PROBE_TIMEOUT_SECONDS=1 \
  IOS_TEST_TERMINATION_GRACE_SECONDS=1 \
  IOS_DESTINATION='platform=iOS Simulator,id=STUB-UDID' \
  IOS_SIMULATOR_UDID='STUB-UDID' \
  IOS_DERIVED_DATA_PATH="${temporary_dir}/hung-boot-derived" \
  IOS_RESULT_BUNDLE="${temporary_dir}/hung-boot-result.xcresult" \
  IOS_TEST_OUTPUT_LOG="${temporary_dir}/hung-boot-output.log" \
  IOS_FIXTURE_STORE_PATH="${temporary_dir}/hung-boot-fixture" \
  IOS_UI_TEST_RUN_ID='hung-boot-run-987' \
  "${test_script}" -quiet)"
[[ "${hung_boot_status}" -eq 0 ]] ||
  fail "bounded bootstatus probe returned ${hung_boot_status}, expected test completion"

postflight_finished="${temporary_dir}/postflight-xcodebuild-finished"
hung_postflight_result="${temporary_dir}/hung-postflight-result.log"
hung_postflight_status="$(run_guarded 15 "${hung_postflight_result}" \
  bash -c 'cd "$1"; shift; exec "$@"' _ "${scripts_dir}/.." \
  env \
  PATH="${stub_bin}:${PATH}" \
  WANIKANI_STUB_CAPTURE="${stub_capture}" \
  WANIKANI_STUB_APP_CONTAINER="${stub_app_container}" \
  WANIKANI_STUB_HANG_POSTFLIGHT=1 \
  WANIKANI_STUB_XCODEBUILD_FINISHED="${postflight_finished}" \
  IOS_SIMULATOR_PROBE_TIMEOUT_SECONDS=1 \
  IOS_TEST_TERMINATION_GRACE_SECONDS=1 \
  IOS_DESTINATION='platform=iOS Simulator,id=STUB-UDID' \
  IOS_SIMULATOR_UDID='STUB-UDID' \
  IOS_DERIVED_DATA_PATH="${temporary_dir}/hung-postflight-derived" \
  IOS_RESULT_BUNDLE="${temporary_dir}/hung-postflight-result.xcresult" \
  IOS_TEST_OUTPUT_LOG="${temporary_dir}/hung-postflight-output.log" \
  IOS_FIXTURE_STORE_PATH="${temporary_dir}/hung-postflight-fixture" \
  IOS_UI_TEST_RUN_ID='hung-postflight-run-246' \
  "${test_script}" -quiet)"
[[ "${hung_postflight_status}" -eq 1 ]] ||
  fail "bounded postflight probe returned ${hung_postflight_status}, expected policy failure 1"
rg -q 'Unable to inspect the UI test app container' \
  "${temporary_dir}/hung-postflight-output.log.policy.log" ||
  fail "bounded postflight failure was not retained in the policy log"

redirect_target="${temporary_dir}/redirect-target.log"
printf 'preserve-me\n' >"${redirect_target}"
swapped_symlink_status="$(run_guarded 15 "${temporary_dir}/swapped-symlink-result.log" \
  bash -c 'cd "$1"; shift; exec "$@"' _ "${scripts_dir}/.." \
  env \
  PATH="${stub_bin}:${PATH}" \
  WANIKANI_STUB_CAPTURE="${stub_capture}" \
  WANIKANI_STUB_APP_CONTAINER="${stub_app_container}" \
  WANIKANI_STUB_CREATE_MARKER=1 \
  WANIKANI_STUB_LOG_REDIRECT_TARGET="${redirect_target}" \
  WANIKANI_STUB_SWAP_OUTPUT_TO_SYMLINK=1 \
  WANIKANI_STUB_XCODEBUILD_STATUS=42 \
  IOS_DESTINATION='platform=iOS Simulator,id=STUB-UDID' \
  IOS_SIMULATOR_UDID='STUB-UDID' \
  IOS_DERIVED_DATA_PATH="${temporary_dir}/swapped-symlink-derived" \
  IOS_RESULT_BUNDLE="${temporary_dir}/swapped-symlink-result.xcresult" \
  IOS_TEST_OUTPUT_LOG="${temporary_dir}/swapped-symlink-output.log" \
  IOS_FIXTURE_STORE_PATH="${temporary_dir}/swapped-symlink-fixture" \
  IOS_UI_TEST_RUN_ID='swapped-symlink-run-135' \
  "${test_script}" -quiet)"
[[ "${swapped_symlink_status}" -eq 42 ]] ||
  fail "swapped output symlink returned ${swapped_symlink_status}, expected primary status 42"
[[ "$(<"${redirect_target}")" == 'preserve-me' ]] ||
  fail "postflight diagnostic followed a swapped output symlink"
rg -q 'UI test process attempted an external network request' \
  "${temporary_dir}/swapped-symlink-output.log.policy.log" ||
  fail "swapped output path lost the separate policy diagnostic"

swapped_fifo_status="$(run_guarded 15 "${temporary_dir}/swapped-fifo-result.log" \
  bash -c 'cd "$1"; shift; exec "$@"' _ "${scripts_dir}/.." \
  env \
  PATH="${stub_bin}:${PATH}" \
  WANIKANI_STUB_CAPTURE="${stub_capture}" \
  WANIKANI_STUB_APP_CONTAINER="${stub_app_container}" \
  WANIKANI_STUB_CREATE_MARKER=1 \
  WANIKANI_STUB_SWAP_OUTPUT_TO_FIFO=1 \
  WANIKANI_STUB_XCODEBUILD_STATUS=42 \
  IOS_DESTINATION='platform=iOS Simulator,id=STUB-UDID' \
  IOS_SIMULATOR_UDID='STUB-UDID' \
  IOS_DERIVED_DATA_PATH="${temporary_dir}/swapped-fifo-derived" \
  IOS_RESULT_BUNDLE="${temporary_dir}/swapped-fifo-result.xcresult" \
  IOS_TEST_OUTPUT_LOG="${temporary_dir}/swapped-fifo-output.log" \
  IOS_FIXTURE_STORE_PATH="${temporary_dir}/swapped-fifo-fixture" \
  IOS_UI_TEST_RUN_ID='swapped-fifo-run-864' \
  "${test_script}" -quiet)"
[[ "${swapped_fifo_status}" -eq 42 ]] ||
  fail "swapped output FIFO returned ${swapped_fifo_status}, expected primary status 42"
rg -q 'UI test process attempted an external network request' \
  "${temporary_dir}/swapped-fifo-output.log.policy.log" ||
  fail "swapped FIFO output path lost the separate policy diagnostic"

result_redirect_target="${temporary_dir}/result-redirect-target.xcresult"
result_inspection_state="${temporary_dir}/result-inspection-state"
mkdir "${result_redirect_target}"
printf 'preserve-me\n' >"${result_redirect_target}/preserve.txt"
swapped_result_status="$(run_guarded 15 "${temporary_dir}/swapped-result-run.log" \
  bash -c 'cd "$1"; shift; exec "$@"' _ "${scripts_dir}/.." \
  env \
  PATH="${stub_bin}:${PATH}" \
  WANIKANI_STUB_CAPTURE="${stub_capture}" \
  WANIKANI_STUB_APP_CONTAINER="${stub_app_container}" \
  WANIKANI_STUB_RESULT_REDIRECT_TARGET="${result_redirect_target}" \
  WANIKANI_STUB_SWAP_RESULT_TO_SYMLINK=1 \
  WANIKANI_STUB_XCRESULT_INSPECTION_STATE="${result_inspection_state}" \
  IOS_DESTINATION='platform=iOS Simulator,id=STUB-UDID' \
  IOS_SIMULATOR_UDID='STUB-UDID' \
  IOS_DERIVED_DATA_PATH="${temporary_dir}/swapped-result-derived" \
  IOS_RESULT_BUNDLE="${temporary_dir}/swapped-result.xcresult" \
  IOS_TEST_OUTPUT_LOG="${temporary_dir}/swapped-result-output.log" \
  IOS_FIXTURE_STORE_PATH="${temporary_dir}/swapped-result-fixture" \
  IOS_UI_TEST_RUN_ID='swapped-result-run-753' \
  "${test_script}" -quiet)"
[[ "${swapped_result_status}" -eq 73 ]] ||
  fail "successful result-bundle replacement returned ${swapped_result_status}, expected fail-closed status 73"
[[ ! -e "${result_inspection_state}" ]] ||
  fail "runtime-warning inspection followed a replacement result-bundle symlink"
[[ "$(<"${result_redirect_target}/preserve.txt")" == 'preserve-me' ]] ||
  fail "result-bundle validation modified the replacement target"

failed_result_inspection_state="${temporary_dir}/failed-result-inspection-state"
swapped_failed_result_status="$(run_guarded 15 "${temporary_dir}/swapped-failed-result-run.log" \
  bash -c 'cd "$1"; shift; exec "$@"' _ "${scripts_dir}/.." \
  env \
  PATH="${stub_bin}:${PATH}" \
  WANIKANI_STUB_CAPTURE="${stub_capture}" \
  WANIKANI_STUB_APP_CONTAINER="${stub_app_container}" \
  WANIKANI_STUB_RESULT_REDIRECT_TARGET="${result_redirect_target}" \
  WANIKANI_STUB_SWAP_RESULT_TO_SYMLINK=1 \
  WANIKANI_STUB_XCRESULT_INSPECTION_STATE="${failed_result_inspection_state}" \
  WANIKANI_STUB_XCODEBUILD_STATUS=42 \
  IOS_DESTINATION='platform=iOS Simulator,id=STUB-UDID' \
  IOS_SIMULATOR_UDID='STUB-UDID' \
  IOS_DERIVED_DATA_PATH="${temporary_dir}/swapped-failed-result-derived" \
  IOS_RESULT_BUNDLE="${temporary_dir}/swapped-failed-result.xcresult" \
  IOS_TEST_OUTPUT_LOG="${temporary_dir}/swapped-failed-result-output.log" \
  IOS_FIXTURE_STORE_PATH="${temporary_dir}/swapped-failed-result-fixture" \
  IOS_UI_TEST_RUN_ID='swapped-failed-result-run-951' \
  "${test_script}" -quiet)"
[[ "${swapped_failed_result_status}" -eq 42 ]] ||
  fail "failed result-bundle replacement returned ${swapped_failed_result_status}, expected primary status 42"
[[ ! -e "${failed_result_inspection_state}" ]] ||
  fail "failed xcodebuild inspected a replacement result-bundle symlink"

unit_result_inspection_state="${temporary_dir}/unit-result-inspection-state"
swapped_unit_result_status="$(run_guarded 15 "${temporary_dir}/swapped-unit-result-run.log" \
  bash -c 'cd "$1"; shift; exec "$@"' _ "${scripts_dir}/.." \
  env \
  PATH="${stub_bin}:${PATH}" \
  WANIKANI_STUB_CAPTURE="${stub_capture}" \
  WANIKANI_STUB_APP_CONTAINER="${stub_app_container}" \
  WANIKANI_STUB_RESULT_REDIRECT_TARGET="${result_redirect_target}" \
  WANIKANI_STUB_SWAP_RESULT_TO_SYMLINK=1 \
  WANIKANI_STUB_XCRESULT_INSPECTION_STATE="${unit_result_inspection_state}" \
  IOS_DESTINATION='platform=iOS Simulator,id=STUB-UDID' \
  IOS_SIMULATOR_UDID='STUB-UDID' \
  IOS_DERIVED_DATA_PATH="${temporary_dir}/swapped-unit-result-derived" \
  IOS_RESULT_BUNDLE="${temporary_dir}/swapped-unit-result.xcresult" \
  IOS_TEST_OUTPUT_LOG="${temporary_dir}/swapped-unit-result-output.log" \
  IOS_BUILD_OUTPUT_LOG="${temporary_dir}/swapped-unit-result-build.log" \
  IOS_FIXTURE_STORE_PATH="${temporary_dir}/swapped-unit-result-fixture" \
  "${unit_test_script}" -quiet)"
[[ "${swapped_unit_result_status}" -eq 73 ]] ||
  fail "unit result-bundle replacement returned ${swapped_unit_result_status}, expected fail-closed status 73"
[[ ! -e "${unit_result_inspection_state}" ]] ||
  fail "unit-test completion accepted a replacement result-bundle symlink"

hung_build_status="$(run_guarded 15 "${temporary_dir}/hung-build-result.log" \
  bash -c 'cd "$1"; shift; exec "$@"' _ "${scripts_dir}/.." \
  env \
  PATH="${stub_bin}:${PATH}" \
  WANIKANI_STUB_CAPTURE="${stub_capture}" \
  WANIKANI_STUB_APP_CONTAINER="${stub_app_container}" \
  WANIKANI_STUB_HANG_BUILD=1 \
  IOS_BUILD_FOR_TESTING_TIMEOUT_SECONDS=1 \
  IOS_TEST_TERMINATION_GRACE_SECONDS=1 \
  IOS_DESTINATION='platform=iOS Simulator,id=STUB-UDID' \
  IOS_SIMULATOR_UDID='STUB-UDID' \
  IOS_DERIVED_DATA_PATH="${temporary_dir}/hung-build-derived" \
  IOS_RESULT_BUNDLE="${temporary_dir}/hung-build-result.xcresult" \
  IOS_TEST_OUTPUT_LOG="${temporary_dir}/hung-build-output.log" \
  IOS_BUILD_OUTPUT_LOG="${temporary_dir}/hung-build-phase.log" \
  IOS_FIXTURE_STORE_PATH="${temporary_dir}/hung-build-fixture" \
  "${unit_test_script}" -quiet)"
[[ "${hung_build_status}" -eq 143 ]] ||
  fail "hung build-for-testing returned ${hung_build_status}, expected bounded status 143"
rg -q 'Timed out after 1s' "${temporary_dir}/hung-build-phase.log" ||
  fail "hung build-for-testing timeout was not retained"

echo "Test harness isolation regression tests passed."
