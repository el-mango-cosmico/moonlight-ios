# Duo notes

## Plan for the layout switch (written before step 4)

- `DuoPoseObserver` is an invisible view filling the stream screen. It reports tabletop when
  the hinge status is `.partiallyOpen` and an active `.division` reserved region is wider than
  it is tall. It gives the fold frame in the screen's coordinates.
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
