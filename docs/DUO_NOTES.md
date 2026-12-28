# Duo notes

## Build version on screen (2026-12-28)

- The strip shows `b<run> · <commit>` beside Disconnect, and settings shows it too: the
  `build-ipa` run number (also the app's `CFBundleVersion`) and the short commit SHA. Nothing is
  edited by hand. A build made any other way shows "local build".
- `scripts/duo-sideload.sh` installs the newest green build of `duo-layout`, not of a pull
  request's branch. For a test build, download its IPA and pass it with `--ipa`.

## Mouse pad opens like the keyboard (2026-12-28)

- The mouse pad is hidden until the strip's mouse button (next to keyboard) is tapped; tap again
  to hide it. It appears where it was: its default spot, or where it was moved to. This replaces
  "always shown" in the entries below.
- One of keyboard and mouse pad is open at a time: opening one closes the other. Our keyboard
  takes the whole controller; the pad is only a part of it.
- Like the keyboard it also closes on Disconnect, when the system keyboard comes up, and when the
  split ends, and it starts closed in a new stream. Turning within the split keeps it open.
- Move controls shows the pad so it can be placed; afterwards it is open or closed as before.
- Closing it lets go of a held mouse button. A theme preview shows the pad only if it was open.
- **Not run on a device yet.**

## Themes (2026-12-27)

- The strip has disconnect, keyboard, mouse pad and settings. Stats, rotation lock, swap (only in a turned
  layout), move controls, reset and themes are in settings. While moving controls the gear is a
  check mark that ends it. This replaces the strip buttons named in the entries below.
- Built in: Default (the purple shell), Zen Garden, Graphite. Imported files: [THEMES.md](THEMES.md),
  4 MB at most; the one applied is kept in Application Support (`duo-theme.json`).
- `DuoTheme.swift` (file format, store, colours), `DuoThemeUI.swift` (settings, preview bar,
  import). `DuoThemeFile` is Codable, so a later theme builder can write the same format.
- Known limit: in a turned layout the file picker and link prompt appear sideways.
- **Not run on a device yet.**

## Mouse pad (2026-12-26)

- The split's controls have a touchpad in the middle. It uses its own `RelativeTouchHandler`,
  whatever the touch mode setting says: drag to move, tap to click, two-finger tap for right
  click, two-finger drag to scroll, long press then drag to hold the left button.
- The handler measures against the stream view, so a swipe on the pad moves the pointer as
  far as the same swipe on the video. It is given only the pad's own touches.
- To make room, View, Guide and Menu moved up between the bumpers.
- The pad can be dragged like the other controls, and stays behind them.
- **Not run on a device yet.**

## Movable controls (2026-12-26)

- The strip's move button (four arrows) turns on editing: drag any controller button, stick,
  the d-pad or the mouse pad; nothing is sent to the PC meanwhile. Tap it again to finish. The reset button,
  shown only while editing, restores the default arrangement.
- Saved in `UserDefaults` (`DuoControlLayout`) as fractions of the pad, moved controls only.
  Face buttons are saved by diamond position, so the A/B, X/Y swap setting still applies.
- Controls may overlap. The keyboard can't be rearranged. Upstream has no custom-layout code
  to reuse.
- **Not run on a device yet.**

## Home bar on the side (2026-12-23)

- iOS draws the home bar along the bottom of the interface, and the turned layout turned only
  our views. Once gravity has been read, a turned split now asks for the orientation with the
  video at the top; the split carries over and is then laid out unturned.
- At most two such turns per split or swap tap, and none after a turn that ended the split
  within 3 s, until a swap tap. If iOS refuses, the turned layout stays as before, home bar
  on the side. If iOS neither refuses nor turns, it may draw a scaled window instead.
- **Not run on a device yet.** Unknown: whether the inner display honors the request,
  especially upside down. `UIRequiresFullScreen` is still set; try removing it if not.

## Split that stays, rotation lock, purple shell (2026-12-18)

- Once split, opening the phone flat keeps the arrangement. It ends when the phone is turned
  (gravity in the screen's plane above 0.6 g and more than 60 degrees from "video above
  controls", for about 0.5 s), closed (hinge closed or the view changes size), or the stream
  ends. A phone lying nearly flat changes nothing.
- Past a 135 degree hinge angle gravity no longer moves the video, unless it shows a turn.
- While split the interface is held to one orientation through
  `AppDelegate.duoOrientationLock`, so iOS can't rotate the layout away. Turns are followed
  from gravity instead.
- The lock button in the strip ignores turning until tapped again. The swap button works
  only while the phone is folded and unlocked.
- The debug line is gone. The stats chips are hidden until the stats button is on.
- The panel and keyboard look like a see-through purple shell, drawn in code.
- **Not run on a device yet.**

## Automatic laptop split without iOS rotating (2026-12-18)

- On the device, the interface stayed landscape when half folded like a laptop: the fold ran
  top to bottom in the window, so the old check refused to split.
- Now the app turns the layout itself. With such a fold, `StreamFrameViewController` turns
  the panel and the stream view a quarter turn (bounds, center and transform). Touches need
  no correction. A fold running left to right in the window works as before.
- `DuoPoseObserver` reads CoreMotion gravity, only while partly folded, with
  `deviceMotionBody` set to itself (iOS 27.0) so gravity is along the view's own axes.
  Gravity along the fold means book (full screen); otherwise split.
- Gravity only describes the half with the sensor. Clearly across the fold: that half stands
  and gets the video (and its side is remembered, `DuoSensorFar`). Not: it lies flat, so the
  video goes on the other half. Assumed until learned: the sensor is in the left half of a
  landscapeLeft window.
- The turned layout has a swap button. It fixes whichever guess was wrong: the direction of
  gravity (`DuoGravityReversed`) or the sensor's side.
- A fold running left to right keeps the top half for video unless gravity clearly says the
  window is upside down.
- In every split layout the keyboard button shows the panel's own compact keyboard in place of
  the controller, so it turns with the layout (US layout). The full-screen stream keeps the
  system keyboard.
- Known limits: in a turned layout (only if iOS refuses to turn the interface, see "Home
  bar" below) alerts, and the system keyboard from the three-finger tap or
  opened before folding, still follow the interface and appear sideways. The keyboard button
  closes that system keyboard.
- **Not run on a device yet.**

## Rotation fix (2026-12-18): stream stayed sideways in laptop pose

- `SWRevealViewController` (the root) now allows every orientation; UIKit's iPhone default
  left out upside down. The app delegate still limits everything but the inner display to
  landscape.
- The stream screen asks UIKit for the orientations again when it appears.
- The readout now lists each controller's orientations (P, U, L, R), the raw device
  orientation and the last geometry request. Tap it to request portrait, upside down, then
  everything allowed again.
- **Not run on a device yet.** `UIRequiresFullScreen` is still set; try removing it if the
  readout shows portrait allowed everywhere and the request is still refused.

## First device run (2026-12-18, iOS 27.4): no split

- **Cause:** the app declared landscape only. iPhone Duo's inner display keeps to that by
  scaling a 951x669 landscape window into the upright 669x951 screen, so the folded phone
  showed a letterboxed stock screen. The screenshot's control positions match that exactly.
- **Fix:** portrait is in `Limelight-Info.plist`, and `AppDelegate.m` allows it only on the
  inner display (phone idiom, regular x regular). The display-matching stream resolutions
  stay landscape. The pose check no longer waits for a hinge update.
- **Not run on a device yet.** The text at the top of the stream is a temporary
  readout: fold the phone, screenshot it. Remove `readout()` and `addDuoReadout` afterwards.
- Side effect: on the inner display the menus can now be portrait too.

## Morning summary

### Run this (Arch machine, Duo plugged in)

```bash
cd ~/Repos/firstmate/moonlight-ios && ./scripts/duo-sideload.sh
```

- The first run asks once before installing anything missing (pacman may ask for your sudo
  password), and starts `gh auth login` if you are not signed in to GitHub. Then it opens
  Impactor: sign in with the sideload Apple ID, pick the `.ipa` path the script printed,
  click Install.
- In Moonlight's settings, leave On-Screen Controls on anything but **Off** (see below).
- If it fails, the log is `~/moonlight-build/sideload.log`.

### Last green runs

On 5825d3c, the last code commit (later commits change only this file):

- build-ipa: https://github.com/el-mango-cosmico/moonlight-ios/actions/runs/50221420559
- sideload-script (ends at "no device found", exit 7, as expected): https://github.com/el-mango-cosmico/moonlight-ios/actions/runs/50221420571
- CI (iOS and tvOS): https://github.com/el-mango-cosmico/moonlight-ios/actions/runs/50221420488

### What changed

| File | Change |
| --- | --- |
| `Limelight/Duo/DuoPoseObserver.swift` | New. Reports tabletop pose and the fold frame |
| `Limelight/Duo/DuoControlPanel.swift` | New. Strip, stats chips, disconnect card, controller |
| `Limelight/ViewControllers/StreamFrameViewController.m` | Creates the observer and panel; sizes the stream view above the fold |
| `Limelight/Input/StreamView.h/.m` | `toggleKeyboard` (moved from the three-finger tap) and `setOnScreenControlsSuppressed:` |
| `Limelight/Stream/StreamManager.h/.m` | `getStats` returns the numbers as fields |
| `Limelight/Input/Moonlight-Bridging-Header.h` | Imports for Swift |
| `Moonlight.xcodeproj/project.pbxproj` | Lists the two Swift files in the iOS target |
| `scripts/duo-sideload.sh` | New. The morning script |
| `.github/workflows/sideload-script.yml` | New. Lints the script and runs `--check` on Arch |

### Acceptance criteria that still need the Duo

Only "the workflow builds the .ipa with no Mac" is proven. Everything else needs the device:
installing it, switching into and out of the split layout mid-stream, nothing under the fold,
every button and both sticks in a game, the disconnect card, stats and hide-stats, the keyboard,
unchanged behaviour on a non-Duo iPhone, and unchanged pairing, app list and settings.

### Unsure about

- **Nothing here has run on a device or simulator.** It compiles; layout, touch and hinge
  behaviour are untested.
- On-Screen Controls set to **Off**, with multi-controller mode on and no physical controller:
  Moonlight then doesn't include controller 1 in the gamepad mask it sends the PC, so the
  panel's input may be ignored. Fixing it means changing `ControllerSupport.m`, which is
  outside the codebase map, so it was left alone.
- The `textFieldDidEndEditing` change in `StreamView.m` also runs on non-Duo iPhones: it lets
  the keyboard reopen in one tap after its own dismiss key. That is the one behaviour difference
  from upstream there.
- In tabletop the swipe-from-edge exit is off, so a left-stick drag can't end the stream.
- If the iOS keyboard is taller than the space below the strip, the strip moves up over the
  fold, so Disconnect stays reachable.
- The script never handles the Apple ID email, so the first install is through the Impactor app.
  Later runs use plumesign only if it sees the account Impactor saved; that sharing is read from
  the source, not tried.
- The Developer Mode check uses `idevicedevmodectl` and only warns.

## Plan for the layout switch (written before step 4)

- `DuoPoseObserver` is an invisible view filling the stream screen. It reports tabletop when
  an active `.division` reserved region is wider than it is tall (active already means partly
  open). It gives the fold frame in the screen's coordinates.
- `StreamFrameViewController` keeps one `DuoControlPanel` for the stream and adds it only in
  tabletop. The panel covers the whole screen but only its own controls take touches.
- In tabletop the stream view's frame is the stream's aspect ratio, fit and centred in the
  area above the fold minus 8 pt. Sizing the view (not only the video) means no scaling
  setting can push video into the fold, and `StreamView.layoutSubviews` already resizes the
  video layer, so `VideoDecoderRenderer.m` needs no change and the layer is never recreated.
- Below the fold (plus 8 pt) the panel draws the strip and controller.
- Stock on-screen controls are switched off while the panel is up and restored after.
- Outside tabletop every frame is what upstream computes.

## Assumptions and decisions

- Target: a personal sideloaded app, so simple code over configurability.
- Used the UIKit hinge API (`UIHingeInteraction`), which upstream `StreamView.m` already uses,
  not SwiftUI `onHingeChange`. No hosting controller needed.
- Signatures checked on developer.apple.com: `UIHingeInteraction`, `UIHinge.Status`,
  `UIView.reservedRegions(kind:options:)`, `UIView.ReservedRegion`.
- The reserved region's frame already includes the system margins; the spec's extra 8 pt is
  added on top.
- `Moonlight.xcodeproj/project.pbxproj` is not in the spec's codebase map, but new Swift files
  cannot be compiled without listing them there. The only edits are those file entries, in the
  iOS target only (tvOS is untouched).
- `StreamView.h` and `StreamManager.h` are also outside the map; they declare the public methods
  the map asks for in the `.m` files.
- Stats chips turn amber above 30 ms latency or 2% drops (constants in `DuoControlPanel`).
- Stick dead zone, stick-click double tap and A/B, X/Y swapping copy `OnScreenControls.m`.
- The disconnect confirmation is a card on the lower half, not a system alert, so nothing is
  drawn above the fold.
- The script keeps each build in `~/moonlight-build/run-<id>/`. `--skip-deps` also skips
  starting `usbmuxd`. Exit code 7 means no device was found.
- `sideload-script.yml` adds `actions: read` (to download the build) and uses the automatic
  `github.token`. It keeps `contents: read` and needs no secrets.
