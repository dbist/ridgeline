#!/usr/bin/env python3
"""Run a prebuilt Ridgeline test PRG against the running Enduro 3 simulator."""

import argparse
import math
import os
from pathlib import Path
import re
import signal
import subprocess
import sys
import tempfile


CONNECTION_ERROR = re.compile(
    r"(?:failed to|unable to|could not|cannot|can't) connect"
    r"|connection (?:refused|reset|failed|error|timed out)"
    r"|\bsimulator (?:connection )?(?:timeout|timed out)\b",
    re.IGNORECASE,
)


def check_results(output):
    """Return the passing count, or reject anything but a complete results block."""
    if CONNECTION_ERROR.search(output):
        raise ValueError("simulator connection error")

    lines = [line.strip() for line in output.split("\n") if line.strip()]
    if not output.endswith("\n") or lines.count("RESULTS") != 1:
        raise ValueError("missing or incomplete final RESULTS block")
    results = lines[lines.index("RESULTS") + 1 :]
    if len(results) < 3 or not re.fullmatch(r"Test:\s+Status:", results[0]):
        raise ValueError("missing or incomplete test results table")

    _, *rows, total, summary = results
    ran = re.fullmatch(r"Ran ([0-9]+) tests?", total)
    counts = re.fullmatch(
        r"(PASSED|FAILED) \(passed=([0-9]+), failed=([0-9]+), errors=([0-9]+)\)", summary,
    )
    if not (ran and counts):
        raise ValueError("missing or malformed final test counts")
    outcome, passed, failed, errors = counts.groups()
    if ran[1] == "0" or not rows:
        raise ValueError("no tests ran")
    if outcome != "PASSED" or (failed, errors) != ("0", "0"):
        raise ValueError("the test summary reports failures or errors")
    if not all(re.fullmatch(r"\S+\s+PASS", row) for row in rows):
        raise ValueError("the results table contains a non-passing or malformed row")
    if ran[1] != str(len(rows)) or passed != ran[1]:
        raise ValueError("the result rows, test total, and passing count do not match")
    return len(rows)


def positive_seconds(value):
    try:
        seconds = float(value)
        if math.isfinite(seconds) and seconds > 0:
            return seconds
    except ValueError:
        pass
    raise argparse.ArgumentTypeError("timeout must be a positive finite number of seconds")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("prg", type=Path, help="existing test PRG built with monkeyc -t")
    parser.add_argument("--timeout", type=positive_seconds, default=120,
                        help="seconds to wait for monkeydo (default: %(default)s)")
    args = parser.parse_args()
    sdk = os.environ.get("SDK")
    if not sdk:
        parser.error("set SDK to the Connect IQ SDK directory")
    if not args.prg.is_file():
        parser.error(f"test PRG not found: {args.prg}")

    command = [str(Path(sdk).absolute() / "bin" / "monkeydo"),
               str(args.prg.absolute()), "enduro3", "-t"]
    build = Path("build")
    try:
        build.mkdir(exist_ok=True)
        with tempfile.NamedTemporaryFile(prefix="monkeydo-", suffix=".log", dir=build,
                                         delete=False) as log:
            log_path = Path(log.name)
            print(f"Simulator test log: {log_path}", flush=True)
            # Isolate the command so timeout/Ctrl-C also stops SDK launcher children,
            # without touching the separately started simulator.
            with subprocess.Popen(command, stdout=log, stderr=subprocess.STDOUT,
                                  stdin=subprocess.DEVNULL, start_new_session=True) as process:
                try:
                    status = process.wait(timeout=args.timeout)
                except (subprocess.TimeoutExpired, KeyboardInterrupt):
                    try:
                        os.killpg(process.pid, signal.SIGKILL)
                    except ProcessLookupError:
                        pass  # The process group already exited.
                    raise
        if status not in (0, 1):
            raise ValueError(f"monkeydo returned unexpected status {status}")
        passed = check_results(log_path.read_text(encoding="utf-8", errors="replace"))
    except subprocess.TimeoutExpired:
        print(f"Simulator test check timed out after {args.timeout:g}s", file=sys.stderr)
        return 124
    except KeyboardInterrupt:
        print("Simulator test check interrupted", file=sys.stderr)
        return 130
    except (OSError, ValueError) as error:
        print(f"Simulator test check failed: {error}", file=sys.stderr)
        return 1

    print(f"Simulator test check passed: {passed} test(s) (monkeydo exit {status})")
    return 0


if __name__ == "__main__":
    sys.exit(main())
