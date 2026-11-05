#!/usr/bin/env python3
"""Exercise the real appearance wrapper with disposable commands, never Xcode or Simulator."""

import json
import os
from pathlib import Path
import shutil
import signal
import subprocess
import sys
import tempfile
import time
import unittest


WRAPPER = Path(__file__).resolve().parents[1] / "test-appearance.sh"
MOCK = r'''
import json, os, pathlib, signal, sys, time
events = pathlib.Path(os.environ["EVENTS"])
phase = "test" if pathlib.Path(sys.argv[0]).name == "test.sh" else pathlib.Path(sys.argv[0]).name
def record(event):
    with events.open("a") as stream:
        stream.write(json.dumps({"event": event, "pid": os.getpid()}) + "\n")
if phase == "make":
    record("restore")
    sys.exit(int(os.environ.get("RESTORE_STATUS", "0")))
if phase == os.environ.get("HOLD_PHASE"):
    def stop(number, frame):
        record(phase + "-signal")
        time.sleep(0.15)
        record(phase + "-stopped")
        sys.exit(128 + number)
    signal.signal(signal.SIGTERM, stop)
    record(phase + "-started")
    time.sleep(10)
    record(phase + "-expired")
else:
    record(phase + "-finished")
sys.exit(int(os.environ.get(phase.upper() + "_STATUS", "0")))
'''


class AppearanceWrapperCancellationTests(unittest.TestCase):
    def run_wrapper(self, phase=None, cancellation=None, repeated=False, **settings):
        with tempfile.TemporaryDirectory(prefix="appearance-cancellation-") as directory:
            root = Path(directory)
            scripts = root / "Scripts"
            scripts.mkdir()
            binary = root / "bin"
            binary.mkdir()
            temporary = root / "tmp"
            temporary.mkdir()
            shutil.copy2(WRAPPER, scripts / "test-appearance.sh")
            (root / "project.yml").write_text("targets:\n  WaniKaniTests:\n    sources: [WaniKaniTests]\n")
            for command in [binary / "xcodegen", binary / "make", scripts / "test.sh"]:
                command.write_text(f"#!{sys.executable}\n" + MOCK)
                command.chmod(0o755)
            events_path = root / "events.jsonl"
            environment = dict(os.environ, EVENTS=str(events_path), TMPDIR=str(temporary))
            environment["PATH"] = str(binary) + os.pathsep + environment["PATH"]
            environment.update({key: str(value) for key, value in settings.items()})
            if phase:
                environment["HOLD_PHASE"] = phase

            def events():
                if not events_path.exists():
                    return []
                return [json.loads(line)["event"] for line in events_path.read_text().splitlines()]

            def await_event(event):
                deadline = time.monotonic() + 4
                while time.monotonic() < deadline:
                    if event in events():
                        return
                    if process.poll() is not None:
                        self.fail(f"Wrapper exited {process.returncode} before {event}: {events()}")
                    time.sleep(0.01)
                self.fail(f"Timed out waiting for {event}: {events()}")

            with (root / "output.log").open("w") as output:
                process = subprocess.Popen(
                    ["/bin/bash", str(scripts / "test-appearance.sh")],
                    env=environment, stdout=output, stderr=subprocess.STDOUT, start_new_session=True,
                )
                try:
                    if cancellation is not None:
                        await_event(phase + "-started")
                        os.kill(process.pid, cancellation)
                        if repeated:
                            await_event(phase + "-signal")
                            os.kill(process.pid, signal.SIGHUP)
                            os.kill(process.pid, signal.SIGINT)
                            os.kill(process.pid, signal.SIGTERM)
                    status = process.wait(timeout=5)
                    observed = events()
                    self.assertEqual(observed.count("restore"), 1, observed)
                    if cancellation is not None:
                        self.assertIn(phase + "-stopped", observed, observed)
                        self.assertLess(observed.index(phase + "-stopped"), observed.index("restore"), observed)
                        self.assertEqual(status, 128 + cancellation, observed)
                        if phase == "xcodegen":
                            self.assertFalse(any(event.startswith("test-") for event in observed), observed)
                    self.assertFalse(list(temporary.iterdir()), "Owned temporary manifest was not removed")
                    return status, observed
                finally:
                    # Only the disposable process session created above belongs to this test.
                    try:
                        os.killpg(process.pid, signal.SIGKILL)
                    except ProcessLookupError:
                        pass
                    process.wait(timeout=5)

    def test_cancellation_drains_owned_child_before_restoring(self):
        for phase in ["xcodegen", "test"]:
            for cancellation in [signal.SIGTERM, signal.SIGINT, signal.SIGHUP]:
                with self.subTest(phase=phase, signal=cancellation):
                    self.run_wrapper(phase, cancellation)

    def test_repeated_signals_preserve_first_status_and_drain(self):
        for phase in ["xcodegen", "test"]:
            with self.subTest(phase=phase):
                self.run_wrapper(phase, signal.SIGINT, repeated=True)

    def test_restore_failure_does_not_replace_cancellation_status(self):
        self.run_wrapper("test", signal.SIGHUP, RESTORE_STATUS=1)

    def test_success_and_command_failures_restore_and_keep_status(self):
        self.assertEqual(self.run_wrapper()[0], 0)
        status, observed = self.run_wrapper(XCODEGEN_STATUS=37)
        self.assertEqual(status, 37)
        self.assertNotIn("test-finished", observed)
        self.assertEqual(self.run_wrapper(TEST_STATUS=73)[0], 73)
        self.assertEqual(self.run_wrapper(RESTORE_STATUS=1)[0], 1)


if __name__ == "__main__":
    unittest.main()
