# Contributing to Ridgeline

Issues and pull requests are welcome. If you would rather fork the project and
build your own face from it, that is equally fine — the Apache-2.0 license lets
you do that.

## Getting started

The README already covers one-time SDK setup, building, and installing on the
watch. Before you open a PR, follow those steps from a clean clone and confirm
that `monkeyc` builds the `.prg` successfully.

That needs a Garmin account: the SDK Manager only downloads the SDK and the
Enduro 3 device files after you sign in, and `monkeyc` cannot build for a
device whose files are missing.

## Running the unit tests

`(:test)` cases live in `source/*Tests.mc`: the goal-ring maths in
`RidgelineRingTests.mc`, seconds geometry in `RidgelineLayoutTests.mc`, the metric caches and sunrise/sunset lookup in
`RidgelineMetricsTests.mc`, and the settings reader and Reset to defaults in
`RidgelineSettingsTests.mc`. They run in the simulator, not in CI. With
`SDK` set as in the README's *Build* section:

    "$SDK/bin/connectiq" &                    # wait for the simulator to open
    mkdir -p build
    "$SDK/bin/monkeyc" -d enduro3 -f monkey.jungle \
      -y ~/.garmin/developer_key.der -t -o build/RidgelineTest.prg &&
    SDK="$SDK" scripts/check-simulator-tests.py build/RidgelineTest.prg

Run the [local check](scripts/check-simulator-tests.py) only after a successful
`monkeyc -t` build. It uses Python 3 (standard library only) on macOS or Linux,
keeps combined `monkeydo` stdout and stderr in a new `build/monkeydo-*.log` per
run, and prints the log path. The default timeout is 120 seconds; override it
with `--timeout SECONDS`.

On macOS with Connect IQ SDK 9.2.0 and Enduro 3, `monkeydo` can return exit
status `1` after a passing run (issue #83). The wrapper accepts `0` or `1` only
when the final results table contains at least one test, all rows pass, and the
table, `Ran N tests` line, and `PASSED` totals agree with zero failures or
errors. Missing or incomplete results, simulator connection errors, and
timeouts fail the check. The mismatch has not been verified on other SDK
versions or platforms.

To test the wrapper itself without the SDK, run
`python3 tests/test_simulator_check.py`.
`python3 tests/test_check_resources.py` checks that
`scripts/check-resources.sh` catches reset defaults drifting from
`resources/properties.xml`.

`(:test)` code is left out of normal builds, so it never ships in the `.prg`.

## What to include in a pull request

1. **It builds.** The PR should leave `monkeyc` able to produce the device
   binary without errors or warnings. `monkey.jungle` enforces strict type
   checking (level 3), so a plain build already fails on a missing annotation
   or an unsafe nullable; see the README, *Strict type checking*.
   If you touch `resources/` or setting keys, run `scripts/check-resources.sh`
   too: CI cannot compile, so it is what catches a missing string or property.
2. **Say how you checked it.** Watch faces are device-specific because of font
   metrics, layout fractions, and the round screen. Please state which physical
   watch or which simulator device you ran it on.
3. **Layout changes must derive from runtime font metrics.** The current layout
   deliberately avoids hardcoded pixel sizes and instead uses
   `dc.getFontHeight()` and fractions of screen height. Any visual change
   should follow that pattern so it stays correct across devices.
4. **Keep the CLI-first workflow.** The project is intended to build without
   requiring any particular editor, so avoid adding editor-specific files,
   extensions, or project formats unless there is a clear reason to do so.

## Why CI does not build the device binary

The public GitHub Actions workflow (`checks.yml`) runs the static checks
listed in the README, *Continuous integration*: XML/SVG well-formedness,
`scripts/check-resources.sh`, a guard against committed keys or build output,
relative Markdown links, the application id, the product list, and the
tests of `scripts/check-simulator-tests.py`. It needs
no secrets. It runs
on pushes to `main` rather than on pull requests, to save Actions minutes, so
run the same checks locally if you want them before review. What it does
**not** do is compile for a watch. Device definitions are a separate, authenticated download
from Garmin, and building for a specific watch requires personal Garmin account
credentials. That decision is recorded in issue #1. For this repository, local
verification is what counts.

## Releases

Releases are cut by the maintainer; the steps, including the checksum and
signed tag, are in [RELEASING.md](RELEASING.md).

## Licensing

By contributing, you agree that your contribution is licensed under the
Apache-2.0 license, the same license that covers the rest of the project.
See [LICENSE](LICENSE) for the full text.
