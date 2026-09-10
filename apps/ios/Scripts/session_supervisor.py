#!/usr/bin/env python3
"""Run a command inside one isolated POSIX session and clean that exact session.

The ownership boundary is the session created by ``Popen(start_new_session=True)``. A descendant
that deliberately creates another session leaves this supervisor's ownership boundary and is not
treated as owned. No process is selected by name, ancestry, or a caller-owned process group.
"""

import fcntl
import math
import os
from pathlib import Path
import re
import secrets
import signal
import stat
import subprocess
import sys
import time


PROCESS_STATE_PATTERN = re.compile(r"[DIRSTtUWXZ][+<>AELNSsVWXl]*\Z")
PROCESS_INSPECTION_ATTEMPT_TIMEOUT_SECONDS = 2.0
PROCESS_INSPECTION_PHASE_TIMEOUT_SECONDS = 30.0
INSPECTION_INTERVAL_SECONDS = 0.05
SETUP_ERROR_STATUS = 73
CLEANUP_ERROR_STATUS = 70
ARTIFACT_INTEGRITY_MARKER_PREFIX = ".wanikani-artifact-integrity-"
ARTIFACT_SAFETY_SAFE_PAYLOAD = b"wanikani-artifact-safe-v1\n"
ARTIFACT_SAFETY_UNSAFE_PAYLOAD = b"wanikani-artifact-unsafe-v1\n"
ARTIFACT_UNSAFE_LATCH_ENVIRONMENT_VARIABLE = (
    "WANIKANI_ARTIFACT_UNSAFE_LATCH_FD"
)
CANCELLATION_SIGNAL_STATUS = {
    signal.SIGHUP: 129,
    signal.SIGINT: 130,
    signal.SIGTERM: 143,
}


class SessionInspectionError(RuntimeError):
    """The owned session could not be inspected safely."""


class TransientSessionInspectionError(SessionInspectionError):
    """A bounded process inspection failed in a way that may be retried."""


class SessionInspectionDeadlineExpired(SessionInspectionError):
    """The current bounded inspection phase exhausted its deadline."""


class SessionSnapshotRace(SessionInspectionError):
    """An owned process changed process groups during inspection."""


class SupervisorSignal(Exception):
    def __init__(self, status):
        super().__init__(status)
        self.status = status


class CancellationSignalLatch:
    """Block cancellation re-entry and preserve the first received signal status."""

    def __init__(self):
        self.blocked_signals = set(CANCELLATION_SIGNAL_STATUS)
        self.status = None

    def latch(self, signal_number):
        # Python dispatches handlers on the main thread. Block the complete cancellation set
        # before touching latch state so a different rapid signal cannot interrupt diagnostics
        # or re-enter cleanup after this handler returns.
        signal.pthread_sigmask(signal.SIG_BLOCK, self.blocked_signals)
        if self.status is None:
            self.status = CANCELLATION_SIGNAL_STATUS[signal_number]
        return self.status


def validate_unsafe_latch_writer(file_descriptor):
    try:
        descriptor_status = os.fstat(file_descriptor)
        descriptor_flags = fcntl.fcntl(file_descriptor, fcntl.F_GETFL)
    except OSError as error:
        raise RuntimeError("unsafe latch writer is not a valid descriptor") from error
    if (
        file_descriptor < 3
        or not stat.S_ISFIFO(descriptor_status.st_mode)
        or (descriptor_flags & os.O_ACCMODE) != os.O_WRONLY
        or not descriptor_flags & os.O_NONBLOCK
    ):
        raise RuntimeError(
            "unsafe latch must be a nonblocking write-only pipe descriptor"
        )


def configure_unsafe_latch_writer(file_descriptor):
    try:
        descriptor_status = os.fstat(file_descriptor)
        descriptor_flags = fcntl.fcntl(file_descriptor, fcntl.F_GETFL)
    except OSError as error:
        raise RuntimeError("unsafe latch writer is not a valid descriptor") from error
    if (
        file_descriptor < 3
        or not stat.S_ISFIFO(descriptor_status.st_mode)
        or (descriptor_flags & os.O_ACCMODE) != os.O_WRONLY
    ):
        raise RuntimeError("unsafe latch must be a write-only pipe descriptor")
    fcntl.fcntl(
        file_descriptor,
        fcntl.F_SETFL,
        descriptor_flags | os.O_NONBLOCK,
    )
    validate_unsafe_latch_writer(file_descriptor)


def inherited_unsafe_latch_writer():
    value = os.environ.get(ARTIFACT_UNSAFE_LATCH_ENVIRONMENT_VARIABLE)
    if value is None:
        return None
    if not value.isdigit():
        raise RuntimeError("unsafe latch descriptor is malformed")
    file_descriptor = int(value)
    validate_unsafe_latch_writer(file_descriptor)
    return file_descriptor


def write_unsafe_latch_denial(file_descriptor):
    if file_descriptor is None:
        return False
    try:
        validate_unsafe_latch_writer(file_descriptor)
        return os.write(file_descriptor, b"unsafe\n") > 0
    except (OSError, RuntimeError):
        return False


def unsafe_latch_reached_clean_eof(file_descriptor):
    """Return true only when a valid pipe read end has no data and no writers."""
    try:
        descriptor_status = os.fstat(file_descriptor)
        descriptor_flags = fcntl.fcntl(file_descriptor, fcntl.F_GETFL)
        if (
            file_descriptor < 3
            or not stat.S_ISFIFO(descriptor_status.st_mode)
            or descriptor_flags & os.O_ACCMODE != os.O_RDONLY
        ):
            return False
        fcntl.fcntl(
            file_descriptor,
            fcntl.F_SETFL,
            descriptor_flags | os.O_NONBLOCK,
        )
        return os.read(file_descriptor, 1) == b""
    except (BlockingIOError, OSError):
        return False


def prepare_child_process(inherited_signal_mask):
    """Restore the signal mask inherited from the supervisor's caller.

    The supervisor is a single-threaded command-line process. Keeping this pre-exec hook limited
    to a signal-mask operation avoids the usual threaded ``preexec_fn`` risk.
    """
    signal.pthread_sigmask(signal.SIG_SETMASK, inherited_signal_mask)


def inspect_live_session_members(
    owned_session_id,
    snapshot,
    get_session_id=os.getsid,
    get_process_group_id=os.getpgid,
):
    """Return non-zombie ``(pid, pgid)`` members of one exact session."""
    if not snapshot.strip():
        raise SessionInspectionError("process snapshot was empty")

    members = []
    for line in snapshot.splitlines():
        fields = line.split()
        if len(fields) != 3 or not fields[0].isdigit() or not fields[1].isdigit():
            raise SessionInspectionError(f"malformed process snapshot row: {line!r}")
        process_id, process_group_id = map(int, fields[:2])
        if process_id < 1:
            raise SessionInspectionError(f"unsafe process snapshot row: {line!r}")

        try:
            session_id = get_session_id(process_id)
        except ProcessLookupError:
            continue
        except OSError as error:
            raise SessionInspectionError(
                f"unable to resolve session for process {process_id}: {error}"
            ) from error
        if session_id != owned_session_id:
            continue
        if process_group_id < 1:
            raise SessionInspectionError(f"unsafe owned-session row: {line!r}")

        try:
            inspected_group_id = get_process_group_id(process_id)
        except ProcessLookupError:
            continue
        except OSError as error:
            raise SessionInspectionError(
                f"unable to resolve group for owned process {process_id}: {error}"
            ) from error
        if inspected_group_id != process_group_id:
            raise SessionSnapshotRace(
                f"owned process {process_id} changed groups during inspection"
            )
        if PROCESS_STATE_PATTERN.fullmatch(fields[2]) is None:
            raise SessionInspectionError(f"malformed owned-session row: {line!r}")
        if not fields[2].startswith("Z"):
            members.append((process_id, process_group_id))
    return members


def query_live_session_members(
    owned_session_id,
    inspection_timeout_seconds=PROCESS_INSPECTION_ATTEMPT_TIMEOUT_SECONDS,
    run_process=subprocess.run,
    get_session_id=os.getsid,
    get_process_group_id=os.getpgid,
):
    try:
        result = run_process(
            ["/bin/ps", "-axo", "pid=,pgid=,stat="],
            capture_output=True,
            text=True,
            check=False,
            timeout=inspection_timeout_seconds,
        )
    except subprocess.TimeoutExpired as error:
        raise TransientSessionInspectionError("process inspection timed out") from error
    except OSError as error:
        raise SessionInspectionError(f"process inspection failed: {error}") from error
    if result.returncode != 0:
        raise SessionInspectionError(
            f"process inspection returned status {result.returncode}"
        )
    return inspect_live_session_members(
        owned_session_id,
        result.stdout,
        get_session_id=get_session_id,
        get_process_group_id=get_process_group_id,
    )


def validate_session_leader(
    process,
    owned_session_id,
    get_session_id=os.getsid,
    get_process_group_id=os.getpgid,
):
    """Validate a live leader without reaping an observed zombie identity anchor."""
    try:
        session_id = get_session_id(process.pid)
        process_group_id = get_process_group_id(process.pid)
    except ProcessLookupError:
        return False
    except OSError as error:
        raise SessionInspectionError(
            f"unable to validate session leader {process.pid}: {error}"
        ) from error
    if (session_id, process_group_id) != (owned_session_id, owned_session_id):
        raise SessionInspectionError("guarded session leader identity changed")
    return True


def terminate_validated_leader(
    process,
    owned_session_id,
    get_session_id=os.getsid,
    get_process_group_id=os.getpgid,
    kill_process_group=os.killpg,
):
    """Kill only the still-live, revalidated leader group after broader inspection fails."""
    if not validate_session_leader(
        process,
        owned_session_id,
        get_session_id=get_session_id,
        get_process_group_id=get_process_group_id,
    ):
        return
    try:
        kill_process_group(owned_session_id, signal.SIGKILL)
    except ProcessLookupError:
        return
    except OSError as error:
        raise SessionInspectionError(
            f"unable to terminate validated session leader group {owned_session_id}: {error}"
        ) from error


def signal_recorded_session_if_owned(
    owned_session_id,
    anchor_process_id,
    anchor_process_group_id,
    forbidden_session_ids,
    forbidden_group_ids,
    signal_number,
    inspect_members=None,
    get_session_id=os.getsid,
    get_process_group_id=os.getpgid,
    kill_process_group=os.killpg,
    monotonic=time.monotonic,
):
    """Signal an exact recorded session only while its anchor identity is still owned."""
    if inspect_members is None:
        inspect_members = inspect_until_stable
    if (
        owned_session_id <= 1
        or anchor_process_id <= 1
        or anchor_process_group_id <= 1
        or owned_session_id in forbidden_session_ids
        or anchor_process_group_id in forbidden_group_ids
    ):
        return False

    try:
        members = inspect_members(
            owned_session_id,
            monotonic() + PROCESS_INSPECTION_PHASE_TIMEOUT_SECONDS,
        )
    except SessionInspectionError:
        return False
    if (anchor_process_id, anchor_process_group_id) not in members:
        return False

    try:
        anchor_is_owned = (
            get_session_id(anchor_process_id) == owned_session_id
            and get_process_group_id(anchor_process_id) == anchor_process_group_id
        )
    except (ProcessLookupError, OSError):
        return False
    if not anchor_is_owned:
        return False

    signal_owned_groups(
        owned_session_id,
        members,
        forbidden_group_ids,
        signal_number,
        get_session_id=get_session_id,
        get_process_group_id=get_process_group_id,
        kill_process_group=kill_process_group,
    )
    return True


def revalidated_owned_groups(
    owned_session_id,
    members,
    forbidden_group_ids,
    get_session_id=os.getsid,
    get_process_group_id=os.getpgid,
):
    process_groups = {}
    for process_id, process_group_id in members:
        process_groups.setdefault(process_group_id, []).append(process_id)

    for process_group_id, process_ids in process_groups.items():
        if process_group_id <= 1 or process_group_id in forbidden_group_ids:
            raise SessionInspectionError(
                f"refusing to signal non-owned process group {process_group_id}"
            )
        group_is_owned = False
        for process_id in process_ids:
            try:
                group_is_owned = (
                    get_session_id(process_id) == owned_session_id
                    and get_process_group_id(process_id) == process_group_id
                )
            except ProcessLookupError:
                continue
            except OSError as error:
                raise SessionInspectionError(
                    f"unable to revalidate owned process {process_id}: {error}"
                ) from error
            if group_is_owned:
                break
        if group_is_owned:
            # Yield instead of accumulating so the caller signals this group before any later
            # group is revalidated. That keeps the validation-to-signal window per group narrow.
            yield process_group_id


def signal_owned_groups(
    owned_session_id,
    members,
    forbidden_group_ids,
    signal_number,
    get_session_id=os.getsid,
    get_process_group_id=os.getpgid,
    kill_process_group=os.killpg,
):
    for process_group_id in revalidated_owned_groups(
        owned_session_id,
        members,
        forbidden_group_ids,
        get_session_id=get_session_id,
        get_process_group_id=get_process_group_id,
    ):
        try:
            kill_process_group(process_group_id, signal_number)
        except ProcessLookupError:
            continue
        except OSError as error:
            raise SessionInspectionError(
                f"unable to signal owned process group {process_group_id}: {error}"
            ) from error


def inspect_until_stable(
    owned_session_id,
    deadline,
    query_members=query_live_session_members,
    monotonic=time.monotonic,
    sleep=time.sleep,
):
    last_transient_error = None
    while True:
        remaining_seconds = deadline - monotonic()
        if remaining_seconds <= 0:
            detail = (
                f" after transient failure: {last_transient_error}"
                if last_transient_error is not None
                else ""
            )
            raise SessionInspectionDeadlineExpired(
                f"process inspection deadline expired{detail}"
            ) from last_transient_error
        try:
            return query_members(
                owned_session_id,
                min(PROCESS_INSPECTION_ATTEMPT_TIMEOUT_SECONDS, remaining_seconds),
            )
        except (SessionSnapshotRace, TransientSessionInspectionError) as error:
            last_transient_error = error
            remaining_seconds = deadline - monotonic()
            if remaining_seconds <= 0:
                continue
            sleep(min(INSPECTION_INTERVAL_SECONDS, remaining_seconds))


def wait_for_session_exit(
    owned_session_id,
    deadline,
    inspect_members=inspect_until_stable,
    monotonic=time.monotonic,
    sleep=time.sleep,
):
    while True:
        remaining_seconds = deadline - monotonic()
        if remaining_seconds <= 0:
            return False
        try:
            members = inspect_members(owned_session_id, deadline)
        except SessionInspectionDeadlineExpired:
            return False
        if not members:
            return True
        remaining_seconds = deadline - monotonic()
        if remaining_seconds <= 0:
            return False
        sleep(min(INSPECTION_INTERVAL_SECONDS, remaining_seconds))


def clean_owned_session(
    process,
    owned_session_id,
    forbidden_group_ids,
    termination_grace_seconds,
    kill_verification_seconds,
    diagnostic,
    leader_exit_observed=False,
    inspect_members=inspect_until_stable,
    wait_for_exit=wait_for_session_exit,
    signal_groups=signal_owned_groups,
    monotonic=time.monotonic,
    sleep=time.sleep,
):
    if not leader_exit_observed:
        validate_session_leader(process, owned_session_id)
    initial_inspection_deadline = (
        monotonic() + PROCESS_INSPECTION_PHASE_TIMEOUT_SECONDS
    )
    members = inspect_members(owned_session_id, initial_inspection_deadline)
    if not members:
        return True
    signal_groups(
        owned_session_id,
        members,
        forbidden_group_ids,
        signal.SIGTERM,
    )
    term_deadline = monotonic() + termination_grace_seconds
    if wait_for_exit(owned_session_id, term_deadline):
        return True

    diagnostic(
        f"Owned process session {owned_session_id} ignored SIGTERM for "
        f"{termination_grace_seconds:g}s; sending SIGKILL to owned process groups."
    )
    kill_deadline = monotonic() + kill_verification_seconds
    while True:
        if monotonic() >= kill_deadline:
            return False
        members = inspect_members(owned_session_id, kill_deadline)
        if not members:
            return True
        if monotonic() >= kill_deadline:
            return False
        signal_groups(
            owned_session_id,
            members,
            forbidden_group_ids,
            signal.SIGKILL,
        )
        remaining_seconds = kill_deadline - monotonic()
        if remaining_seconds <= 0:
            return False
        sleep(min(INSPECTION_INTERVAL_SECONDS, remaining_seconds))


def parse_positive_number(value, description, allow_fraction=False):
    try:
        number = float(value) if allow_fraction else int(value)
    except ValueError as error:
        raise ValueError(f"{description} must be a positive number") from error
    if not math.isfinite(number) or number <= 0:
        raise ValueError(f"{description} must be a positive number")
    return number


def open_verified_directory(directory, create_missing=True):
    """Open an absolute directory without following any symlink component."""
    absolute_directory = Path(os.path.abspath(os.fspath(directory)))
    directory_flags = os.O_RDONLY
    directory_flags |= getattr(os, "O_DIRECTORY", 0)
    directory_flags |= getattr(os, "O_NOFOLLOW", 0)
    directory_flags |= getattr(os, "O_CLOEXEC", 0)
    current_file_descriptor = os.open("/", directory_flags)
    try:
        for component in absolute_directory.parts[1:]:
            if component in {"", "."}:
                continue
            try:
                next_file_descriptor = os.open(
                    component,
                    directory_flags,
                    dir_fd=current_file_descriptor,
                )
            except FileNotFoundError:
                if not create_missing:
                    raise
                os.mkdir(component, 0o777, dir_fd=current_file_descriptor)
                next_file_descriptor = os.open(
                    component,
                    directory_flags,
                    dir_fd=current_file_descriptor,
                )
            os.close(current_file_descriptor)
            current_file_descriptor = next_file_descriptor
        return current_file_descriptor
    except Exception:
        os.close(current_file_descriptor)
        raise


def validate_existing_output_entry(parent_file_descriptor, output_name):
    try:
        existing_status = os.stat(
            output_name,
            dir_fd=parent_file_descriptor,
            follow_symlinks=False,
        )
    except FileNotFoundError:
        return
    if not stat.S_ISREG(existing_status.st_mode) or existing_status.st_nlink != 1:
        raise RuntimeError("existing output path is not a single-link regular file")


def prepare_output_log(output_log):
    parent_file_descriptor = None
    temporary_file_descriptor = None
    temporary_name = None
    try:
        output_log = Path(output_log)
        if output_log.name in {"", ".", ".."}:
            raise RuntimeError("output path must name a file")
        absolute_parent = Path(os.path.abspath(os.fspath(output_log.parent)))
        parent_file_descriptor = open_verified_directory(absolute_parent)
        validate_existing_output_entry(parent_file_descriptor, output_log.name)
        open_flags = os.O_WRONLY | os.O_CREAT | os.O_EXCL | os.O_APPEND
        open_flags |= getattr(os, "O_CLOEXEC", 0)
        open_flags |= getattr(os, "O_NOFOLLOW", 0)
        for _ in range(128):
            temporary_name = (
                f".{output_log.name}.supervisor-{os.getpid()}-{secrets.token_hex(8)}"
            )
            try:
                temporary_file_descriptor = os.open(
                    temporary_name,
                    open_flags,
                    0o666,
                    dir_fd=parent_file_descriptor,
                )
                break
            except FileExistsError:
                continue
        if temporary_file_descriptor is None:
            raise RuntimeError("unable to allocate a unique output-log file")
        temporary_status = os.fstat(temporary_file_descriptor)
        if not stat.S_ISREG(temporary_status.st_mode) or temporary_status.st_nlink != 1:
            raise RuntimeError("new output log is not a single-link regular file")
        os.replace(
            temporary_name,
            output_log.name,
            src_dir_fd=parent_file_descriptor,
            dst_dir_fd=parent_file_descriptor,
        )
        temporary_name = None
        result_file_descriptor = temporary_file_descriptor
        temporary_file_descriptor = None
        result_parent_file_descriptor = parent_file_descriptor
        parent_file_descriptor = None
        return (
            result_file_descriptor,
            result_parent_file_descriptor,
            output_log.name,
            absolute_parent,
        )
    except (OSError, RuntimeError) as error:
        raise RuntimeError(f"Unable to create output log: {output_log}: {error}") from error
    finally:
        if temporary_name is not None and parent_file_descriptor is not None:
            try:
                os.unlink(temporary_name, dir_fd=parent_file_descriptor)
            except OSError:
                pass
        if temporary_file_descriptor is not None:
            os.close(temporary_file_descriptor)
        if parent_file_descriptor is not None:
            os.close(parent_file_descriptor)


def validate_output_log_identity(
    output_log_file_descriptor,
    parent_file_descriptor,
    output_name,
):
    """Require the published path to retain the exact regular file opened at setup."""
    opened_status = os.fstat(output_log_file_descriptor)
    try:
        published_status = os.stat(
            output_name,
            dir_fd=parent_file_descriptor,
            follow_symlinks=False,
        )
    except FileNotFoundError as error:
        raise RuntimeError("published output log no longer exists") from error
    if (
        not stat.S_ISREG(opened_status.st_mode)
        or opened_status.st_nlink != 1
        or not stat.S_ISREG(published_status.st_mode)
        or published_status.st_nlink != 1
    ):
        raise RuntimeError("published output log is not a single-link regular file")
    if (
        opened_status.st_dev != published_status.st_dev
        or opened_status.st_ino != published_status.st_ino
    ):
        raise RuntimeError("published output log identity changed during supervision")


def validate_directory_path_identity(directory, retained_file_descriptor):
    """Require one published no-follow path to resolve to its retained directory FD."""
    reopened_file_descriptor = None
    try:
        try:
            reopened_file_descriptor = open_verified_directory(
                directory,
                create_missing=False,
            )
        except OSError as error:
            raise RuntimeError(
                "published output parent path no longer resolves safely"
            ) from error
        retained_status = os.fstat(retained_file_descriptor)
        reopened_status = os.fstat(reopened_file_descriptor)
        if (
            not stat.S_ISDIR(retained_status.st_mode)
            or not stat.S_ISDIR(reopened_status.st_mode)
            or retained_status.st_dev != reopened_status.st_dev
            or retained_status.st_ino != reopened_status.st_ino
        ):
            raise RuntimeError("published output parent identity changed")
    finally:
        if reopened_file_descriptor is not None:
            os.close(reopened_file_descriptor)


def write_file_descriptor_contents(file_descriptor, contents):
    os.ftruncate(file_descriptor, 0)
    os.lseek(file_descriptor, 0, os.SEEK_SET)
    remaining = contents
    while remaining:
        written = os.write(file_descriptor, remaining)
        if written <= 0:
            raise OSError("artifact-safety state write made no progress")
        remaining = remaining[written:]
    os.fsync(file_descriptor)


def prepare_artifact_safety_state(artifact_safety_state):
    """Create a retained, initially unsafe state file before any command can start."""
    state_file_descriptor = None
    parent_file_descriptor = None
    try:
        (
            state_file_descriptor,
            parent_file_descriptor,
            state_name,
            parent_path,
        ) = prepare_output_log(artifact_safety_state)
        os.fchmod(state_file_descriptor, 0o600)
        write_file_descriptor_contents(
            state_file_descriptor,
            ARTIFACT_SAFETY_UNSAFE_PAYLOAD,
        )
        validate_directory_path_identity(parent_path, parent_file_descriptor)
        validate_output_log_identity(
            state_file_descriptor,
            parent_file_descriptor,
            state_name,
        )
        result = (
            state_file_descriptor,
            parent_file_descriptor,
            state_name,
            parent_path,
        )
        state_file_descriptor = None
        parent_file_descriptor = None
        return result
    except (OSError, RuntimeError) as error:
        raise RuntimeError(
            f"Unable to create artifact-safety state: {artifact_safety_state}: {error}"
        ) from error
    finally:
        if state_file_descriptor is not None:
            os.close(state_file_descriptor)
        if parent_file_descriptor is not None:
            os.close(parent_file_descriptor)


def validate_artifact_safety_file_identity(
    state_file_descriptor,
    parent_file_descriptor,
    state_name,
):
    validate_output_log_identity(
        state_file_descriptor,
        parent_file_descriptor,
        state_name,
    )
    opened_status = os.fstat(state_file_descriptor)
    if stat.S_IMODE(opened_status.st_mode) != 0o600:
        raise RuntimeError("artifact-safety state permissions changed")


def invalidate_published_artifact_safety_state(artifact_safety_state):
    """Make a replaced real state file fail validation without following links."""
    artifact_safety_state = Path(artifact_safety_state)
    parent_file_descriptor = None
    state_file_descriptor = None
    try:
        parent_path = Path(
            os.path.abspath(os.fspath(artifact_safety_state.parent))
        )
        parent_file_descriptor = open_verified_directory(
            parent_path,
            create_missing=False,
        )
        state_status = os.stat(
            artifact_safety_state.name,
            dir_fd=parent_file_descriptor,
            follow_symlinks=False,
        )
        if not stat.S_ISREG(state_status.st_mode) or state_status.st_nlink != 1:
            raise RuntimeError("published artifact-safety state is not a regular file")
        state_flags = os.O_WRONLY | getattr(os, "O_NOFOLLOW", 0)
        state_flags |= getattr(os, "O_CLOEXEC", 0)
        state_file_descriptor = os.open(
            artifact_safety_state.name,
            state_flags,
            dir_fd=parent_file_descriptor,
        )
        opened_status = os.fstat(state_file_descriptor)
        if (
            not stat.S_ISREG(opened_status.st_mode)
            or opened_status.st_nlink != 1
            or opened_status.st_dev != state_status.st_dev
            or opened_status.st_ino != state_status.st_ino
        ):
            raise RuntimeError("published artifact-safety state identity changed")
        os.fchmod(state_file_descriptor, 0o600)
        write_file_descriptor_contents(
            state_file_descriptor,
            ARTIFACT_SAFETY_UNSAFE_PAYLOAD,
        )
        validate_directory_path_identity(parent_path, parent_file_descriptor)
        validate_artifact_safety_file_identity(
            state_file_descriptor,
            parent_file_descriptor,
            artifact_safety_state.name,
        )
    finally:
        if state_file_descriptor is not None:
            os.close(state_file_descriptor)
        if parent_file_descriptor is not None:
            os.close(parent_file_descriptor)


def finalize_artifact_safety_state(
    artifact_safety_state,
    state_file_descriptor,
    parent_file_descriptor,
    state_name,
    parent_path,
    is_safe,
):
    """Publish one exact outcome only after cleanup and artifact validation finish."""
    payload = (
        ARTIFACT_SAFETY_SAFE_PAYLOAD
        if is_safe
        else ARTIFACT_SAFETY_UNSAFE_PAYLOAD
    )
    try:
        validate_directory_path_identity(parent_path, parent_file_descriptor)
        validate_artifact_safety_file_identity(
            state_file_descriptor,
            parent_file_descriptor,
            state_name,
        )
        write_file_descriptor_contents(state_file_descriptor, payload)
        validate_directory_path_identity(parent_path, parent_file_descriptor)
        validate_artifact_safety_file_identity(
            state_file_descriptor,
            parent_file_descriptor,
            state_name,
        )
    except (OSError, RuntimeError):
        try:
            invalidate_published_artifact_safety_state(artifact_safety_state)
        except (OSError, RuntimeError):
            pass
        return False
    return True


def validate_artifact_safety_state_securely(artifact_safety_state):
    """Accept only an exact, no-follow safe attestation at its published path."""
    artifact_safety_state = Path(artifact_safety_state)
    parent_file_descriptor = None
    state_file_descriptor = None
    try:
        parent_path = Path(
            os.path.abspath(os.fspath(artifact_safety_state.parent))
        )
        parent_file_descriptor = open_verified_directory(
            parent_path,
            create_missing=False,
        )
        state_flags = os.O_RDONLY | getattr(os, "O_NONBLOCK", 0)
        state_flags |= getattr(os, "O_NOFOLLOW", 0)
        state_flags |= getattr(os, "O_CLOEXEC", 0)
        state_file_descriptor = os.open(
            artifact_safety_state.name,
            state_flags,
            dir_fd=parent_file_descriptor,
        )
        validate_artifact_safety_file_identity(
            state_file_descriptor,
            parent_file_descriptor,
            artifact_safety_state.name,
        )
        payload = os.read(
            state_file_descriptor,
            len(ARTIFACT_SAFETY_SAFE_PAYLOAD) + 1,
        )
        if payload != ARTIFACT_SAFETY_SAFE_PAYLOAD:
            raise RuntimeError("artifact-safety state did not attest safe completion")
        validate_directory_path_identity(parent_path, parent_file_descriptor)
        validate_artifact_safety_file_identity(
            state_file_descriptor,
            parent_file_descriptor,
            artifact_safety_state.name,
        )
    except (OSError, RuntimeError) as error:
        raise RuntimeError(
            f"Unable to validate artifact-safety state: {artifact_safety_state}: {error}"
        ) from error
    finally:
        if state_file_descriptor is not None:
            os.close(state_file_descriptor)
        if parent_file_descriptor is not None:
            os.close(parent_file_descriptor)


def record_output_integrity_failure(parent_file_descriptor):
    """Publish a post-cleanup receipt that blocks recursive artifact upload."""
    open_flags = os.O_WRONLY | os.O_CREAT | os.O_EXCL
    open_flags |= getattr(os, "O_NOFOLLOW", 0)
    open_flags |= getattr(os, "O_CLOEXEC", 0)
    marker_file_descriptor = None
    marker_name = None
    try:
        for _ in range(128):
            marker_name = (
                f"{ARTIFACT_INTEGRITY_MARKER_PREFIX}{secrets.token_hex(16)}.failure"
            )
            try:
                marker_file_descriptor = os.open(
                    marker_name,
                    open_flags,
                    0o600,
                    dir_fd=parent_file_descriptor,
                )
                break
            except FileExistsError:
                continue
        if marker_file_descriptor is None:
            raise RuntimeError("unable to allocate an artifact-integrity receipt")
        marker_status = os.fstat(marker_file_descriptor)
        if not stat.S_ISREG(marker_status.st_mode) or marker_status.st_nlink != 1:
            raise RuntimeError("artifact-integrity receipt is not a regular file")
        remaining = b"output log identity validation failed\n"
        while remaining:
            written = os.write(marker_file_descriptor, remaining)
            if written <= 0:
                raise OSError("artifact-integrity receipt write made no progress")
            remaining = remaining[written:]
        return marker_name
    finally:
        if marker_file_descriptor is not None:
            os.close(marker_file_descriptor)


def record_published_output_integrity_failure(parent_path):
    """Place a receipt in the exact real directory currently published for upload.

    The owned command session has already been cleaned before this runs, so no concurrent writer
    remains inside the supervisor's ownership boundary. A descendant that deliberately created a
    new POSIX session is outside that boundary and is not claimed safe.
    """
    parent_file_descriptor = None
    try:
        parent_file_descriptor = open_verified_directory(
            parent_path,
            create_missing=False,
        )
        marker_name = record_output_integrity_failure(parent_file_descriptor)
        validate_directory_path_identity(parent_path, parent_file_descriptor)
        return marker_name
    finally:
        if parent_file_descriptor is not None:
            os.close(parent_file_descriptor)


def remove_open_directory_contents(directory_file_descriptor):
    directory_flags = os.O_RDONLY
    directory_flags |= getattr(os, "O_DIRECTORY", 0)
    directory_flags |= getattr(os, "O_NOFOLLOW", 0)
    directory_flags |= getattr(os, "O_CLOEXEC", 0)
    with os.scandir(directory_file_descriptor) as entries:
        for entry in entries:
            entry_status = entry.stat(follow_symlinks=False)
            if stat.S_ISDIR(entry_status.st_mode):
                child_file_descriptor = os.open(
                    entry.name,
                    directory_flags,
                    dir_fd=directory_file_descriptor,
                )
                try:
                    opened_status = os.fstat(child_file_descriptor)
                    if (
                        not stat.S_ISDIR(opened_status.st_mode)
                        or opened_status.st_dev != entry_status.st_dev
                        or opened_status.st_ino != entry_status.st_ino
                    ):
                        raise RuntimeError(
                            f"result bundle directory identity changed: {entry.name}"
                        )
                    remove_open_directory_contents(child_file_descriptor)
                finally:
                    os.close(child_file_descriptor)
                os.rmdir(entry.name, dir_fd=directory_file_descriptor)
            else:
                os.unlink(entry.name, dir_fd=directory_file_descriptor)


def remove_result_bundle_securely(result_bundle):
    result_bundle = Path(result_bundle)
    parent_file_descriptor = None
    bundle_file_descriptor = None
    try:
        if not result_bundle.name.endswith(".xcresult"):
            raise RuntimeError("result bundle path must end in .xcresult")
        parent_file_descriptor = open_verified_directory(result_bundle.parent)
        try:
            bundle_status = os.stat(
                result_bundle.name,
                dir_fd=parent_file_descriptor,
                follow_symlinks=False,
            )
        except FileNotFoundError:
            return
        if not stat.S_ISDIR(bundle_status.st_mode):
            raise RuntimeError("existing result bundle is not a directory")
        directory_flags = os.O_RDONLY
        directory_flags |= getattr(os, "O_DIRECTORY", 0)
        directory_flags |= getattr(os, "O_NOFOLLOW", 0)
        directory_flags |= getattr(os, "O_CLOEXEC", 0)
        bundle_file_descriptor = os.open(
            result_bundle.name,
            directory_flags,
            dir_fd=parent_file_descriptor,
        )
        opened_status = os.fstat(bundle_file_descriptor)
        if (
            opened_status.st_dev != bundle_status.st_dev
            or opened_status.st_ino != bundle_status.st_ino
        ):
            raise RuntimeError("result bundle identity changed during validation")
        remove_open_directory_contents(bundle_file_descriptor)
        os.close(bundle_file_descriptor)
        bundle_file_descriptor = None
        os.rmdir(result_bundle.name, dir_fd=parent_file_descriptor)
    except (OSError, RuntimeError) as error:
        raise RuntimeError(
            f"Unable to remove result bundle: {result_bundle}: {error}"
        ) from error
    finally:
        if bundle_file_descriptor is not None:
            os.close(bundle_file_descriptor)
        if parent_file_descriptor is not None:
            os.close(parent_file_descriptor)


def validate_open_artifact_directory(directory_file_descriptor):
    """Validate one artifact tree without following entries outside its directory FDs."""
    directory_flags = os.O_RDONLY
    directory_flags |= getattr(os, "O_DIRECTORY", 0)
    directory_flags |= getattr(os, "O_NOFOLLOW", 0)
    directory_flags |= getattr(os, "O_CLOEXEC", 0)
    file_flags = os.O_RDONLY | getattr(os, "O_NONBLOCK", 0)
    file_flags |= getattr(os, "O_NOFOLLOW", 0)
    file_flags |= getattr(os, "O_CLOEXEC", 0)
    with os.scandir(directory_file_descriptor) as entries:
        for entry in entries:
            entry_status = entry.stat(follow_symlinks=False)
            if entry.name.startswith(ARTIFACT_INTEGRITY_MARKER_PREFIX):
                raise RuntimeError("artifact tree contains an integrity-failure receipt")
            if stat.S_ISDIR(entry_status.st_mode):
                entry_file_descriptor = os.open(
                    entry.name,
                    directory_flags,
                    dir_fd=directory_file_descriptor,
                )
                try:
                    opened_status = os.fstat(entry_file_descriptor)
                    if (
                        not stat.S_ISDIR(opened_status.st_mode)
                        or opened_status.st_dev != entry_status.st_dev
                        or opened_status.st_ino != entry_status.st_ino
                    ):
                        raise RuntimeError(
                            f"artifact directory identity changed: {entry.name}"
                        )
                    validate_open_artifact_directory(entry_file_descriptor)
                finally:
                    os.close(entry_file_descriptor)
            elif stat.S_ISREG(entry_status.st_mode) and entry_status.st_nlink == 1:
                entry_file_descriptor = os.open(
                    entry.name,
                    file_flags,
                    dir_fd=directory_file_descriptor,
                )
                try:
                    opened_status = os.fstat(entry_file_descriptor)
                    if (
                        not stat.S_ISREG(opened_status.st_mode)
                        or opened_status.st_nlink != 1
                        or opened_status.st_dev != entry_status.st_dev
                        or opened_status.st_ino != entry_status.st_ino
                    ):
                        raise RuntimeError(
                            f"artifact file identity changed: {entry.name}"
                        )
                finally:
                    os.close(entry_file_descriptor)
            else:
                raise RuntimeError(
                    f"artifact entry is not a single-link regular file or real directory: "
                    f"{entry.name}"
                )


def validate_result_bundle_securely(result_bundle):
    """Validate a final xcresult as one real directory without following symlinks."""
    result_bundle = Path(result_bundle)
    parent_file_descriptor = None
    bundle_file_descriptor = None
    try:
        if not result_bundle.name.endswith(".xcresult"):
            raise RuntimeError("result bundle path must end in .xcresult")
        parent_file_descriptor = open_verified_directory(
            result_bundle.parent,
            create_missing=False,
        )
        bundle_status = os.stat(
            result_bundle.name,
            dir_fd=parent_file_descriptor,
            follow_symlinks=False,
        )
        if not stat.S_ISDIR(bundle_status.st_mode):
            raise RuntimeError("final result bundle is not a directory")
        directory_flags = os.O_RDONLY
        directory_flags |= getattr(os, "O_DIRECTORY", 0)
        directory_flags |= getattr(os, "O_NOFOLLOW", 0)
        directory_flags |= getattr(os, "O_CLOEXEC", 0)
        bundle_file_descriptor = os.open(
            result_bundle.name,
            directory_flags,
            dir_fd=parent_file_descriptor,
        )
        opened_status = os.fstat(bundle_file_descriptor)
        if (
            not stat.S_ISDIR(opened_status.st_mode)
            or opened_status.st_dev != bundle_status.st_dev
            or opened_status.st_ino != bundle_status.st_ino
        ):
            raise RuntimeError("result bundle identity changed during validation")
        validate_open_artifact_directory(bundle_file_descriptor)
    except (OSError, RuntimeError) as error:
        raise RuntimeError(
            f"Unable to validate result bundle: {result_bundle}: {error}"
        ) from error
    finally:
        if bundle_file_descriptor is not None:
            os.close(bundle_file_descriptor)
        if parent_file_descriptor is not None:
            os.close(parent_file_descriptor)


def validate_log_artifacts_securely(log_directory):
    """Validate a log artifact tree before a recursive uploader may inspect it."""
    log_directory = Path(log_directory)
    directory_file_descriptor = None
    try:
        directory_file_descriptor = open_verified_directory(
            log_directory,
            create_missing=False,
        )
        validate_open_artifact_directory(directory_file_descriptor)
    except (OSError, RuntimeError) as error:
        raise RuntimeError(
            f"Unable to validate log artifacts: {log_directory}: {error}"
        ) from error
    finally:
        if directory_file_descriptor is not None:
            os.close(directory_file_descriptor)


def append_diagnostic(output_log_file_descriptor, message, use_stderr=False):
    stream = sys.stderr if use_stderr else sys.stdout
    console_succeeded = True
    try:
        print(message, file=stream, flush=True)
    except OSError:
        console_succeeded = False
    try:
        remaining = f"{message}\n".encode("utf-8")
        while remaining:
            written = os.write(output_log_file_descriptor, remaining)
            if written <= 0:
                raise OSError("output-log write made no progress")
            remaining = remaining[written:]
    except OSError:
        return False
    return console_succeeded


def open_command_gate(command_gate_write_fd):
    os.write(command_gate_write_fd, b"start\n")


def normalized_status(return_code):
    return 128 + abs(return_code) if return_code < 0 else return_code


def normalized_waitid_status(wait_result):
    if wait_result.si_code == os.CLD_EXITED:
        return wait_result.si_status
    if wait_result.si_code in {os.CLD_KILLED, os.CLD_DUMPED}:
        return 128 + wait_result.si_status
    raise SessionInspectionError(
        f"unexpected waitid status code {wait_result.si_code}"
    )


def observe_leader_outcome(
    process,
    timeout_seconds,
    wait_for_child=os.waitid,
    monotonic=time.monotonic,
    sleep=time.sleep,
):
    """Observe exit without reaping so the leader PID remains an identity anchor."""
    deadline = monotonic() + timeout_seconds
    wait_options = os.WEXITED | os.WNOHANG | os.WNOWAIT
    while True:
        wait_result = wait_for_child(os.P_PID, process.pid, wait_options)
        if wait_result is not None:
            return normalized_waitid_status(wait_result)
        remaining_seconds = deadline - monotonic()
        if remaining_seconds <= 0:
            return None
        sleep(min(INSPECTION_INTERVAL_SECONDS, remaining_seconds))


def supervise(
    argv,
    artifact_safety_state=None,
    inherited_unsafe_latch_file_descriptor=None,
):
    if len(argv) < 8:
        print(
            "Usage: session_supervisor.py <timeout> <term-grace> <kill-verification> "
            "<timeout-status> <output-log> <description> <command> [args...]",
            file=sys.stderr,
        )
        write_unsafe_latch_denial(inherited_unsafe_latch_file_descriptor)
        if inherited_unsafe_latch_file_descriptor is not None:
            os.close(inherited_unsafe_latch_file_descriptor)
        return 64
    try:
        timeout_seconds = parse_positive_number(argv[1], "Timeout", allow_fraction=True)
        termination_grace_seconds = parse_positive_number(
            argv[2], "Termination grace", allow_fraction=True
        )
        kill_verification_seconds = parse_positive_number(
            argv[3], "Kill verification", allow_fraction=True
        )
        timeout_status = int(argv[4])
        if timeout_status < 1 or timeout_status > 255:
            raise ValueError("Timeout status must be between 1 and 255")
    except ValueError as error:
        print(str(error), file=sys.stderr)
        write_unsafe_latch_denial(inherited_unsafe_latch_file_descriptor)
        if inherited_unsafe_latch_file_descriptor is not None:
            os.close(inherited_unsafe_latch_file_descriptor)
        return 64

    output_log = Path(argv[5])
    description = argv[6]
    command = argv[7:]
    artifact_safety_state_file_descriptor = None
    artifact_safety_state_parent_file_descriptor = None
    artifact_safety_state_name = None
    artifact_safety_state_parent_path = None
    if artifact_safety_state is not None:
        try:
            (
                artifact_safety_state_file_descriptor,
                artifact_safety_state_parent_file_descriptor,
                artifact_safety_state_name,
                artifact_safety_state_parent_path,
            ) = prepare_artifact_safety_state(artifact_safety_state)
        except RuntimeError as error:
            print(str(error), file=sys.stderr)
            write_unsafe_latch_denial(inherited_unsafe_latch_file_descriptor)
            if inherited_unsafe_latch_file_descriptor is not None:
                os.close(inherited_unsafe_latch_file_descriptor)
            return SETUP_ERROR_STATUS
    unsafe_latch_read_file_descriptor = None
    unsafe_latch_write_file_descriptor = None
    if artifact_safety_state is not None:
        try:
            (
                unsafe_latch_read_file_descriptor,
                unsafe_latch_write_file_descriptor,
            ) = os.pipe()
            configure_unsafe_latch_writer(unsafe_latch_write_file_descriptor)
        except (OSError, RuntimeError) as error:
            print(f"Unable to create artifact unsafe latch: {error}", file=sys.stderr)
            write_unsafe_latch_denial(inherited_unsafe_latch_file_descriptor)
            if unsafe_latch_read_file_descriptor is not None:
                os.close(unsafe_latch_read_file_descriptor)
            if unsafe_latch_write_file_descriptor is not None:
                os.close(unsafe_latch_write_file_descriptor)
            finalize_artifact_safety_state(
                artifact_safety_state,
                artifact_safety_state_file_descriptor,
                artifact_safety_state_parent_file_descriptor,
                artifact_safety_state_name,
                artifact_safety_state_parent_path,
                False,
            )
            os.close(artifact_safety_state_file_descriptor)
            os.close(artifact_safety_state_parent_file_descriptor)
            if inherited_unsafe_latch_file_descriptor is not None:
                os.close(inherited_unsafe_latch_file_descriptor)
            return SETUP_ERROR_STATUS
    propagated_unsafe_latch_file_descriptor = (
        unsafe_latch_write_file_descriptor
        if unsafe_latch_write_file_descriptor is not None
        else inherited_unsafe_latch_file_descriptor
    )
    output_log_parent_file_descriptor = None
    try:
        (
            output_log_file_descriptor,
            output_log_parent_file_descriptor,
            output_log_name,
            output_log_parent_path,
        ) = prepare_output_log(output_log)
    except RuntimeError as error:
        print(str(error), file=sys.stderr)
        write_unsafe_latch_denial(inherited_unsafe_latch_file_descriptor)
        if unsafe_latch_write_file_descriptor is not None:
            os.close(unsafe_latch_write_file_descriptor)
        if unsafe_latch_read_file_descriptor is not None:
            os.close(unsafe_latch_read_file_descriptor)
        if artifact_safety_state_file_descriptor is not None:
            finalize_artifact_safety_state(
                artifact_safety_state,
                artifact_safety_state_file_descriptor,
                artifact_safety_state_parent_file_descriptor,
                artifact_safety_state_name,
                artifact_safety_state_parent_path,
                False,
            )
            os.close(artifact_safety_state_file_descriptor)
            os.close(artifact_safety_state_parent_file_descriptor)
        if inherited_unsafe_latch_file_descriptor is not None:
            os.close(inherited_unsafe_latch_file_descriptor)
        return SETUP_ERROR_STATUS

    caller_process_group_id = os.getpgrp()
    caller_session_id = os.getsid(0)
    cancellation_signal_latch = CancellationSignalLatch()
    blocked_signals = cancellation_signal_latch.blocked_signals

    def handle_signal(signal_number, _frame):
        raise SupervisorSignal(cancellation_signal_latch.latch(signal_number))

    cleanup_signal_received = False

    def record_cleanup_signal(signal_number, _frame):
        nonlocal cleanup_signal_received
        cancellation_signal_latch.latch(signal_number)
        cleanup_signal_received = True

    previous_signal_mask = signal.pthread_sigmask(signal.SIG_BLOCK, blocked_signals)
    for signal_number in CANCELLATION_SIGNAL_STATUS:
        signal.signal(signal_number, handle_signal)
    pipeline_script = (
        'command_gate_fd="$0"\n'
        'output_log_fd="$1"\n'
        'unsafe_latch_fd="$2"\n'
        'shift 2\n'
        '[[ "$command_gate_fd" =~ ^[0-9]+$ && "$output_log_fd" =~ ^[0-9]+$ ]] || exit 70\n'
        '[[ -z "$unsafe_latch_fd" || "$unsafe_latch_fd" =~ ^[0-9]+$ ]] || exit 70\n'
        'IFS= read -r -u "$command_gate_fd" command_gate || exit 70\n'
        '[[ "$command_gate" == "start" ]] || exit 70\n'
        'eval "exec ${command_gate_fd}<&-"\n'
        'set -o pipefail\n'
        '(eval "exec ${output_log_fd}>&-"; exec "$@") 2>&1 '
        '| ([[ -z "$unsafe_latch_fd" ]] || eval "exec ${unsafe_latch_fd}>&-"; '
        'trap "" TERM; exec tee -a "/dev/fd/${output_log_fd}")\n'
        'pipeline_status=("${PIPESTATUS[@]}")\n'
        'command_status="${pipeline_status[0]}"\n'
        'logger_status="${pipeline_status[1]}"\n'
        'if (( logger_status != 0 )); then\n'
        '  logger_message="Output logger failed with status ${logger_status}."\n'
        '  printf "%s\\n" "$logger_message" >&2\n'
        '  printf "%s\\n" "$logger_message" >&"$output_log_fd" || true\n'
        'fi\n'
        'if (( command_status != 0 )); then exit "$command_status"; fi\n'
        'exit "$logger_status"'
    )
    process = None
    owned_session_id = None
    command_gate_read_fd = None
    command_gate_write_fd = None
    outcome_status = 0
    logging_succeeded = True
    leader_exit_observed = False
    startup_error = None
    try:
        try:
            command_gate_read_fd, command_gate_write_fd = os.pipe()
            child_environment = os.environ.copy()
            inherited_file_descriptors = [
                command_gate_read_fd,
                output_log_file_descriptor,
            ]
            if propagated_unsafe_latch_file_descriptor is not None:
                child_environment[ARTIFACT_UNSAFE_LATCH_ENVIRONMENT_VARIABLE] = str(
                    propagated_unsafe_latch_file_descriptor
                )
                inherited_file_descriptors.append(
                    propagated_unsafe_latch_file_descriptor
                )
            else:
                child_environment.pop(
                    ARTIFACT_UNSAFE_LATCH_ENVIRONMENT_VARIABLE,
                    None,
                )
            process = subprocess.Popen(
                [
                    "/bin/bash",
                    "-c",
                    pipeline_script,
                    str(command_gate_read_fd),
                    str(output_log_file_descriptor),
                    (
                        str(propagated_unsafe_latch_file_descriptor)
                        if propagated_unsafe_latch_file_descriptor is not None
                        else ""
                    ),
                    *command,
                ],
                start_new_session=True,
                pass_fds=tuple(inherited_file_descriptors),
                preexec_fn=lambda: prepare_child_process(previous_signal_mask),
                env=child_environment,
            )
            os.close(command_gate_read_fd)
            command_gate_read_fd = None
            owned_session_id = process.pid
            if owned_session_id <= 1 or owned_session_id in {
                caller_process_group_id,
                caller_session_id,
            }:
                raise SessionInspectionError("unsafe process-session identity")
            if not validate_session_leader(process, owned_session_id):
                raise SessionInspectionError(
                    "session leader exited before ownership validation"
                )
        except (OSError, SessionInspectionError) as error:
            startup_error = str(error)
            outcome_status = CLEANUP_ERROR_STATUS
        if unsafe_latch_write_file_descriptor is not None:
            os.close(unsafe_latch_write_file_descriptor)
            unsafe_latch_write_file_descriptor = None

        # Keep the command gate closed while unblocking. A pending cancellation is therefore
        # handled before any user command can start inside the newly validated session.
        signal.pthread_sigmask(signal.SIG_SETMASK, previous_signal_mask)

        if startup_error is None:
            try:
                open_command_gate(command_gate_write_fd)
            except OSError as error:
                startup_error = f"unable to open command gate: {error}"
                outcome_status = CLEANUP_ERROR_STATUS
            else:
                os.close(command_gate_write_fd)
                command_gate_write_fd = None

        if startup_error is None:
            observed_status = observe_leader_outcome(process, timeout_seconds)
            if observed_status is None:
                outcome_status = timeout_status
                logging_succeeded = append_diagnostic(
                    output_log_file_descriptor,
                    f"Timed out after {timeout_seconds:g}s. Stopping {description}...",
                )
            else:
                outcome_status = observed_status
                leader_exit_observed = True
    except SupervisorSignal as interrupted:
        outcome_status = interrupted.status
        logging_succeeded = append_diagnostic(
            output_log_file_descriptor,
            f"Received signal; stopping {description}...",
            True,
        )
    except Exception as error:
        outcome_status = CLEANUP_ERROR_STATUS
        startup_error = f"supervisor runtime failure: {error}"
    finally:
        signal.pthread_sigmask(signal.SIG_BLOCK, blocked_signals)
        for signal_number in CANCELLATION_SIGNAL_STATUS:
            signal.signal(signal_number, record_cleanup_signal)
        for gate_file_descriptor in (
            command_gate_read_fd,
            command_gate_write_fd,
        ):
            if gate_file_descriptor is not None:
                try:
                    os.close(gate_file_descriptor)
                except OSError:
                    pass
        signal.pthread_sigmask(signal.SIG_SETMASK, previous_signal_mask)

    cleanup_error = None

    def cleanup_diagnostic(message):
        nonlocal logging_succeeded
        logging_succeeded = append_diagnostic(
            output_log_file_descriptor,
            message,
        ) and logging_succeeded

    if startup_error is not None:
        logging_succeeded = append_diagnostic(
            output_log_file_descriptor,
            f"Unable to start {description} safely: {startup_error}",
            True,
        ) and logging_succeeded

    if process is not None:
        try:
            cleanup_succeeded = clean_owned_session(
                process,
                owned_session_id,
                {caller_process_group_id, caller_session_id},
                termination_grace_seconds,
                kill_verification_seconds,
                cleanup_diagnostic,
                leader_exit_observed=leader_exit_observed,
            )
            if not cleanup_succeeded:
                cleanup_error = "owned process session still had live members after SIGKILL"
        except Exception as error:
            cleanup_error = f"owned-session cleanup failed: {error}"

    if cleanup_error is not None and process is not None:
        try:
            terminate_validated_leader(process, owned_session_id)
        except Exception as error:
            cleanup_error = f"{cleanup_error}; leader fallback failed: {error}"
        logging_succeeded = append_diagnostic(
            output_log_file_descriptor,
            f"Cleanup of owned process session {owned_session_id} could not be verified: "
            f"{cleanup_error}",
            True,
        ) and logging_succeeded
    if process is not None:
        try:
            process.wait(timeout=1)
        except subprocess.TimeoutExpired:
            reap_error = "session leader could not be reaped within 1s after cleanup"
            cleanup_error = (
                f"{cleanup_error}; {reap_error}"
                if cleanup_error is not None
                else reap_error
            )
            logging_succeeded = append_diagnostic(
                output_log_file_descriptor,
                f"Cleanup of owned process session {owned_session_id} failed: {reap_error}.",
                True,
            ) and logging_succeeded
        except Exception as error:
            reap_error = f"session leader reap failed: {error}"
            cleanup_error = (
                f"{cleanup_error}; {reap_error}"
                if cleanup_error is not None
                else reap_error
            )
            logging_succeeded = append_diagnostic(
                output_log_file_descriptor,
                f"Cleanup of owned process session {owned_session_id} failed: {reap_error}.",
                True,
            ) and logging_succeeded

    signal.pthread_sigmask(signal.SIG_BLOCK, blocked_signals)
    pending_cleanup_signals = signal.sigpending().intersection(blocked_signals)
    for signal_number in pending_cleanup_signals:
        signal.sigwait({signal_number})
        record_cleanup_signal(signal_number, None)
    if cleanup_signal_received:
        outcome_status = cancellation_signal_latch.status
        logging_succeeded = append_diagnostic(
            output_log_file_descriptor,
            f"Received signal during cleanup; stopping {description}...",
            True,
        ) and logging_succeeded

    if (cleanup_error is not None or not logging_succeeded) and outcome_status == 0:
        outcome_status = CLEANUP_ERROR_STATUS
    if cleanup_error is not None and outcome_status != 0:
        append_diagnostic(
            output_log_file_descriptor,
            f"Retaining prior status {outcome_status} despite cleanup failure.",
            True,
        )
    output_identity_succeeded = False
    try:
        validate_directory_path_identity(
            output_log_parent_path,
            output_log_parent_file_descriptor,
        )
        validate_output_log_identity(
            output_log_file_descriptor,
            output_log_parent_file_descriptor,
            output_log_name,
        )
        output_identity_succeeded = True
    except (OSError, RuntimeError) as error:
        append_diagnostic(
            output_log_file_descriptor,
            f"Output log identity validation failed: {error}.",
            True,
        )
        retained_receipt_created = False
        try:
            record_output_integrity_failure(output_log_parent_file_descriptor)
            retained_receipt_created = True
        except (OSError, RuntimeError) as receipt_error:
            append_diagnostic(
                output_log_file_descriptor,
                f"Unable to record output-log integrity failure: {receipt_error}.",
                True,
            )
        upload_visible_receipt = False
        if retained_receipt_created:
            try:
                validate_directory_path_identity(
                    output_log_parent_path,
                    output_log_parent_file_descriptor,
                )
                upload_visible_receipt = True
            except (OSError, RuntimeError):
                pass
        if not upload_visible_receipt:
            try:
                record_published_output_integrity_failure(output_log_parent_path)
                upload_visible_receipt = True
            except (OSError, RuntimeError) as receipt_error:
                append_diagnostic(
                    output_log_file_descriptor,
                    f"Unable to block published log artifacts: {receipt_error}.",
                    True,
                )
        if outcome_status == 0:
            outcome_status = CLEANUP_ERROR_STATUS
        elif upload_visible_receipt:
            append_diagnostic(
                output_log_file_descriptor,
                f"Retaining prior status {outcome_status}; published artifacts are blocked by "
                "an integrity receipt.",
                True,
            )
        else:
            outcome_status = CLEANUP_ERROR_STATUS
    finally:
        local_artifacts_are_safe = (
            startup_error is None
            and process is not None
            and cleanup_error is None
            and logging_succeeded
            and output_identity_succeeded
        )
        descendant_latch_is_clean = (
            unsafe_latch_read_file_descriptor is None
            or unsafe_latch_reached_clean_eof(
                unsafe_latch_read_file_descriptor
            )
        )
        artifact_is_safe = local_artifacts_are_safe and descendant_latch_is_clean
        if not artifact_is_safe:
            write_unsafe_latch_denial(inherited_unsafe_latch_file_descriptor)
            if outcome_status == 0:
                outcome_status = CLEANUP_ERROR_STATUS
        if artifact_safety_state_file_descriptor is not None:
            safety_state_finalized = finalize_artifact_safety_state(
                artifact_safety_state,
                artifact_safety_state_file_descriptor,
                artifact_safety_state_parent_file_descriptor,
                artifact_safety_state_name,
                artifact_safety_state_parent_path,
                artifact_is_safe,
            )
            if artifact_is_safe and not safety_state_finalized:
                append_diagnostic(
                    output_log_file_descriptor,
                    "Unable to publish a trustworthy safe artifact state.",
                    True,
                )
                if outcome_status == 0:
                    outcome_status = CLEANUP_ERROR_STATUS
            os.close(artifact_safety_state_file_descriptor)
            os.close(artifact_safety_state_parent_file_descriptor)
        if unsafe_latch_read_file_descriptor is not None:
            os.close(unsafe_latch_read_file_descriptor)
        if unsafe_latch_write_file_descriptor is not None:
            os.close(unsafe_latch_write_file_descriptor)
        if inherited_unsafe_latch_file_descriptor is not None:
            os.close(inherited_unsafe_latch_file_descriptor)
        os.close(output_log_file_descriptor)
        os.close(output_log_parent_file_descriptor)
    # This executable is a one-shot supervisor. Keep cancellation blocked through process exit
    # instead of handing a late pending signal to an inherited default/ignored disposition after
    # the final pending-signal snapshot and before the explicit status can be returned.
    return outcome_status


def main(argv):
    try:
        inherited_latch_file_descriptor = inherited_unsafe_latch_writer()
    except RuntimeError as error:
        print(f"Unable to validate inherited unsafe latch: {error}", file=sys.stderr)
        return CLEANUP_ERROR_STATUS

    def finish_standalone_operation(status):
        if status != 0:
            write_unsafe_latch_denial(inherited_latch_file_descriptor)
        if inherited_latch_file_descriptor is not None:
            os.close(inherited_latch_file_descriptor)
        return status

    if len(argv) == 3 and argv[1] == "--remove-result-bundle":
        try:
            remove_result_bundle_securely(Path(argv[2]))
        except RuntimeError as error:
            print(str(error), file=sys.stderr)
            return finish_standalone_operation(SETUP_ERROR_STATUS)
        return finish_standalone_operation(0)
    if len(argv) == 3 and argv[1] == "--validate-result-bundle":
        try:
            validate_result_bundle_securely(Path(argv[2]))
        except RuntimeError as error:
            print(str(error), file=sys.stderr)
            return finish_standalone_operation(SETUP_ERROR_STATUS)
        return finish_standalone_operation(0)
    if len(argv) == 3 and argv[1] == "--validate-log-artifacts":
        try:
            validate_log_artifacts_securely(Path(argv[2]))
        except RuntimeError as error:
            print(str(error), file=sys.stderr)
            return finish_standalone_operation(SETUP_ERROR_STATUS)
        return finish_standalone_operation(0)
    if len(argv) == 3 and argv[1] == "--validate-artifact-safety-state":
        try:
            validate_artifact_safety_state_securely(Path(argv[2]))
        except RuntimeError as error:
            print(str(error), file=sys.stderr)
            return finish_standalone_operation(SETUP_ERROR_STATUS)
        return finish_standalone_operation(0)
    if len(argv) >= 10 and argv[1] == "--artifact-safety-state":
        return supervise(
            argv[:1] + argv[3:],
            artifact_safety_state=Path(argv[2]),
            inherited_unsafe_latch_file_descriptor=inherited_latch_file_descriptor,
        )
    return supervise(
        argv,
        inherited_unsafe_latch_file_descriptor=inherited_latch_file_descriptor,
    )


if __name__ == "__main__":
    raise SystemExit(main(sys.argv))
