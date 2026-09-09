#!/usr/bin/env python3
"""Require OS-level network permission denial before executing synthetic tests."""
import errno
import os
import socket
import sys

if any(key in os.environ for key in (
    "WANIKANI_NETWORK_DENY_ALL", "WANIKANI_UI_TESTING", "WANIKANI_UI_TEST_RUN_ID"
)):
    raise SystemExit("Synthetic-suite process must have no application fixture selectors or marker ID.")

try:
    with socket.socket(socket.AF_INET, socket.SOCK_STREAM) as probe:
        probe.settimeout(1)
        probe.connect(("127.0.0.1", 9))
except OSError as error:
    if error.errno not in (errno.EPERM, errno.EACCES):
        raise SystemExit(f"Sandbox probe did not establish permission denial: errno={error.errno}")
    print(f"OS sandbox probe confirmed network permission denial: errno={error.errno}", flush=True)
else:
    raise SystemExit("Sandbox probe unexpectedly connected; refusing to run tests.")

if len(sys.argv) < 2:
    raise SystemExit("Missing sandboxed test command.")
os.execvp(sys.argv[1], sys.argv[1:])
