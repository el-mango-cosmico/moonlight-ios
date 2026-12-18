# Moonlight Duo MVP spec

Dec 17, 2026

## Goal and MVP scope

The MVP is a fork of moonlight-ios that, in tabletop pose on iPhone Duo, shows the game stream above the fold and an on-screen controller plus a status strip below it. Everything else stays stock Moonlight.

**In the MVP**

- Detect tabletop pose (hinge partly open, fold horizontal) and switch to the split layout; switch back when flat or closed.
- Top half: the video, fit to 16:9, never crossing the fold.
- Bottom half: a status strip (Disconnect, live stats, keyboard button, hide-stats toggle) and an Xbox-style controller: two sticks, d-pad, A/B/X/Y, LB/RB, LT/RT, View, Menu, Guide.
- Disconnect asks for confirmation before ending the stream.
- Built by the existing GitHub Actions workflow (build-ipa.yml) as an unsigned .ipa for sideloading.

**Out of the MVP**

- Layout variants B and C from the mockups (minimal pad, touchpad mode).
- New settings screens, button remapping, haptics tuning, themes.
- Any change to pairing, networking, video decoding or the tvOS target.
- App Store release.

## Device and pose behavior

The target is iPhone Duo on iOS 27.1 or later, built with Xcode 27.1, which is the first SDK with the Duo hinge APIs.

| Pose | What the app shows |
| --- | --- |
| Tabletop: hinge partly open, fold horizontal | Split layout: video above the fold, strip and controller below |
| Flat open | Stock Moonlight: full-screen video, normal on-screen controls |
| Closed (cover screen) | Stock Moonlight |
| Book pose: hinge partly open, fold vertical | Stock Moonlight (not in scope) |

Pose changes mid-stream must not drop the connection. The layout animates over about 0.25 s; the video layer is resized, never recreated.

APIs to use (confirm exact signatures in Apple’s docs before coding):

- SwiftUI `onHingeChange` gives the hinge state and angle; a status of `.partiallyOpen` is the trigger.
- `reservedRegions(kind:...)` or a GeometryReader gives the fold’s frame, so nothing is drawn under the crease.
- UIKit fallback: `windowScene(_:didUpdateEffectiveGeometry:)` on the scene delegate.

Sources: [Kodeco, Seeing Double with the iPhone Duo](https://www.kodeco.com/54224360-seeing-double-with-the-iphone-duo), [Classmethod, iOS 27.1 iPhone Duo APIs](https://dev.classmethod.jp/en/articles/ios27-1-iphone-duo-new-apis/), [Apple Developer Forums thread](https://developer.apple.com/forums/thread/848021).

## Layout in tabletop pose

Build board A of the mockups. Boards B and C are later ideas; the States board shows the edge cases.

[Moonlight Duo mockups](https://claude.ai/artifact/QHNbYh86vnVBNKXMH2jBmQ?live=1)

**Top half (above the fold)**

- Video aspect-fit at 16:9, centered, black bars where it doesn’t fill.
- Nothing else drawn here: no overlay, no stats.

**Fold**

- Keep every control and the video out of the fold region the system reports, plus 8 pt margin each side.

**Bottom half, strip (52 pt tall)**

- Left: Disconnect button, red outline, power icon. Opens the confirm sheet (States board, panel 2).
- Center: stats chips, monospaced, from Moonlight’s existing stats: fps, network latency, % frames dropped, resolution and codec. Refresh once per second.
- A chip turns amber when latency exceeds 30 ms or drops exceed 2% (starting values; keep them as constants).
- Right: keyboard button, then the hide/show stats button. Hidden stats leave Disconnect, keyboard and the toggle.

**Keyboard pop-out**

- One tap on the keyboard button opens the iOS keyboard; a second tap, or the keyboard’s own dismiss key, closes it.
- The keyboard docks over the bottom half, covering the controller. The video above the fold stays fully visible and the stream never resizes.
- While it is open, the button shows as active (accent color) and the strip stays above the keyboard so Disconnect is still reachable.
- It reuses Moonlight’s existing keyboard path, the one the three-finger tap opens today, including its toolbar of special keys (Esc, Tab, Win, Ctrl and so on). The three-finger tap keeps working.

**Bottom half, controller**

- Row under the strip: LT, LB on the left; RB, RT on the right.
- Left stick upper left, d-pad lower middle-left; A/B/X/Y upper right, right stick lower middle-right; View, Menu and Guide in the center.
- Every touch target at least 44 pt. Multitouch: both sticks and any buttons can be held at once.
- Sticks are analog with a dead zone, and snap back to center on release.
- Colors from the mockup: background #0E1116, controls #171B22 with a #2A3038 border, accent #3DDBD9.

## Codebase map

The change is a new Swift panel plus small hooks in the stream screen; the streaming core is untouched. Paths are in the upstream moonlight-ios repo as of today.

| File | What it does now | MVP change |
| --- | --- | --- |
| Limelight/ViewControllers/StreamFrameViewController.m (769 lines) | Builds the stream screen, the stats overlay (updateStatsOverlay) and returnToMainFrame | Observe pose; in tabletop, shrink the stream view to the top half and add the Duo panel below |
| Limelight/Input/StreamView.m | Touch input and Moonlight’s own on-screen controls | Turn its on-screen controls off while the Duo panel is shown; move the three-finger keyboard toggle (in touchesBegan) into a public toggleKeyboard method |
| Limelight/Input/OnScreenControls.m (1115 lines) | Draws the stock virtual pad; shows how to drive ControllerSupport | Read only, as the reference for input calls |
| Limelight/Input/ControllerSupport.h | getOscController, updateLeftStick/RightStick, updateTriggers, setButtonFlag/clearButtonFlag, updateFinished | Called from the new panel; no change |
| Limelight/Stream/StreamManager.m | getStatsOverlayText builds the stats string from video\_stats\_t | Add a method that returns the numbers as fields, not one string |
| Limelight/Stream/VideoDecoderRenderer.m | Sizes AVSampleBufferDisplayLayer to the view bounds | Make sure the layer follows the stream view’s new frame on pose change |
| Limelight/Input/Moonlight-Bridging-Header.h | Swift bridging header; configured but empty, no Swift files yet | Import ControllerSupport.h, Controller.h and the button flag header |
| New: Limelight/Duo/DuoControlPanel.swift | — | The strip and controller, as a UIView (or SwiftUI in a UIHostingController) |
| New: Limelight/Duo/DuoPoseObserver.swift | — | Wraps the hinge API; publishes tabletop on/off and the fold frame |

## Implementation steps

Work on a `duo-layout` branch; each step is one commit that still builds.

1. Confirm the build. Already done on Dec 17: build-ipa.yml produced Moonlight-unsigned.ipa from the untouched fork with Xcode 27.1. Re-run it once before changing code.
2. Add the Swift bridge. Fill Moonlight-Bridging-Header.h with the ControllerSupport, Controller and button-flag headers. Add an empty Swift file to prove mixed builds work.
3. Pose observer. DuoPoseObserver.swift reports `isTabletop` and `foldFrame` and notifies on change. On devices without a hinge it always reports not-tabletop.
4. Layout switch. In StreamFrameViewController, observe the pose. Tabletop: stream view frame = area above the fold; add the panel below. Otherwise: remove the panel and restore the full-screen frame. Check the video layer follows the new frame.
5. Stats as data. Add a StreamManager method returning fps, latency, drop % and resolution/codec as separate values. Keep getStatsOverlayText working.
6. Strip. Disconnect button with confirm sheet calling the existing returnToMainFrame path; stats chips on a 1 s timer; keyboard button calling StreamView’s new toggleKeyboard; hide-stats toggle. Keep the strip pinned above the keyboard while it is open.
7. Controller. Buttons and sticks call ControllerSupport with the controller from getOscController, the same calls OnScreenControls.m makes, then updateFinished. Turn off StreamView’s own on-screen controls while the panel is up.
8. Polish. 0.25 s layout animation, amber chip thresholds, accessibility labels on every control.
9. Build the .ipa through Actions and hand it over for on-device testing.

## Acceptance criteria

The MVP is done when every box below is ticked on a real iPhone Duo, streaming from the homelab PC.

- [ ] The Actions workflow builds the .ipa with no local Mac, and the app installs with Impactor or SideStore.
- [ ] Folding to tabletop mid-stream switches to the split layout within 0.5 s, with no disconnect.
- [ ] Opening flat or closing switches back to stock Moonlight, with no disconnect.
- [ ] No video or control sits under the fold.
- [ ] Every button and both sticks register in a game, including two sticks and a button held together.
- [ ] Disconnect asks first; “Keep playing” cancels and “Disconnect” returns to the host list.
- [ ] Stats update about once a second; hide-stats hides them and the choice holds for the session.
- [ ] The keyboard button opens the keyboard in one tap and closes it in one tap; typed keys reach the PC; the video stays visible and Disconnect stays reachable while it is open.
- [ ] On a non-Duo iPhone, the app behaves exactly like upstream Moonlight.
- [ ] Pairing, the app list and settings are unchanged.

## Security and constraints

The guiding rule is simplicity: a small, readable diff that leaves Moonlight’s security-relevant code alone.

- No changes to pairing, certificates, KeychainManager, CryptoManager, HTTP or networking code.
- No new dependencies: no CocoaPods, no Swift packages, no third-party SDKs, no analytics or crash reporting.
- No new network calls, entitlements or permissions.
- Keyboard input goes only through Moonlight’s existing path to the paired PC; nothing typed is logged or stored.
- The fork stays GPL-3.0 with upstream’s license and credits intact.
- The workflow keeps `contents: read` permissions and no secrets; signing happens on the user’s machine, never in CI.
- Sideload with a separate Apple ID made for this, not the main one.

## Prompt for the coding agent

Commit this spec to the fork as docs/DUO\_MVP\_SPEC.md (and the mockup PNGs under docs/mockups/), then paste this into Claude Code with the fork as the repo.

```markdown
You are working on my public fork of moonlight-ios (GPL-3.0). Goal: an MVP for iPhone Duo.
In tabletop pose (hinge partly open, fold horizontal), show the game stream above the fold
and a status strip plus an Xbox-style on-screen controller below it. Everything else must
stay stock Moonlight.

Read docs/DUO_MVP_SPEC.md first and follow it exactly: scope, layout, codebase map,
implementation steps 1-9, acceptance criteria, and security constraints. The visual target
is docs/mockups/board-A.png (and board-States.png for edge cases), if present.

Rules:
- Work on a branch named duo-layout. One commit per implementation step; every commit builds.
- New code in Swift under Limelight/Duo/. Keep changes to existing Objective-C files minimal.
- Drive input through ControllerSupport exactly as OnScreenControls.m does.
- The keyboard button must reuse StreamView's existing keyboard path (today's three-finger tap).
- Do not touch pairing, crypto, networking, video decoding, or the tvOS target.
- No new dependencies, entitlements, network calls, or logging of user input.
- Check the iOS 27.1 hinge API signatures (onHingeChange, reservedRegions) in Apple's docs
  before using them; do not guess.
- I have no Mac. Builds run only through .github/workflows/build-ipa.yml on GitHub Actions.
  Push the branch so the workflow builds Moonlight-unsigned.ipa; fix any build errors it reports.
- Do not rename the workflow, the branch, or the Moonlight-unsigned-ipa artifact: my sideload
  steps in the spec depend on those names. It runs on the xcode-27 runner with Xcode 27.1.
- Before step 4, stop and show me the plan for the layout switch. Ask before any change
  outside the files in the codebase map.

When done: list what you changed per file, which acceptance criteria you could not verify
without a device, and anything you were unsure about.
```

## Sideloading on Arch Linux

Every push to `duo-layout` builds Moonlight-unsigned.ipa on GitHub Actions in about 2 minutes. You install it from Arch over USB with Impactor, which signs it with your Apple ID. Once SideStore is on the phone, later installs and the weekly refresh need no computer at all.

### One-time setup (about 20 minutes)

1. Make a separate Apple ID just for sideloading. Never use your main one: these tools need its password.
2. Install the tools on Arch:

```bash
sudo pacman -S --needed usbmuxd libimobiledevice github-cli flatpak
sudo systemctl enable --now usbmuxd
gh auth login            # GitHub account that owns the fork
flatpak search impactor  # then: flatpak install flathub <the Impactor app ID shown>
```

3. Plug the Duo in by USB, unlock it and tap **Trust**. Check it’s seen with `idevice_id -l` (prints its ID).
4. On the Duo, turn on Developer Mode: Settings, Privacy & Security, Developer Mode. The phone restarts.

### Each new build (from Arch)

```bash
REPO=el-mango-cosmico/moonlight-ios
RUN=$(gh run list -R $REPO -w build-ipa.yml -b duo-layout -s success -L 1 \
      --json databaseId -q '.[0].databaseId')
rm -rf ~/moonlight-build
gh run download "$RUN" -R $REPO -n Moonlight-unsigned-ipa -D ~/moonlight-build
cd ~/moonlight-build && sha256sum -c Moonlight-unsigned.ipa.sha256
```

Then open Impactor, sign in with the sideload Apple ID, pick `~/moonlight-build/Moonlight-unsigned.ipa`, and install. The first time only, on the Duo: Settings, General, VPN & Device Management, tap the Apple ID and choose **Trust**.

### Going remote: SideStore on the phone

SideStore lets you install new builds and refresh them from the Duo itself, with no cable or PC.

1. Once, from Arch: use Impactor’s option to install SideStore. It also places the pairing file SideStore needs.
2. Finish SideStore’s own setup on the phone, following its guide at sidestore.io. It includes a small on-device VPN app SideStore uses to talk to the phone.
3. For each new build, on the Duo: open the build run on GitHub in Safari, download the Moonlight-unsigned-ipa artifact, open the zip in Files, then share the .ipa to SideStore.

### Limits with a free Apple ID

- Apps stop opening after 7 days. Refresh in SideStore (it can do this in the background) or reinstall with Impactor; your Moonlight pairing and settings are kept if you don’t delete the app.
- At most 3 sideloaded apps at once; SideStore counts as one.
- A paid Apple Developer account ($99 a year) makes installs last a year. Not needed for the MVP.

### If something fails

- `idevice_id -l` prints nothing: replug, unlock, tap Trust; check `systemctl status usbmuxd`.
- “Untrusted developer” on launch: the Trust step in VPN & Device Management above.
- App won’t open at all: Developer Mode is off, or the 7 days ran out.
- Checksum fails: delete `~/moonlight-build` and download again; never install a file that fails the check.

## Risks and open questions

The build pipeline is proven: stock Moonlight built as an unsigned .ipa on the xcode-27 runner (Xcode 27.1) on Dec 17. The remaining risks are in the app changes.

| Risk | Fallback |
| --- | --- |
| Runner image moves to a newer Xcode that breaks the build | The workflow checks for 27.1 or newer; if a newer default breaks, pin Xcode 27.1 with xcode-select |
| Hinge API is SwiftUI-first, Moonlight is UIKit | Host a tiny SwiftUI view in a UIHostingController just to read the pose, or use the UIKit scene geometry callback |
| Video layer doesn’t follow the resized view | Re-run the layer sizing in VideoDecoderRenderer on layout change; never recreate the decoder |
| Keyboard covers the strip in some orientations | Pin the strip to the keyboard’s top edge with the keyboard layout guide |
| Free Apple ID builds expire after 7 days | SideStore refreshes on the phone; or a paid developer account (1 year) |

Open questions:

- Does Moonlight’s stock layout already look right on the Duo’s flat inner screen, or does it need the iOS 27.1 SDK rebuild alone?
- Should hide-stats and the last layout be remembered between sessions? Not in the MVP.

After the MVP: board B (minimal, bigger buttons), board C (touchpad mode for desktop use), haptics, and button remapping.
