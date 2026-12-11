"""Exercise the local wrapper with a fake SDK; no Garmin tools needed."""

import os
from pathlib import Path
import signal
import subprocess
import sys
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[1]
WRAPPER = ROOT / "scripts" / "check-simulator-tests.py"
FIXTURES = Path(__file__).resolve().parent / "fixtures" / "simulator"


class SimulatorCheck(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.cwd = Path(temp.name)
        self.prg = self.cwd / "test app.prg"
        self.prg.touch()
        self.sdk = self.cwd / "SDK with spaces"
        self.monkeydo = self.sdk / "bin" / "monkeydo"
        self.monkeydo.parent.mkdir(parents=True)
        self.monkeydo.write_text("""#!/usr/bin/env python3
import os
import signal
import sys
import time

assert sys.argv[1:] == [os.environ['TEST_PRG'], 'enduro3', '-t']
sys.stdout.write(os.environ['TEST_OUTPUT'])
sys.stdout.flush()
sys.stderr.write(os.environ.get('TEST_STDERR', ''))
sys.stderr.flush()
if os.environ.get('TEST_HANG'):
    time.sleep(60)
if os.environ.get('TEST_SIGNAL'):
    os.kill(os.getpid(), int(os.environ['TEST_SIGNAL']))
sys.exit(int(os.environ['TEST_STATUS']))
""", encoding="utf-8")
        self.monkeydo.chmod(0o700)

    def fixture(self, name):
        return (FIXTURES / (name + ".txt")).read_text(encoding="utf-8")

    def run_wrapper(self, output, status=1, stderr="", hang=False, killed=False):
        env = dict(os.environ, SDK=str(self.sdk), TEST_PRG=str(self.prg),
                   TEST_OUTPUT=output, TEST_STATUS=str(status), TEST_STDERR=stderr)
        if hang:
            env["TEST_HANG"] = "1"
        if killed:
            env["TEST_SIGNAL"] = str(int(signal.SIGTERM))
        result = subprocess.run(
            [sys.executable, str(WRAPPER), self.prg.name, "--timeout", "1"],
            cwd=self.cwd, env=env, capture_output=True, text=True, timeout=5,
        )
        log_line = result.stdout.splitlines()[0]
        self.assertTrue(log_line.startswith("Simulator test log: "), result)
        log = self.cwd / log_line.split(": ", 1)[1]
        self.assertEqual(log.read_bytes(), (output + stderr).encode())
        return result

    def test_pass_with_normal_and_observed_exit_statuses(self):
        for status in (0, 1):
            with self.subTest(status=status):
                result = self.run_wrapper(self.fixture("passing"), status)
                self.assertEqual(result.returncode, 0, result)
                self.assertIn(f"2 test(s) (monkeydo exit {status})", result.stdout)
        self.assertEqual(len(list((self.cwd / "build").glob("monkeydo-*.log"))), 2)

    def test_singular_total_and_crlf(self):
        output = (self.fixture("passing").replace("secondPass                          PASS\n", "")
                  .replace("Ran 2 tests", "Ran 1 test").replace("passed=2", "passed=1"))
        result = self.run_wrapper(output.replace("\n", "\r\n"))
        self.assertEqual(result.returncode, 0, result)
        self.assertIn("1 test(s)", result.stdout)

    def test_reject_bad_results_even_with_normal_exit_status(self):
        for fixture in ("failed", "error", "no-tests", "missing-summary", "truncated",
                        "mismatched-counts", "connection-error"):
            for status in (0, 1):
                with self.subTest(fixture=fixture, status=status):
                    result = self.run_wrapper(self.fixture(fixture), status)
                    self.assertEqual(result.returncode, 1, result)
                    self.assertIn("Simulator test check failed:", result.stderr)

    def test_require_complete_and_consistent_final_table(self):
        passing = self.fixture("passing")
        for output in (
            passing.replace("Ran 2 tests", "Ran 3 tests").replace("passed=2", "passed=3"),
            passing.replace("secondPass                          PASS", "secondPass                          FAIL"),
            passing.rstrip("\n"),
            passing + "Simulator quit unexpectedly\n",
            passing + "RESULTS\n",
        ):
            with self.subTest(output=output):
                result = self.run_wrapper(output)
                self.assertEqual(result.returncode, 1, result)

    def test_connection_error_overrides_passing_summary(self):
        passing = self.fixture("passing")
        error = self.fixture("connection-error")
        for output, stderr in ((error + passing, ""), (passing, error)):
            with self.subTest(output=output, stderr=stderr):
                result = self.run_wrapper(output, stderr=stderr)
                self.assertEqual(result.returncode, 1, result)
                self.assertIn("simulator connection error", result.stderr)

    def test_unexpected_exit_or_signal_overrides_passing_summary(self):
        for status, killed in ((2, False), (127, False), (0, True)):
            with self.subTest(status=status, killed=killed):
                result = self.run_wrapper(self.fixture("passing"), status, killed=killed)
                self.assertEqual(result.returncode, 1, result)
                self.assertIn("unexpected status", result.stderr)

    def test_timeout_overrides_even_a_complete_passing_summary(self):
        result = self.run_wrapper(self.fixture("passing"), hang=True)
        self.assertEqual(result.returncode, 124, result)
        self.assertIn("timed out", result.stderr)


if __name__ == "__main__":
    unittest.main()
