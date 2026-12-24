# Quality on slow paths

Status: needs-triage
Blocked by: 02

On a Tailscale relay path the delay and the bit rate are worse. Lower the bit rate and the frame rate when frames arrive late, and show the delay. Decide the details after real use.

## Result (2026-12-24)

Built. The phone measures how late it shows each frame against the best of the session (`ScreenStream.lag`), sends it each second (`screenLag`), and shows "Slow connection, N ms late" on the picture from 300 ms. The helper feeds the lag and its own send backlog to `LinkRate` (WingdeeKit, with a test): four steps from 10 Mbit/s at 60 frames to 1 Mbit/s at 15 frames, down in 2 seconds, up after 8 good seconds, longer after a step up that failed. The sound is AAC at 128 kbit/s (`SoundEncoder`, `SoundDecoder`, with a round-trip test) in place of 1.5 Mbit/s PCM.

Tested with a fake lag of 500 ms (debug build only, `defaults write dev.duong.wingdee fakeLag 500`): three steps down in 6 seconds, the sign shows, steps up after the lag ended.

Not tested: a real slow network, Tailscale through a relay, the AAC sound by ear, the step sizes in real use.
