import importlib.util
from pathlib import Path
import unittest


spec = importlib.util.spec_from_file_location(
    "contract_execution", Path(__file__).with_name("check-contract-test-execution.py")
)
module = importlib.util.module_from_spec(spec)
spec.loader.exec_module(module)
completed = module.has_completed_contract_test


class ContractTestExecutionTests(unittest.TestCase):
    def test_swift_testing_completion_with_suite_count_is_accepted(self):
        for count, noun in [(1, "suite"), (4, "suites")]:
            with self.subTest(count=count):
                self.assertTrue(completed(
                    "✔ Test verifiesToken() passed after 0.1 seconds.\n"
                    f"✔ Test run with 44 tests in {count} {noun} passed after 0.2 seconds.\n"
                ))

    def test_existing_swift_testing_summary_is_accepted(self):
        self.assertTrue(completed(
            "✓ Test verifiesToken() passed after 0.1 seconds.\n"
            "✓ Test run with 1 test passed after 0.2 seconds.\n"
        ))

    def test_ansi_output_is_accepted(self):
        self.assertTrue(completed(
            "\x1b[32m✔ Test verifiesToken() passed after 0.1 seconds.\x1b[0m\n"
            "✔ Test run with 1 test in 1 suite passed after 0.2 seconds.\n"
        ))

    def test_xctest_completion_is_accepted(self):
        self.assertTrue(completed("Test Case '-[TokenTests verifiesToken]' passed (0.1 seconds).\n"))

    def test_zero_start_and_skipped_only_output_are_rejected(self):
        for summary in [
            "✔ Test run with 0 tests passed after 0.2 seconds.",
            "✔ Test run with 0 tests in 1 suite passed after 0.2 seconds.",
            "✔ Test run with 1 test in 1 suite passed after 0.2 seconds.",
        ]:
            with self.subTest(summary=summary):
                self.assertFalse(completed("◇ Test verifiesToken() skipped.\n" + summary))

    def test_suite_summary_alone_does_not_count_as_completed_case(self):
        self.assertFalse(completed(
            "✔ Suite TokenTests passed after 0.1 seconds.\n"
            "✔ Test run with 1 test in 1 suite passed after 0.2 seconds.\n"
        ))

    def test_case_without_successful_run_summary_is_rejected(self):
        self.assertFalse(completed("✔ Test verifiesToken() passed after 0.1 seconds.\n"))

    def test_zero_summary_does_not_validate_a_completed_case(self):
        self.assertFalse(completed(
            "✔ Test verifiesToken() passed after 0.1 seconds.\n"
            "✔ Test run with 0 tests in 1 suite passed after 0.2 seconds.\n"
        ))


if __name__ == "__main__":
    unittest.main()
