# Layouts for the Duo

Status: ready-for-agent
Blocked by: 02

Laptop posture (half open, the fold level): the Mac screen fills the top half, and the bottom half has the trackpad, the scroll strip and a row of keys, with nothing across the fold. Flat open: the screen takes most of the display, the controls are a band in reach of the thumbs. Folded: the screen is above the remote, with pinch and pan to zoom. Use the app-resizability skill for the posture and hinge API of iOS 27.

Done when the three layouts are checked on the Duo simulator in the three postures and on the owner's phone, and no control is on the fold.

## iPhone Duo facts

Measured in the simulator on iOS 27.3, 2026-12-24 (a print of the size and safe areas of the root view):

| Posture | Screen (points, 3x) | Safe area |
|---|---|---|
| Folded, cover screen | 466 x 678 | right 84, bottom 34 |
| Open, level | 951 x 669 | right 84, bottom 34 |
| Open, upright (laptop posture when half open) | 669 x 951 | top 82, bottom 34 |

- The cover screen has the camera at the top of the column on the right, with the time and Wi-Fi under it. The inner screen has no cutout: its camera is under the display.
- Half open did not change the safe areas. The fold is at the middle of the inner screen, and the app must keep controls off it.
- The cover screen has small corners on the hinge side (8) and large ones on the other side (59).

From Apple's guidance (Human Interface Guidelines "Designing for iPhone Duo" and the tech talks; API names read from summaries, so check each in Xcode before use):

- Half open like a laptop: the top part is for content seen at a distance, the bottom part for controls. Keep buttons and important content off the fold.
- The fold area comes from `reservedRegions(kind: .division)` on the geometry proxy; `.occlusion` gives the cameras. Hinge state comes from `.onHingeChange`. There is no single posture value.
- `ArrangementView` (iOS 27.1) splits a view into the two halves.
- Controls stay in the safe area. A picture may go under the status column if it does not collide with the camera or the status items.
- In the side column, give each item a symbol and a title, not text only.
- Open and close arrive as size changes, not as a new scene. The inner screen ignores the supported orientations of the app.

The approved boards are on the "Remote desktop" page of the design canvas (link in the session, not in the repo).

## Status bar hidden (measured 2026-12-24)

With `.statusBarHidden()` the time and Wi-Fi go away in every posture. Safe areas then: inner screen level 951 x 635 with no column at all; cover screen still keeps the column of 84 (the camera is there); inner screen upright still keeps 82 at the top. The Mac screen view hides the status bar and puts its buttons at the bottom of the column.

## Zoom of the picture (2026-12-24)

Where the picture is apart from the trackpad (upright postures), `ScreenView` is a scroll view: pinch zooms to 5 times, one finger moves a zoomed picture, a double tap zooms 2.5 times to the place of the tap and back. A new size (fold, turn) starts without zoom. The zoom is on the phone only. Checked in the simulator: double tap zooms and the picture stays sharp. Not built: zoom where the picture is the trackpad (turned postures); a two-finger double tap there is the smart zoom of the Mac.
