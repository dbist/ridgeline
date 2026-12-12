# Ridgeline — Garmin Enduro 3 watch face

A high-legibility Monkey C watch face: oversized time, date, a goal ring
(steps, floors, intensity minutes or battery), a row of three configurable
metrics, move bar, notification dot and status icons. Built for the Enduro 3's
280×280 memory-in-pixel display (black background, no gradients — the things MIP
actually renders well).

![Ridgeline running in the Connect IQ Enduro 3 simulator](screenshot.png)

Verified on hardware: built with Connect IQ SDK 9.2.0, run in the Enduro 3
simulator (above), side-loaded and applied on an Enduro 3.

The step-goal ring is not visible in that capture because the simulator
reports zero steps by default — at 0% `drawRing` draws only the dim
track, which sits 5px inside the bezel. `preview.svg` below shows the ring
at 84%.

## Install without building

You do not need the SDK just to wear it. Each
[release](https://github.com/dbist/ridgeline/releases/latest) has a prebuilt
`Ridgeline.prg` for the Enduro 3 attached — download it and follow
*Install on the watch* below, using the downloaded file in place of
`build/Ridgeline.prg`.

*What you need to build* and *Build* below are only for changing the face or
building it yourself.

## What you need to build (one-time, ~20 minutes)

1. **Connect IQ SDK Manager** — <https://developer.garmin.com/connect-iq/sdk/>
   On macOS: `brew install --cask connectiq-sdk-manager`.

   Installing the app is **not** the same as installing an SDK. Launch
   `SdkManager.app`, sign in with your Garmin account, install the latest SDK
   from the *SDK* tab, then in the *Devices* tab tick **Enduro 3** and download
   it. Without that second step `monkeyc` fails on an unknown device id.

   You can confirm both landed:

       ls ~/Library/Application\ Support/Garmin/ConnectIQ/Sdks
       ls ~/Library/Application\ Support/Garmin/ConnectIQ/Devices/enduro3

2. **A developer key.** VS Code's `Monkey C: Generate a Developer Key` does
   this, but the extension is not required — the key is an ordinary RSA key in
   PKCS#8 DER:

       mkdir -p ~/.garmin && cd ~/.garmin
       openssl genrsa -out developer_key.pem 4096
       openssl pkcs8 -topk8 -inform PEM -outform DER \
         -in developer_key.pem -out developer_key.der -nocrypt
       chmod 600 developer_key.*

   Keep it outside the repo. It is the identity your builds are signed with and
   must never be committed; `.gitignore` covers `*.der` as a backstop.

3. **VS Code + the Monkey C extension** — optional. Useful for
   `Monkey C: Edit Products` (which writes correct device ids into
   `manifest.xml`) and for its debugger. Everything below uses the CLI instead.

## Build

The SDK ships a `monkeyc` CLI, so no editor is needed:

    SDK=$(cat ~/Library/Application\ Support/Garmin/ConnectIQ/current-sdk.cfg)
    "$SDK/bin/monkeyc" \
      -d enduro3 \
      -f monkey.jungle \
      -o build/Ridgeline.prg \
      -y ~/.garmin/developer_key.der

That is a debug build, fine for the simulator, but most of the file is debug
information. For the watch, and for a release, add `-r` to strip it (the file
shrinks to about a sixth):

    "$SDK/bin/monkeyc" \
      -d enduro3 \
      -f monkey.jungle \
      -o build/Ridgeline.prg \
      -y ~/.garmin/developer_key.der \
      -r

Output lands in `build/` (git-ignored). Only `Ridgeline.prg` goes on the watch;
`gen/`, `*-mir/`, `Ridgeline-settings.json` and `Ridgeline.prg.debug.xml` are
build intermediates.

To see it before it touches hardware:

    "$SDK/bin/connectiq" &                          # launch the simulator
    "$SDK/bin/monkeydo" build/Ridgeline.prg enduro3  # load the app into it

`System.println()` output from the app appears on `monkeydo`'s stdout, which is
the only practical way to read real font metrics and layout values back out —
see *Layout notes* below.

### Strict type checking

The project builds clean at type-check level 3 (strict), with no warnings.
`monkey.jungle` sets `project.typecheck = 3`, so every build enforces it: a
missing annotation or an unsafe use of a nullable value fails the build
without any extra flag.

Patterns the checker needs:

- **Annotate every member, parameter and return type.** Files use
  `import Toybox.X;` rather than `using`, which brings the module's types
  (`Number`, `Dc`, `MenuItem`, ...) into scope for annotations.
- **Narrow with a local and an `if`.** The checker follows
  `if (x == null) { x = 0; }` on a local, but not `(x == null) ? 0 : x` over
  a field such as `info.steps`.
- **Cast values read out of an untyped `Array`** (the metric tuples, hit
  boxes) at the point of use: `m[1] as String`.

One is a genuine API wart worth knowing: `Gregorian.Info` declares `month` and
`day_of_week` as `Number or String`, and they are only `String` under
`FORMAT_MEDIUM`. `layoutMinute` always reads the date in that format
and casts both fields to strings before passing them to the date formatter.

## Install on the watch — no app store needed

The Enduro 3 talks USB **MTP**, not mass storage — it will *not* appear in
Finder as a drive, and macOS has no native MTP support. You need a transfer
client first:

    brew install --cask openmtp

(Android File Transfer is the older answer, but it has been unmaintained for
years and tends to fail on current macOS. On Linux, MTP works natively through
gvfs and no extra client is needed.)

1. Connect the Enduro 3 by USB and open OpenMTP. The watch shows up on the
   device side of the split pane. If nothing appears, check the cable actually
   carries data — Garmin's connector charges over charge-only cables while
   never enumerating.
2. Copy `build/Ridgeline.prg` (the `-r` build) into **`GARMIN/APPS/`** on the watch. Create
   `APPS` if it is missing; it does not exist on a watch that has never had a
   side-loaded app.
3. Eject from OpenMTP, then unplug. The watch re-indexes apps on disconnect.
4. On the watch: hold **UP/MENU** → *Watch Face* → scroll to **Ridgeline** →
   *Apply*.

Side-loading skips Garmin's store review entirely. A store listing would be a
separate developer-account submission.

**Upgrading from a build older than v1.0.0 resets your settings.** The
application id in `manifest.xml` was regenerated for v1.0.0, and the watch keys
stored settings by that id, so it treats v1.0.0 as a different app. Accent
colour, seconds and ring settings revert to their defaults, and the old build
may stay listed as a second *Ridgeline* until you delete its `.prg` from
`GARMIN/APPS/`. The id will not change again.

**Upgrading from v1.0.0: delete it on the watch first.** v1.0.0 had no
settings menu, and copying a newer `.prg` over it keeps that: selecting
Ridgeline offers only *Apply* and *Delete*, with no *Customize*. Before you
copy the new file, switch to another face, then hold **UP/MENU** →
*Watch Face* → **Ridgeline** → *Delete*. After installing, *Customize* appears.
Deleting also clears v1.0.0's stored settings, which are the defaults unless
you changed them in the simulator: Garmin Connect cannot edit a side-loaded
face.

## Settings

Editable on the watch: hold **UP/MENU** → *Watch Face* → **Ridgeline** →
press START → *Customize*. Changes apply immediately.

- Accent colour (orange / red / green / blue / yellow / white)
- Seconds, shown where they fit (off saves battery)
- Seconds power saver (off by default)
- Date format. Choose weekday, day and month (`SAT  12 DEC`, default),
  month and day (`DEC 12`), or day and month (`12 DEC`). The short
  month name comes from the watch's locale and is displayed in uppercase.
- Goal ring on/off
- Ring tracks: steps (default), floors climbed, intensity minutes for the
  week, or battery. Each fills towards the goal set on the watch, or
  Garmin's default when none is set: 10,000 steps, 10 floors or 150
  intensity minutes a week. Battery fills towards 100%; a full battery is
  a complete circle in the accent colour.
- Status icons on/off: a red ✕ while the phone is disconnected, a barred
  ring for Do Not Disturb and a triangle while an alarm is set, shown in a
  centred row with the notification dot above the date. Off hides those
  three; the notification dot always shows.
- Move bar on/off: up to five short red segments at the bottom, just
  inside the ring, one per level of the watch's inactivity prompt. Nothing
  shows once you move.
- Left, middle and right columns: each shows one of heart rate, steps,
  battery, Body Battery, stress, calories, floors climbed, intensity
  minutes, or the Enduro 3's solar intensity, battery days left, next
  sunrise/sunset, altitude and outdoor temperature (default: heart rate /
  steps / battery). Temperature uses Garmin's latest weather observation
  and the watch's temperature units. Missing observations and readings
  older than two hours show `--`.
  Sunrise/sunset needs a location from the last weather update or GPS
  activity, and shows `--` until there is one. If the row runs out of
  room, values of 10,000 or more shorten to `12.3k`. If the smallest font
  still cannot fit a value, the face marks it with `...` where there is room.
  Touch and hold a column to open the watch's own widget for that metric. When the
  notification dot is visible, touch and hold anywhere on the status row
  above the date to open the watch's notifications.
- Reset to defaults, at the bottom of the menu, asks *Reset all settings?*
  first. Confirming puts every setting above back to its default from
  `resources/properties.xml`, redraws the face and updates the menu in place;
  cancelling or pressing back changes nothing.

The ring fills in the accent colour until you reach the goal. Past the
goal, each further multiple of it is a lap in its own colour — light green,
then blue, then purple, then repeating — sweeping over the completed lap. A
lap colour that matches your accent is skipped, so the first lap past the goal
always looks different from the progress towards it.

Garmin Connect cannot change these: Garmin does not support app settings for
side-loaded apps, and side-loading is the only way to install Ridgeline. Use
the on-watch menu instead. To change the defaults a fresh install starts
with, edit `resources/properties.xml` and rebuild.

## Layout notes

Layout is expressed in fractions of screen height so it scales across devices,
but two things are **not** portable and caused real bugs:

**Font heights are device-specific and larger than they look.** Measured on an
Enduro 3 via `dc.getFontHeight()`:

| Font                   | Height |
| ---------------------- | -----: |
| `FONT_NUMBER_THAI_HOT` |    129 |
| `FONT_NUMBER_HOT`      |    107 |
| `FONT_SMALL`           |     34 |
| `FONT_TINY`            |     30 |
| `FONT_XTINY`           |     22 |

A consequence: `layoutMinute` prefers `FONT_NUMBER_THAI_HOT` but rejects it when it
exceeds `h * 0.40` = 112px. At 129px it **always** exceeds that on the Enduro 3,
so this device never uses it and always renders at `FONT_NUMBER_HOT`.

**There is no room below the time.** With a 107px time font centred at
`cy - h*0.05`, the digits end at y=179.5 and the metric rows begin at y=189.4 —
about 15px of clearance, narrower than `FONT_XTINY` at 22px. No font fits
there. Seconds therefore render in the *lower right of the time block*, not
beneath it. `layoutMinute` measures the time text actually drawn and passes
its right edge, centre line and font height to `secondsBox`, so the placement
does not assume a width.

**The bezel clips the corners of the lower rows.** The display is round, so
usable width shrinks as you move away from centre. At the label row's baseline
(y≈244) only x≈47–233 is on-screen, which is why the outer metric columns sit
at `0.26`/`0.74` rather than `0.23`/`0.77`.

Label placement is derived from `getFontHeight()` on both fonts rather than a
second hardcoded fraction, so the gap survives whatever metrics a different
device reports.

To re-measure on another device, print from `onLayout(dc)` and read the values
off `monkeydo` stdout — the SDK does not publish these per-device.

![Layout reference with the step ring at 84%](preview.svg)

## Contributing

Issues and pull requests are welcome. See [CONTRIBUTING.md](CONTRIBUTING.md) for
what to include in a contribution, how to verify a build, and why CI does not
compile the device binary.

## Files

- `source/RidgelineView.mc` — all the drawing.
- `source/RidgelineApp.mc` — entry point, settings reload, touch-and-hold
  to open a metric's widget.
- `source/RidgelineMetrics.mc` — the metrics a column can show and how each
  is read.
- `source/RidgelineRing.mc` — goal-ring maths, kept free of drawing so it
  can be unit tested.
- `source/RidgelineLayout.mc` — where the seconds go beside the time, kept
  free of drawing so it can be unit tested.
- `source/RidgelineSettings.mc` — the on-watch settings menu, the shared
  settings reader and the defaults Reset to defaults writes.
- `source/*Tests.mc` — `(:test)` cases; see CONTRIBUTING.md.
- `scripts/check-resources.sh` — cross-checks resource ids, setting keys,
  list values and reset defaults without the SDK.
- `scripts/check-simulator-tests.py` — runs the `(:test)` build in the
  simulator and judges it by the results summary; see CONTRIBUTING.md.
- `tests/` — the scripts' own tests and sample simulator output; they need
  no SDK.
- `manifest.xml` — app id, target devices, permissions.
- `resources/` — strings, settings, launcher icon.
- `screenshot.png` — Enduro 3 simulator capture of the current layout.
- `preview.svg` — layout reference drawn from the measured metrics above,
  showing the step ring partway round. Regenerate if the layout changes.

## Battery note

The battery goal ring turns red at 15% or below. Enable **Seconds power saver**
to hide seconds during Do Not Disturb or at 15% battery or below. The face
applies the change at its next full redraw.

Seconds use a smaller font when needed to clear the time and goal ring.
If neither font fits, seconds are hidden for that layout.
With seconds enabled, the watch can request a 1 Hz full redraw while the wrist is raised. With the wrist
down the face redraws once a minute, and `onPartialUpdate` repaints only the
small seconds box every second, within the power budget the watch allows a
watch face. If the watch reports that budget exceeded, partial updates stop:
the last second shown stays until the next full redraw (within a minute), and
from then on seconds hide while the wrist is down until the face is reloaded. This is the normal cost of any
seconds-displaying face — turn seconds off in settings if you want the
stock-face battery life back.

## Continuous integration

`checks.yml` runs on pushes to `main` (and by hand via *Run workflow*) and
needs no credentials. It does not run on pull requests, to save Actions
minutes, so a PR is checked once it merges. It covers:

- XML and SVG well-formedness;
- `scripts/check-resources.sh`: strings, properties, setting keys,
  drawables and settings list values agree with the source, and Reset to
  defaults restores every property in `resources/properties.xml` to its
  declared default;
- a guard against key material or build output being committed;
- relative-link validation across the Markdown;
- that the application id is not the scaffold placeholder;
- that `manifest.xml` declares exactly the products this README claims;
- the unit tests in `tests/`: of `scripts/check-simulator-tests.py`, and
  that `scripts/check-resources.sh` catches reset defaults drifting from
  `resources/properties.xml`.

There is deliberately **no automated device build**. The Connect IQ SDK ships
no device definitions — they are a separate, authenticated download — so
building for a specific watch in CI requires Garmin account credentials. Those
are full-privilege personal credentials rather than scoped tokens, and the
decision was not to place them in a public repository's secrets (issue #1).

`build.yml` documents what such a build would require and is manual-dispatch
only. It fails immediately unless `GARMIN_USERNAME`, `GARMIN_PASSWORD` and the
`CIQ_AGREEMENT_HASH` variable are set. Builds are expected to be local, per
the *Build* section above.

## Other devices

Ridgeline supports the Enduro 3 only, and `manifest.xml` lists no other
products. Earlier builds also claimed `enduro2`, `fenix7`, `fenix7x` and
`fr965`, but none of them had ever been built, so the claim was dropped.

Porting to another watch means adding its product id, building it, and
re-measuring the font heights and bezel clearance described in *Layout notes*
— the fr965, for instance, is a 454×454 AMOLED where the `h * 0.40` font
threshold may take the other branch.

## License

Apache License 2.0 — see [LICENSE](LICENSE).
