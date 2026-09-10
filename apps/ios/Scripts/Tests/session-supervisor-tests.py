#!/usr/bin/env python3

import importlib.util
import inspect
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest import mock


SUPERVISOR_PATH = Path(__file__).resolve().parents[1] / "session_supervisor.py"


def load_supervisor_module():
    specification = importlib.util.spec_from_file_location(
        "wanikani_session_supervisor",
        SUPERVISOR_PATH,
    )
    if specification is None or specification.loader is None:
        raise RuntimeError("unable to load session supervisor")
    module = importlib.util.module_from_spec(specification)
    specification.loader.exec_module(module)
    return module


class SessionSupervisorTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.supervisor = load_supervisor_module()

    def test_prepare_output_log_refuses_final_component_symlink(self):
        with tempfile.TemporaryDirectory() as temporary_directory:
            directory = Path(temporary_directory).resolve()
            target = directory / "target.log"
            target.write_text("preserve-me\n", encoding="utf-8")
            output_link = directory / "output.log"
            output_link.symlink_to(target)

            with self.assertRaisesRegex(RuntimeError, "Unable to create output log"):
                self.supervisor.prepare_output_log(output_link)

            self.assertEqual(target.read_text(encoding="utf-8"), "preserve-me\n")

    def test_prepare_output_log_refuses_symlinked_parent_directory(self):
        with tempfile.TemporaryDirectory() as temporary_directory:
            directory = Path(temporary_directory).resolve()
            real_parent = directory / "real-parent"
            real_parent.mkdir()
            linked_parent = directory / "linked-parent"
            linked_parent.symlink_to(real_parent, target_is_directory=True)
            victim = real_parent / "output.log"
            victim.write_text("preserve-me\n", encoding="utf-8")

            with self.assertRaisesRegex(RuntimeError, "Unable to create output log"):
                self.supervisor.prepare_output_log(linked_parent / "output.log")

            self.assertEqual(victim.read_text(encoding="utf-8"), "preserve-me\n")

    def test_prepare_output_log_refuses_existing_hard_link(self):
        with tempfile.TemporaryDirectory() as temporary_directory:
            directory = Path(temporary_directory).resolve()
            target = directory / "target.log"
            target.write_text("preserve-me\n", encoding="utf-8")
            output_link = directory / "output.log"
            os.link(target, output_link)

            with self.assertRaisesRegex(RuntimeError, "Unable to create output log"):
                self.supervisor.prepare_output_log(output_link)

            self.assertEqual(target.read_text(encoding="utf-8"), "preserve-me\n")

    def test_prepare_output_log_refuses_special_file(self):
        with self.assertRaisesRegex(RuntimeError, "Unable to create output log"):
            self.supervisor.prepare_output_log(Path("/dev/null"))

    def test_validate_directory_path_identity_accepts_retained_directory(self):
        with tempfile.TemporaryDirectory() as temporary_directory:
            directory = Path(temporary_directory).resolve() / "logs"
            directory.mkdir()
            directory_file_descriptor = os.open(directory, os.O_RDONLY)
            try:
                self.supervisor.validate_directory_path_identity(
                    directory,
                    directory_file_descriptor,
                )
            finally:
                os.close(directory_file_descriptor)

    def test_validate_directory_path_identity_refuses_replaced_directory(self):
        with tempfile.TemporaryDirectory() as temporary_directory:
            root = Path(temporary_directory).resolve()
            directory = root / "logs"
            directory.mkdir()
            directory_file_descriptor = os.open(directory, os.O_RDONLY)
            original_directory = root / "logs.original"
            directory.rename(original_directory)
            directory.mkdir()
            try:
                with self.assertRaisesRegex(
                    RuntimeError,
                    "published output parent identity changed",
                ):
                    self.supervisor.validate_directory_path_identity(
                        directory,
                        directory_file_descriptor,
                    )
            finally:
                os.close(directory_file_descriptor)

    def test_validate_directory_path_identity_refuses_symlink_replacement(self):
        with tempfile.TemporaryDirectory() as temporary_directory:
            root = Path(temporary_directory).resolve()
            directory = root / "logs"
            directory.mkdir()
            directory_file_descriptor = os.open(directory, os.O_RDONLY)
            original_directory = root / "logs.original"
            directory.rename(original_directory)
            directory.symlink_to(original_directory, target_is_directory=True)
            try:
                with self.assertRaisesRegex(
                    RuntimeError,
                    "published output parent path no longer resolves safely",
                ):
                    self.supervisor.validate_directory_path_identity(
                        directory,
                        directory_file_descriptor,
                    )
            finally:
                os.close(directory_file_descriptor)

    def test_validate_directory_path_identity_reports_resolution_error(self):
        with tempfile.TemporaryDirectory() as temporary_directory:
            directory = Path(temporary_directory).resolve() / "logs"
            directory.mkdir()
            directory_file_descriptor = os.open(directory, os.O_RDONLY)
            try:
                with (
                    mock.patch.object(
                        self.supervisor,
                        "open_verified_directory",
                        side_effect=OSError("injected parent-path race"),
                    ),
                    self.assertRaisesRegex(
                        RuntimeError,
                        "published output parent path no longer resolves safely",
                    ),
                ):
                    self.supervisor.validate_directory_path_identity(
                        directory,
                        directory_file_descriptor,
                    )
            finally:
                os.close(directory_file_descriptor)

    def test_validate_result_bundle_accepts_real_directory(self):
        with tempfile.TemporaryDirectory() as temporary_directory:
            result_bundle = Path(temporary_directory).resolve() / "results.xcresult"
            result_bundle.mkdir()

            result = subprocess.run(
                [
                    sys.executable,
                    str(SUPERVISOR_PATH),
                    "--validate-result-bundle",
                    str(result_bundle),
                ],
                capture_output=True,
                text=True,
                check=False,
            )

            self.assertEqual(result.returncode, 0)

    def test_validate_result_bundle_refuses_final_symlink(self):
        with tempfile.TemporaryDirectory() as temporary_directory:
            directory = Path(temporary_directory).resolve()
            replacement_bundle = directory / "replacement.xcresult"
            replacement_bundle.mkdir()
            result_link = directory / "results.xcresult"
            result_link.symlink_to(replacement_bundle, target_is_directory=True)

            result = subprocess.run(
                [
                    sys.executable,
                    str(SUPERVISOR_PATH),
                    "--validate-result-bundle",
                    str(result_link),
                ],
                capture_output=True,
                text=True,
                check=False,
            )

            self.assertEqual(result.returncode, self.supervisor.SETUP_ERROR_STATUS)
            self.assertIn("Unable to validate result bundle", result.stderr)

    def test_validate_result_bundle_refuses_regular_file(self):
        with tempfile.TemporaryDirectory() as temporary_directory:
            result_bundle = Path(temporary_directory).resolve() / "results.xcresult"
            result_bundle.write_text("not a bundle\n", encoding="utf-8")

            result = subprocess.run(
                [
                    sys.executable,
                    str(SUPERVISOR_PATH),
                    "--validate-result-bundle",
                    str(result_bundle),
                ],
                capture_output=True,
                text=True,
                check=False,
            )

            self.assertEqual(result.returncode, self.supervisor.SETUP_ERROR_STATUS)
            self.assertIn("Unable to validate result bundle", result.stderr)

    def test_validate_result_bundle_does_not_create_missing_parent(self):
        with tempfile.TemporaryDirectory() as temporary_directory:
            directory = Path(temporary_directory).resolve()
            missing_parent = directory / "missing" / "nested"
            result_bundle = missing_parent / "results.xcresult"

            result = subprocess.run(
                [
                    sys.executable,
                    str(SUPERVISOR_PATH),
                    "--validate-result-bundle",
                    str(result_bundle),
                ],
                capture_output=True,
                text=True,
                check=False,
            )

            self.assertEqual(result.returncode, self.supervisor.SETUP_ERROR_STATUS)
            self.assertFalse(missing_parent.exists())

    def test_validate_result_bundle_refuses_opened_directory_identity_change(self):
        with tempfile.TemporaryDirectory() as temporary_directory:
            directory = Path(temporary_directory).resolve()
            result_bundle = directory / "results.xcresult"
            result_bundle.mkdir()
            replacement_bundle = directory / "replacement.xcresult"
            replacement_bundle.mkdir()
            parent_file_descriptor = os.open(directory, os.O_RDONLY)
            original_open = os.open

            def open_replacement(_path, flags, **_kwargs):
                return original_open(replacement_bundle, flags)

            with (
                mock.patch.object(
                    self.supervisor,
                    "open_verified_directory",
                    return_value=parent_file_descriptor,
                ),
                mock.patch.object(
                    self.supervisor.os,
                    "open",
                    side_effect=open_replacement,
                ),
                self.assertRaisesRegex(
                    RuntimeError,
                    "result bundle identity changed during validation",
                ),
            ):
                self.supervisor.validate_result_bundle_securely(result_bundle)

    def test_validate_result_bundle_refuses_internal_symlink(self):
        with tempfile.TemporaryDirectory() as temporary_directory:
            directory = Path(temporary_directory).resolve()
            result_bundle = directory / "results.xcresult"
            result_bundle.mkdir()
            victim = directory / "preserve.txt"
            victim.write_text("preserve-me\n", encoding="utf-8")
            (result_bundle / "escaped-link").symlink_to(victim)

            result = subprocess.run(
                [
                    sys.executable,
                    str(SUPERVISOR_PATH),
                    "--validate-result-bundle",
                    str(result_bundle),
                ],
                capture_output=True,
                text=True,
                check=False,
            )

            self.assertEqual(result.returncode, self.supervisor.SETUP_ERROR_STATUS)
            self.assertIn("Unable to validate result bundle", result.stderr)
            self.assertEqual(victim.read_text(encoding="utf-8"), "preserve-me\n")

    def test_validate_log_artifacts_accepts_nested_regular_files(self):
        with tempfile.TemporaryDirectory() as temporary_directory:
            log_directory = Path(temporary_directory).resolve() / "logs"
            nested_directory = log_directory / "nested"
            nested_directory.mkdir(parents=True)
            (nested_directory / "test.log").write_text("diagnostic\n", encoding="utf-8")

            self.supervisor.validate_log_artifacts_securely(log_directory)

    def test_validate_log_artifacts_refuses_internal_symlink(self):
        with tempfile.TemporaryDirectory() as temporary_directory:
            directory = Path(temporary_directory).resolve()
            log_directory = directory / "logs"
            log_directory.mkdir()
            victim = directory / "preserve.txt"
            victim.write_text("preserve-me\n", encoding="utf-8")
            (log_directory / "escaped-link").symlink_to(victim)

            with self.assertRaisesRegex(RuntimeError, "Unable to validate log artifacts"):
                self.supervisor.validate_log_artifacts_securely(log_directory)

            self.assertEqual(victim.read_text(encoding="utf-8"), "preserve-me\n")

    def test_validate_log_artifacts_refuses_fifo_and_hard_link(self):
        with tempfile.TemporaryDirectory() as temporary_directory:
            directory = Path(temporary_directory).resolve()
            for invalid_kind in ("fifo", "hard-link"):
                with self.subTest(invalid_kind=invalid_kind):
                    log_directory = directory / invalid_kind
                    log_directory.mkdir()
                    invalid_entry = log_directory / "invalid.log"
                    if invalid_kind == "fifo":
                        os.mkfifo(invalid_entry)
                    else:
                        target = directory / "target.log"
                        target.touch(exist_ok=True)
                        os.link(target, invalid_entry)

                    with self.assertRaisesRegex(
                        RuntimeError,
                        "Unable to validate log artifacts",
                    ):
                        self.supervisor.validate_log_artifacts_securely(log_directory)

    def test_validate_log_artifacts_does_not_create_missing_directory(self):
        with tempfile.TemporaryDirectory() as temporary_directory:
            missing_directory = (
                Path(temporary_directory).resolve() / "missing" / "nested" / "logs"
            )

            with self.assertRaisesRegex(RuntimeError, "Unable to validate log artifacts"):
                self.supervisor.validate_log_artifacts_securely(missing_directory)

            self.assertFalse(missing_directory.exists())

    def test_output_integrity_receipt_blocks_log_artifact_validation(self):
        with tempfile.TemporaryDirectory() as temporary_directory:
            log_directory = Path(temporary_directory).resolve() / "logs"
            log_directory.mkdir()
            parent_file_descriptor = os.open(log_directory, os.O_RDONLY)
            try:
                marker_name = self.supervisor.record_output_integrity_failure(
                    parent_file_descriptor
                )
            finally:
                os.close(parent_file_descriptor)

            with self.assertRaisesRegex(
                RuntimeError,
                "integrity-failure receipt",
            ):
                self.supervisor.validate_log_artifacts_securely(log_directory)
            self.assertTrue((log_directory / marker_name).is_file())

    def test_published_output_integrity_receipt_blocks_current_real_parent(self):
        with tempfile.TemporaryDirectory() as temporary_directory:
            log_directory = Path(temporary_directory).resolve() / "logs"
            log_directory.mkdir()

            marker_name = self.supervisor.record_published_output_integrity_failure(
                log_directory
            )

            with self.assertRaisesRegex(
                RuntimeError,
                "integrity-failure receipt",
            ):
                self.supervisor.validate_log_artifacts_securely(log_directory)
            self.assertTrue((log_directory / marker_name).is_file())

    def test_published_output_integrity_receipt_refuses_symlink_parent(self):
        with tempfile.TemporaryDirectory() as temporary_directory:
            root = Path(temporary_directory).resolve()
            target = root / "replacement-target"
            target.mkdir()
            linked_parent = root / "logs"
            linked_parent.symlink_to(target, target_is_directory=True)

            with self.assertRaises(OSError):
                self.supervisor.record_published_output_integrity_failure(linked_parent)

            self.assertEqual(list(target.iterdir()), [])

    def test_published_output_integrity_receipt_detects_post_write_parent_race(self):
        with tempfile.TemporaryDirectory() as temporary_directory:
            root = Path(temporary_directory).resolve()
            log_directory = root / "logs"
            log_directory.mkdir()
            original_directory = root / "logs.original"
            original_record = self.supervisor.record_output_integrity_failure

            def record_then_replace(parent_file_descriptor):
                marker_name = original_record(parent_file_descriptor)
                log_directory.rename(original_directory)
                log_directory.mkdir()
                return marker_name

            with (
                mock.patch.object(
                    self.supervisor,
                    "record_output_integrity_failure",
                    side_effect=record_then_replace,
                ),
                self.assertRaisesRegex(
                    RuntimeError,
                    "published output parent identity changed",
                ),
            ):
                self.supervisor.record_published_output_integrity_failure(
                    log_directory
                )

            self.assertEqual(list(log_directory.iterdir()), [])
            self.assertTrue(
                any(
                    entry.name.startswith(
                        self.supervisor.ARTIFACT_INTEGRITY_MARKER_PREFIX
                    )
                    for entry in original_directory.iterdir()
                )
            )

    def test_fifo_output_path_fails_without_blocking(self):
        with tempfile.TemporaryDirectory() as temporary_directory:
            output_fifo = Path(temporary_directory).resolve() / "output.fifo"
            os.mkfifo(output_fifo)

            result = subprocess.run(
                [
                    sys.executable,
                    str(SUPERVISOR_PATH),
                    "1",
                    "1",
                    "1",
                    "143",
                    str(output_fifo),
                    "FIFO fixture",
                    "/usr/bin/true",
                ],
                capture_output=True,
                text=True,
                timeout=2,
                check=False,
            )

            self.assertEqual(result.returncode, self.supervisor.SETUP_ERROR_STATUS)
            self.assertIn("Unable to create output log", result.stderr)

    def test_artifact_safety_validator_refuses_fifo_without_blocking(self):
        with tempfile.TemporaryDirectory() as temporary_directory:
            state_fifo = Path(temporary_directory).resolve() / "artifact-safety.state"
            os.mkfifo(state_fifo)
            process = subprocess.Popen(
                [
                    sys.executable,
                    str(SUPERVISOR_PATH),
                    "--validate-artifact-safety-state",
                    str(state_fifo),
                ],
                stdout=subprocess.PIPE,
                stderr=subprocess.PIPE,
                text=True,
            )
            try:
                _stdout, stderr = process.communicate(timeout=2)
            except subprocess.TimeoutExpired:
                process.kill()
                process.communicate(timeout=2)
                self.fail("artifact-safety validation blocked while opening a FIFO")

            self.assertEqual(process.returncode, self.supervisor.SETUP_ERROR_STATUS)
            self.assertIn("Unable to validate artifact-safety state", stderr)

    def test_remove_result_bundle_refuses_symlinked_parent(self):
        with tempfile.TemporaryDirectory() as temporary_directory:
            directory = Path(temporary_directory).resolve()
            real_parent = directory / "real-parent"
            real_parent.mkdir()
            linked_parent = directory / "linked-parent"
            linked_parent.symlink_to(real_parent, target_is_directory=True)
            victim_bundle = real_parent / "victim.xcresult"
            victim_bundle.mkdir()
            victim_file = victim_bundle / "preserve.txt"
            victim_file.write_text("preserve-me\n", encoding="utf-8")

            with self.assertRaisesRegex(RuntimeError, "Unable to remove result bundle"):
                self.supervisor.remove_result_bundle_securely(
                    linked_parent / "victim.xcresult"
                )

            self.assertEqual(victim_file.read_text(encoding="utf-8"), "preserve-me\n")

    def test_remove_result_bundle_unlinks_internal_symlink_without_following(self):
        with tempfile.TemporaryDirectory() as temporary_directory:
            directory = Path(temporary_directory).resolve()
            victim_directory = directory / "victim"
            victim_directory.mkdir()
            victim_file = victim_directory / "preserve.txt"
            victim_file.write_text("preserve-me\n", encoding="utf-8")
            result_bundle = directory / "results.xcresult"
            result_bundle.mkdir()
            (result_bundle / "nested").mkdir()
            (result_bundle / "nested" / "artifact.txt").write_text(
                "delete-me\n",
                encoding="utf-8",
            )
            (result_bundle / "victim-link").symlink_to(
                victim_directory,
                target_is_directory=True,
            )

            self.supervisor.remove_result_bundle_securely(result_bundle)

            self.assertFalse(result_bundle.exists())
            self.assertEqual(victim_file.read_text(encoding="utf-8"), "preserve-me\n")

    def test_remove_result_bundle_refuses_substituted_child_directory(self):
        with tempfile.TemporaryDirectory() as temporary_directory:
            directory = Path(temporary_directory).resolve()
            result_bundle = directory / "results.xcresult"
            result_bundle.mkdir()
            nested_directory = result_bundle / "nested"
            nested_directory.mkdir()
            (nested_directory / "delete-me.txt").write_text(
                "delete-me\n",
                encoding="utf-8",
            )
            outside_directory = directory / "outside"
            outside_directory.mkdir()
            outside_sentinel = outside_directory / "preserve-me.txt"
            outside_sentinel.write_text("preserve-me\n", encoding="utf-8")

            original_open = self.supervisor.os.open
            substitution_performed = False

            def open_with_directory_substitution(
                path,
                flags,
                mode=0o777,
                *,
                dir_fd=None,
            ):
                nonlocal substitution_performed
                if path == "nested" and dir_fd is not None and not substitution_performed:
                    substitution_performed = True
                    nested_directory.rename(result_bundle / "nested.original")
                    outside_directory.rename(nested_directory)
                return original_open(path, flags, mode, dir_fd=dir_fd)

            with (
                mock.patch.object(
                    self.supervisor.os,
                    "open",
                    side_effect=open_with_directory_substitution,
                ),
                self.assertRaisesRegex(
                    RuntimeError,
                    "Unable to remove result bundle",
                ),
            ):
                self.supervisor.remove_result_bundle_securely(result_bundle)

            self.assertTrue(substitution_performed)
            substituted_sentinel = nested_directory / outside_sentinel.name
            self.assertTrue(
                substituted_sentinel.exists(),
                "recursive cleanup must not delete a substituted outside directory",
            )
            self.assertEqual(
                substituted_sentinel.read_text(encoding="utf-8"),
                "preserve-me\n",
            )

    def test_remove_result_bundle_refuses_final_symlink(self):
        with tempfile.TemporaryDirectory() as temporary_directory:
            directory = Path(temporary_directory).resolve()
            victim_bundle = directory / "victim.xcresult"
            victim_bundle.mkdir()
            result_link = directory / "results.xcresult"
            result_link.symlink_to(victim_bundle, target_is_directory=True)

            with self.assertRaisesRegex(RuntimeError, "Unable to remove result bundle"):
                self.supervisor.remove_result_bundle_securely(result_link)

            self.assertTrue(victim_bundle.exists())

    def test_unrelated_unknown_state_does_not_query_process_group(self):
        group_queries = []

        members = self.supervisor.inspect_live_session_members(
            42,
            "101 7 ?\n",
            get_session_id=lambda process_id: 99,
            get_process_group_id=lambda process_id: group_queries.append(process_id) or 7,
        )

        self.assertEqual(members, [])
        self.assertEqual(group_queries, [])

    def test_unrelated_zero_process_group_is_ignored(self):
        group_queries = []

        members = self.supervisor.inspect_live_session_members(
            42,
            "101 0 S\n",
            get_session_id=lambda process_id: 99,
            get_process_group_id=lambda process_id: group_queries.append(process_id) or 0,
        )

        self.assertEqual(members, [])
        self.assertEqual(group_queries, [])

    def test_owned_zero_process_group_is_fail_closed(self):
        with self.assertRaises(self.supervisor.SessionInspectionError):
            self.supervisor.inspect_live_session_members(
                42,
                "101 0 S\n",
                get_session_id=lambda process_id: 42,
                get_process_group_id=lambda process_id: 0,
            )

    def test_owned_process_group_race_is_fail_closed(self):
        with self.assertRaises(self.supervisor.SessionSnapshotRace):
            self.supervisor.inspect_live_session_members(
                42,
                "101 7 S\n",
                get_session_id=lambda process_id: 42,
                get_process_group_id=lambda process_id: 8,
            )

    def test_owned_unknown_state_is_fail_closed(self):
        with self.assertRaises(self.supervisor.SessionInspectionError):
            self.supervisor.inspect_live_session_members(
                42,
                "101 7 ?\n",
                get_session_id=lambda process_id: 42,
                get_process_group_id=lambda process_id: 7,
            )

    def test_owned_zombie_is_not_reported_as_live(self):
        members = self.supervisor.inspect_live_session_members(
            42,
            "101 7 Z+\n",
            get_session_id=lambda process_id: 42,
            get_process_group_id=lambda process_id: 7,
        )

        self.assertEqual(members, [])

    def test_empty_snapshot_is_fail_closed(self):
        with self.assertRaises(self.supervisor.SessionInspectionError):
            self.supervisor.inspect_live_session_members(
                42,
                "",
                get_session_id=lambda process_id: 42,
                get_process_group_id=lambda process_id: 7,
            )

    def test_malformed_snapshot_is_fail_closed(self):
        with self.assertRaises(self.supervisor.SessionInspectionError):
            self.supervisor.inspect_live_session_members(
                42,
                "not-a-pid 7 S\n",
                get_session_id=lambda process_id: 42,
                get_process_group_id=lambda process_id: 7,
            )

    def test_timed_out_snapshot_is_fail_closed(self):
        def timed_out_runner(*args, **kwargs):
            raise subprocess.TimeoutExpired(args[0], kwargs["timeout"])

        with self.assertRaises(self.supervisor.TransientSessionInspectionError):
            self.supervisor.query_live_session_members(42, run_process=timed_out_runner)

    def test_nonfinite_timeout_values_are_rejected(self):
        for value in ("nan", "inf", "-inf"):
            with self.subTest(value=value):
                with self.assertRaises(ValueError):
                    self.supervisor.parse_positive_number(
                        value,
                        "Timeout",
                        allow_fraction=True,
                    )

    def test_transient_inspection_retries_with_remaining_cleanup_time(self):
        current_time = [10.0]
        observed_timeouts = []

        def query_members(owned_session_id, inspection_timeout_seconds):
            self.assertEqual(owned_session_id, 42)
            observed_timeouts.append(inspection_timeout_seconds)
            if len(observed_timeouts) == 1:
                current_time[0] += inspection_timeout_seconds
                raise self.supervisor.TransientSessionInspectionError("timed out")
            return []

        def advance_time(duration):
            current_time[0] += duration

        members = self.supervisor.inspect_until_stable(
            42,
            deadline=12.5,
            query_members=query_members,
            monotonic=lambda: current_time[0],
            sleep=advance_time,
        )

        self.assertEqual(members, [])
        self.assertEqual(observed_timeouts[0], 2.0)
        self.assertAlmostEqual(observed_timeouts[1], 0.45)

    def test_transient_inspection_cannot_extend_cleanup_deadline(self):
        current_time = [20.0]
        observed_timeouts = []

        def query_members(_owned_session_id, inspection_timeout_seconds):
            observed_timeouts.append(inspection_timeout_seconds)
            current_time[0] += inspection_timeout_seconds
            raise self.supervisor.TransientSessionInspectionError("timed out")

        with mock.patch.object(self.supervisor.os, "killpg") as kill_process_group:
            with self.assertRaisesRegex(
                self.supervisor.SessionInspectionError,
                "deadline expired",
            ):
                self.supervisor.inspect_until_stable(
                    42,
                    deadline=20.75,
                    query_members=query_members,
                    monotonic=lambda: current_time[0],
                    sleep=lambda duration: current_time.__setitem__(
                        0,
                        current_time[0] + duration,
                    ),
                )

        kill_process_group.assert_not_called()

        self.assertEqual(observed_timeouts, [0.75])
        self.assertEqual(current_time[0], 20.75)

    def test_snapshot_race_retries_without_returning_stale_members(self):
        current_time = [30.0]
        stale_members = [(101, 7)]
        fresh_members = [(202, 9)]
        query_count = 0

        def query_members(_owned_session_id, _inspection_timeout_seconds):
            nonlocal query_count
            query_count += 1
            if query_count == 1:
                raise self.supervisor.SessionSnapshotRace(
                    f"stale members were {stale_members}"
                )
            return fresh_members

        members = self.supervisor.inspect_until_stable(
            42,
            deadline=31.0,
            query_members=query_members,
            monotonic=lambda: current_time[0],
            sleep=lambda duration: current_time.__setitem__(
                0,
                current_time[0] + duration,
            ),
        )

        self.assertEqual(members, fresh_members)
        self.assertNotIn(stale_members[0], members)

    def test_each_group_is_revalidated_immediately_before_signaling(self):
        group_is_owned = {7: True, 9: True}
        process_groups = {101: 7, 202: 9}
        signals = []

        def get_session_id(process_id):
            process_group_id = process_groups[process_id]
            return 42 if group_is_owned[process_group_id] else 99

        def kill_process_group(process_group_id, signal_number):
            signals.append((process_group_id, signal_number))
            if process_group_id == 7:
                group_is_owned[9] = False

        self.supervisor.signal_owned_groups(
            42,
            [(101, 7), (202, 9)],
            forbidden_group_ids={1, 2},
            signal_number=self.supervisor.signal.SIGTERM,
            get_session_id=get_session_id,
            get_process_group_id=lambda process_id: process_groups[process_id],
            kill_process_group=kill_process_group,
        )

        self.assertEqual(signals, [(7, self.supervisor.signal.SIGTERM)])

    def test_stale_recorded_anchor_reused_in_another_session_sends_no_signal(self):
        signals = []

        signaled = self.supervisor.signal_recorded_session_if_owned(
            owned_session_id=42,
            anchor_process_id=101,
            anchor_process_group_id=7,
            forbidden_session_ids={99},
            forbidden_group_ids={1, 2},
            signal_number=self.supervisor.signal.SIGKILL,
            inspect_members=lambda _session_id, _deadline: [(101, 7), (202, 9)],
            get_session_id=lambda _process_id: 99,
            get_process_group_id=lambda process_id: {101: 7, 202: 9}[process_id],
            kill_process_group=lambda process_group_id, signal_number: signals.append(
                (process_group_id, signal_number)
            ),
            monotonic=lambda: 1.0,
        )

        self.assertFalse(signaled)
        self.assertEqual(signals, [])

    def test_term_phase_inspection_deadline_requests_kill_escalation(self):
        def exhausted_inspection(_owned_session_id, _deadline):
            raise self.supervisor.SessionInspectionDeadlineExpired(
                "term inspection deadline expired"
            )

        session_exited = self.supervisor.wait_for_session_exit(
            42,
            deadline=41.0,
            inspect_members=exhausted_inspection,
            monotonic=lambda: 40.0,
        )

        self.assertFalse(session_exited)

    def test_initial_inspection_cannot_consume_kill_verification_phase(self):
        current_time = [50.0]
        inspection_deadlines = []
        signals = []
        kill_was_sent = [False]

        def inspect_members(_owned_session_id, deadline):
            inspection_deadlines.append(deadline)
            if len(inspection_deadlines) == 1:
                current_time[0] = deadline - 0.1
                return [(101, 7)]
            return [] if kill_was_sent[0] else [(101, 7)]

        def wait_for_exit(_owned_session_id, deadline):
            current_time[0] = deadline
            return False

        def signal_groups(
            _owned_session_id,
            _members,
            _forbidden_group_ids,
            signal_number,
        ):
            signals.append(signal_number)
            if signal_number == self.supervisor.signal.SIGKILL:
                kill_was_sent[0] = True

        cleanup_succeeded = self.supervisor.clean_owned_session(
            process=None,
            owned_session_id=42,
            forbidden_group_ids={1, 2},
            termination_grace_seconds=1,
            kill_verification_seconds=5,
            diagnostic=lambda message: None,
            leader_exit_observed=True,
            inspect_members=inspect_members,
            wait_for_exit=wait_for_exit,
            signal_groups=signal_groups,
            monotonic=lambda: current_time[0],
            sleep=lambda duration: current_time.__setitem__(
                0,
                current_time[0] + duration,
            ),
        )

        self.assertTrue(cleanup_succeeded)
        self.assertEqual(
            signals,
            [self.supervisor.signal.SIGTERM, self.supervisor.signal.SIGKILL],
        )
        self.assertAlmostEqual(inspection_deadlines[0], 80.0)
        self.assertAlmostEqual(inspection_deadlines[1], 85.9)

    def test_waitid_exit_status_is_observed_without_reaping(self):
        class Leader:
            pid = 42

            def wait(self, timeout):
                raise AssertionError("leader must not be reaped while observing status")

        wait_calls = []

        class WaitResult:
            si_pid = 42
            si_code = self.supervisor.os.CLD_EXITED
            si_status = 37

        outcome = self.supervisor.observe_leader_outcome(
            Leader(),
            timeout_seconds=3,
            wait_for_child=lambda id_type, process_id, options: wait_calls.append(
                (id_type, process_id, options)
            ) or WaitResult(),
            monotonic=lambda: 60.0,
            sleep=lambda duration: None,
        )

        self.assertEqual(outcome, 37)
        self.assertEqual(wait_calls[0][0], self.supervisor.os.P_PID)
        self.assertEqual(wait_calls[0][1], 42)
        self.assertTrue(wait_calls[0][2] & self.supervisor.os.WNOWAIT)

    def test_waitid_signal_status_is_normalized_without_reaping(self):
        class Leader:
            pid = 42

        class WaitResult:
            si_pid = 42
            si_code = self.supervisor.os.CLD_KILLED
            si_status = self.supervisor.signal.SIGTERM

        outcome = self.supervisor.observe_leader_outcome(
            Leader(),
            timeout_seconds=3,
            wait_for_child=lambda *_args: WaitResult(),
            monotonic=lambda: 70.0,
            sleep=lambda duration: None,
        )

        self.assertEqual(outcome, 143)

    def test_leader_exit_between_poll_and_identity_lookup_is_allowed(self):
        class Leader:
            pid = 42

            @staticmethod
            def poll():
                raise AssertionError("validation must not reap the session leader")

        def exited_session(process_id):
            raise ProcessLookupError(process_id)

        leader_is_live = self.supervisor.validate_session_leader(
            Leader(),
            42,
            get_session_id=exited_session,
            get_process_group_id=lambda process_id: 42,
        )

        self.assertFalse(leader_is_live)

    def test_real_waitid_observation_keeps_leader_unreaped(self):
        process = subprocess.Popen(["/usr/bin/true"], start_new_session=True)
        try:
            outcome = self.supervisor.observe_leader_outcome(
                process,
                timeout_seconds=3,
            )

            self.assertEqual(outcome, 0)
            self.assertIsNone(process.returncode)
            if sys.platform == "darwin":
                with self.assertRaises(ProcessLookupError):
                    self.supervisor.os.getsid(process.pid)
                with self.assertRaises(ProcessLookupError):
                    self.supervisor.os.getpgid(process.pid)
        finally:
            process.wait(timeout=1)

    def test_leader_identity_error_is_fail_closed(self):
        class Leader:
            pid = 42

            @staticmethod
            def poll():
                return None

        def failed_session_lookup(process_id):
            raise PermissionError(process_id)

        with self.assertRaises(self.supervisor.SessionInspectionError):
            self.supervisor.validate_session_leader(
                Leader(),
                42,
                get_session_id=failed_session_lookup,
                get_process_group_id=lambda process_id: 42,
            )

    def test_cleanup_failure_fallback_kills_only_validated_leader_group(self):
        class Leader:
            pid = 42

            @staticmethod
            def poll():
                return None

            @staticmethod
            def wait(timeout):
                if timeout != 1:
                    raise AssertionError(f"unexpected wait timeout {timeout}")
                return -9

        signals = []
        self.supervisor.terminate_validated_leader(
            Leader(),
            42,
            get_session_id=lambda process_id: 42,
            get_process_group_id=lambda process_id: 42,
            kill_process_group=lambda process_group_id, signal_number: signals.append(
                (process_group_id, signal_number)
            ),
        )

        self.assertEqual(signals, [(42, self.supervisor.signal.SIGKILL)])

    def test_cleanup_failure_fallback_refuses_changed_leader_identity(self):
        class Leader:
            pid = 42

            @staticmethod
            def poll():
                return None

        signals = []
        with self.assertRaises(self.supervisor.SessionInspectionError):
            self.supervisor.terminate_validated_leader(
                Leader(),
                42,
                get_session_id=lambda process_id: 99,
                get_process_group_id=lambda process_id: 42,
                kill_process_group=lambda process_group_id, signal_number: signals.append(
                    (process_group_id, signal_number)
                ),
            )

        self.assertEqual(signals, [])

    def test_mixed_startup_and_cleanup_signals_keep_gate_closed_and_clean_once(self):
        class Leader:
            pid = 424242

            def __init__(self):
                self.wait_count = 0

            def wait(self, timeout):
                self.wait_count += 1
                self.timeout = timeout
                return -9

        leader = Leader()
        handlers = {}
        unmask_count = 0

        def set_signal_handler(signal_number, handler):
            previous_handler = handlers.get(signal_number, self.supervisor.signal.SIG_DFL)
            handlers[signal_number] = handler
            return previous_handler

        def update_signal_mask(operation, _signals):
            nonlocal unmask_count
            if operation == self.supervisor.signal.SIG_BLOCK:
                return set()
            unmask_count += 1
            if unmask_count == 1:
                handlers[self.supervisor.signal.SIGINT](
                    self.supervisor.signal.SIGINT,
                    None,
                )
            elif unmask_count == 2:
                handlers[self.supervisor.signal.SIGTERM](
                    self.supervisor.signal.SIGTERM,
                    None,
                )
                handlers[self.supervisor.signal.SIGHUP](
                    self.supervisor.signal.SIGHUP,
                    None,
                )
            return set()

        with tempfile.TemporaryDirectory() as temporary_directory:
            test_directory = Path(temporary_directory).resolve()
            output_log = test_directory / "startup-signal.log"
            command_state = test_directory / "command-started"
            with (
                mock.patch.object(
                    self.supervisor.signal,
                    "pthread_sigmask",
                    side_effect=update_signal_mask,
                ),
                mock.patch.object(
                    self.supervisor.signal,
                    "signal",
                    side_effect=set_signal_handler,
                ),
                mock.patch.object(
                    self.supervisor.subprocess,
                    "Popen",
                    return_value=leader,
                ),
                mock.patch.object(
                    self.supervisor,
                    "validate_session_leader",
                    return_value=True,
                ),
                mock.patch.object(
                    self.supervisor,
                    "clean_owned_session",
                    return_value=True,
                ) as clean_session,
                mock.patch.object(self.supervisor, "open_command_gate") as write_gate,
            ):
                outcome = self.supervisor.supervise(
                    [
                        "session_supervisor.py",
                        "30",
                        "1",
                        "5",
                        "124",
                        str(output_log),
                        "startup fixture",
                        "/usr/bin/touch",
                        str(command_state),
                    ]
                )

            self.assertEqual(outcome, 130)
            self.assertFalse(command_state.exists())
            write_gate.assert_not_called()
            clean_session.assert_called_once()
            self.assertEqual(leader.wait_count, 1)

    def test_cancellation_signal_latch_blocks_every_signal_before_preserving_first_status(self):
        signal_mask_operations = []

        def update_signal_mask(operation, signals):
            signal_mask_operations.append((operation, set(signals)))
            return set()

        with mock.patch.object(
            self.supervisor.signal,
            "pthread_sigmask",
            side_effect=update_signal_mask,
        ):
            latch = self.supervisor.CancellationSignalLatch()
            first_status = latch.latch(self.supervisor.signal.SIGTERM)
            repeated_status = latch.latch(self.supervisor.signal.SIGTERM)
            mixed_status = latch.latch(self.supervisor.signal.SIGHUP)

        expected_signals = {
            self.supervisor.signal.SIGINT,
            self.supervisor.signal.SIGTERM,
            self.supervisor.signal.SIGHUP,
        }
        self.assertEqual(first_status, 143)
        self.assertEqual(repeated_status, 143)
        self.assertEqual(mixed_status, 143)
        self.assertEqual(
            signal_mask_operations,
            [
                (self.supervisor.signal.SIG_BLOCK, expected_signals),
                (self.supervisor.signal.SIG_BLOCK, expected_signals),
                (self.supervisor.signal.SIG_BLOCK, expected_signals),
            ],
        )

    def test_validation_failure_keeps_gate_closed_and_cleans_session(self):
        class Leader:
            pid = 424243

            @staticmethod
            def wait(timeout):
                raise subprocess.TimeoutExpired("validation fixture", timeout)

        leader = Leader()
        with tempfile.TemporaryDirectory() as temporary_directory:
            output_log = Path(temporary_directory).resolve() / "validation-failure.log"
            with (
                mock.patch.object(
                    self.supervisor.subprocess,
                    "Popen",
                    return_value=leader,
                ),
                mock.patch.object(
                    self.supervisor,
                    "validate_session_leader",
                    side_effect=self.supervisor.SessionInspectionError(
                        "validation failed"
                    ),
                ),
                mock.patch.object(
                    self.supervisor,
                    "clean_owned_session",
                    return_value=True,
                ) as clean_session,
                mock.patch.object(self.supervisor, "open_command_gate") as write_gate,
            ):
                outcome = self.supervisor.supervise(
                    [
                        "session_supervisor.py",
                        "30",
                        "1",
                        "5",
                        "124",
                        str(output_log),
                        "validation fixture",
                        "/usr/bin/true",
                    ]
                )

            self.assertEqual(outcome, self.supervisor.CLEANUP_ERROR_STATUS)
            write_gate.assert_not_called()
            clean_session.assert_called_once()
            self.assertIn(
                "session leader could not be reaped within 1s after cleanup",
                output_log.read_text(encoding="utf-8"),
            )

    def test_observation_error_still_cleans_and_reaps(self):
        class Leader:
            pid = 424244

            def __init__(self):
                self.wait_count = 0

            def wait(self, timeout):
                self.wait_count += 1
                return 70

        leader = Leader()
        with tempfile.TemporaryDirectory() as temporary_directory:
            output_log = Path(temporary_directory).resolve() / "observation-error.log"
            with (
                mock.patch.object(
                    self.supervisor.subprocess,
                    "Popen",
                    return_value=leader,
                ),
                mock.patch.object(
                    self.supervisor,
                    "validate_session_leader",
                    return_value=True,
                ),
                mock.patch.object(
                    self.supervisor,
                    "observe_leader_outcome",
                    side_effect=OSError("waitid failed"),
                ),
                mock.patch.object(
                    self.supervisor,
                    "clean_owned_session",
                    return_value=True,
                ) as clean_session,
                mock.patch.object(self.supervisor, "open_command_gate"),
            ):
                outcome = self.supervisor.supervise(
                    [
                        "session_supervisor.py",
                        "30",
                        "1",
                        "5",
                        "124",
                        str(output_log),
                        "observation fixture",
                        "/usr/bin/true",
                    ]
                )

            self.assertEqual(outcome, self.supervisor.CLEANUP_ERROR_STATUS)
            clean_session.assert_called_once()
            self.assertEqual(leader.wait_count, 1)
            self.assertIn("waitid failed", output_log.read_text(encoding="utf-8"))

    def test_cleanup_uncertainty_does_not_publish_safe_artifact_state(self):
        self.assertIn(
            "artifact_safety_state",
            inspect.signature(self.supervisor.supervise).parameters,
            "the supervisor must expose a dedicated artifact-safety channel",
        )

        class Leader:
            pid = 424246

            @staticmethod
            def wait(timeout):
                return 37

        with tempfile.TemporaryDirectory() as temporary_directory:
            directory = Path(temporary_directory).resolve()
            output_log = directory / "cleanup-uncertainty.log"
            artifact_safety_state = directory / "cleanup-uncertainty.state"
            with (
                mock.patch.object(
                    self.supervisor.subprocess,
                    "Popen",
                    return_value=Leader(),
                ),
                mock.patch.object(
                    self.supervisor,
                    "validate_session_leader",
                    return_value=True,
                ),
                mock.patch.object(
                    self.supervisor,
                    "observe_leader_outcome",
                    return_value=37,
                ),
                mock.patch.object(
                    self.supervisor,
                    "clean_owned_session",
                    return_value=False,
                ),
                mock.patch.object(
                    self.supervisor,
                    "terminate_validated_leader",
                ),
                mock.patch.object(self.supervisor, "open_command_gate"),
            ):
                outcome = self.supervisor.supervise(
                    [
                        "session_supervisor.py",
                        "30",
                        "1",
                        "5",
                        "124",
                        str(output_log),
                        "cleanup uncertainty fixture",
                        "/usr/bin/true",
                    ],
                    artifact_safety_state=artifact_safety_state,
                )

            self.assertEqual(outcome, 37)
            with self.assertRaisesRegex(RuntimeError, "artifact-safety state"):
                self.supervisor.validate_artifact_safety_state_securely(
                    artifact_safety_state
                )

    def test_unsafe_latch_accepts_only_a_pipe_write_end(self):
        self.assertTrue(
            hasattr(self.supervisor, "validate_unsafe_latch_writer"),
            "the supervisor must validate its inherited denial-only latch",
        )
        read_file_descriptor, write_file_descriptor = os.pipe()
        with tempfile.TemporaryFile() as regular_file:
            try:
                self.supervisor.configure_unsafe_latch_writer(
                    write_file_descriptor
                )
                self.supervisor.validate_unsafe_latch_writer(write_file_descriptor)
                with self.assertRaisesRegex(RuntimeError, "unsafe latch"):
                    self.supervisor.validate_unsafe_latch_writer(read_file_descriptor)
                with self.assertRaisesRegex(RuntimeError, "unsafe latch"):
                    self.supervisor.validate_unsafe_latch_writer(regular_file.fileno())
                with self.assertRaisesRegex(RuntimeError, "unsafe latch"):
                    self.supervisor.validate_unsafe_latch_writer(-1)
            finally:
                os.close(read_file_descriptor)
                os.close(write_file_descriptor)

    def test_unsafe_latch_requires_clean_eof_for_safe_publication(self):
        self.assertTrue(
            hasattr(self.supervisor, "unsafe_latch_reached_clean_eof"),
            "the supervisor must fail closed while any latch writer survives",
        )

        read_file_descriptor, write_file_descriptor = os.pipe()
        try:
            self.assertFalse(
                self.supervisor.unsafe_latch_reached_clean_eof(
                    read_file_descriptor
                )
            )
            os.write(write_file_descriptor, b"unsafe\n")
            self.assertFalse(
                self.supervisor.unsafe_latch_reached_clean_eof(
                    read_file_descriptor
                )
            )
        finally:
            os.close(write_file_descriptor)
            os.close(read_file_descriptor)

        read_file_descriptor, write_file_descriptor = os.pipe()
        os.close(write_file_descriptor)
        try:
            self.assertTrue(
                self.supervisor.unsafe_latch_reached_clean_eof(
                    read_file_descriptor
                )
            )
        finally:
            os.close(read_file_descriptor)

        read_file_descriptor, write_file_descriptor = os.pipe()
        os.close(read_file_descriptor)
        os.close(write_file_descriptor)
        self.assertFalse(
            self.supervisor.unsafe_latch_reached_clean_eof(read_file_descriptor)
        )

    def test_unsafe_latch_denial_does_not_block_when_pipe_is_full(self):
        read_file_descriptor, write_file_descriptor = os.pipe()
        os.set_blocking(write_file_descriptor, False)
        try:
            while True:
                os.write(write_file_descriptor, b"x" * 4096)
        except BlockingIOError:
            pass
        os.set_blocking(write_file_descriptor, True)

        process = subprocess.Popen(
            [
                sys.executable,
                "-c",
                """
import importlib.util
import sys

specification = importlib.util.spec_from_file_location("supervisor", sys.argv[1])
module = importlib.util.module_from_spec(specification)
specification.loader.exec_module(module)
file_descriptor = int(sys.argv[2])
module.configure_unsafe_latch_writer(file_descriptor)
result = module.write_unsafe_latch_denial(file_descriptor)
raise SystemExit(1 if result else 0)
""",
                str(SUPERVISOR_PATH),
                str(write_file_descriptor),
            ],
            pass_fds=(write_file_descriptor,),
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
        )
        try:
            try:
                _stdout, stderr = process.communicate(timeout=2)
            except subprocess.TimeoutExpired:
                process.kill()
                process.communicate(timeout=2)
                self.fail("unsafe-latch denial blocked on a full pipe")

            self.assertEqual(process.returncode, 0, stderr)
            self.assertFalse(
                self.supervisor.unsafe_latch_reached_clean_eof(
                    read_file_descriptor
                )
            )
        finally:
            os.close(write_file_descriptor)
            os.close(read_file_descriptor)

    def test_finalization_keeps_cancellation_blocked_until_process_exit(self):
        class Leader:
            pid = 424245

            @staticmethod
            def wait(timeout):
                return 0

        signal_mask_operations = []

        def update_signal_mask(operation, signals):
            signal_mask_operations.append((operation, set(signals)))
            return set()

        with tempfile.TemporaryDirectory() as temporary_directory:
            output_log = Path(temporary_directory).resolve() / "finalization.log"
            with (
                mock.patch.object(
                    self.supervisor.signal,
                    "pthread_sigmask",
                    side_effect=update_signal_mask,
                ),
                mock.patch.object(
                    self.supervisor.signal,
                    "signal",
                    return_value=self.supervisor.signal.SIG_IGN,
                ),
                mock.patch.object(
                    self.supervisor.signal,
                    "sigpending",
                    return_value=set(),
                ),
                mock.patch.object(
                    self.supervisor.subprocess,
                    "Popen",
                    return_value=Leader(),
                ),
                mock.patch.object(
                    self.supervisor,
                    "validate_session_leader",
                    return_value=True,
                ),
                mock.patch.object(
                    self.supervisor,
                    "observe_leader_outcome",
                    return_value=0,
                ),
                mock.patch.object(
                    self.supervisor,
                    "clean_owned_session",
                    return_value=True,
                ),
                mock.patch.object(self.supervisor, "open_command_gate"),
            ):
                outcome = self.supervisor.supervise(
                    [
                        "session_supervisor.py",
                        "30",
                        "1",
                        "5",
                        "124",
                        str(output_log),
                        "finalization fixture",
                        "/usr/bin/true",
                    ]
                )

        self.assertEqual(outcome, 0)
        set_mask_operations = [
            operation
            for operation, _signals in signal_mask_operations
            if operation == self.supervisor.signal.SIG_SETMASK
        ]
        self.assertEqual(
            len(set_mask_operations),
            2,
            "the one-shot supervisor must not hand late cancellation to inherited handlers",
        )


if __name__ == "__main__":
    unittest.main()
