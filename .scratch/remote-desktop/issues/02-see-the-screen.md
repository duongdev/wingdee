# See the Mac screen on the phone

Status: ready-for-agent
Blocked by: 01

The helper captures the main display with ScreenCaptureKit, encodes it with the hardware encoder in low-latency mode (HEVC, or H.264 if HEVC does not start), and sends the frames on a connection of their own with the same key. The phone decodes and shows them above the trackpad. When the phone is late, it drops to the newest key frame. The helper has a switch 'Allow remote desktop', off at first, and the setup guide asks for the Screen Recording permission. A Features entry on the phone turns the screen view on.

Done when text on the Mac is sharp on the phone, the delay on the LAN is measured and written in this file, the stream stops when the phone leaves, and a test covers the frame format.
