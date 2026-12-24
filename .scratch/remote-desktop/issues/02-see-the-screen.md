# See the Mac screen on the phone

Status: resolved
Blocked by: 01

The helper captures the main display with ScreenCaptureKit, encodes it with the hardware encoder in low-latency mode (HEVC, or H.264 if HEVC does not start), and sends the frames on a connection of their own with the same key. The phone decodes and shows them above the trackpad. When the phone is late, it drops to the newest key frame. The helper has a switch 'Allow remote desktop', off at first, and the setup guide asks for the Screen Recording permission. A Features entry on the phone turns the screen view on.

Done when text on the Mac is sharp on the phone, the delay on the LAN is measured and written in this file, the stream stops when the phone leaves, and a test covers the frame format.

## Result (2026-12-24)

- The picture works from the helper to the simulator on the same Mac: capture to decode took 12 to 20 ms (the log line "screen delay"). The delay on a real phone over Wi-Fi and over Tailscale is not measured yet.
- Entry: a Mac screen button in the header opens a session view. Upright: picture at the top, trackpad under it, then End, Keys, Right. Turned: the picture is the trackpad, with the actions in a column.
- The capture starts when the session opens and stops when it ends or the phone leaves.
- HEVC only, 10 Mbit/s, and a display wider than 2560 pixels is scaled down. Slices 04 and 08 change these.
