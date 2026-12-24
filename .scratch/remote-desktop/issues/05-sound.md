# Mac sound on the phone

Status: needs-triage
Blocked by: 02

The helper captures the system sound with a Core Audio process tap, with the speakers muted while it captures, and sends it to the phone, which plays it. Start with PCM; use a compressed codec if Tailscale needs it. The setup guide asks for the audio capture permission. Talk from the phone to a voice module must still work in the same session.

Done when the voice answer of Skydive is heard on the phone, the Mac speakers are silent in the session and sound again after it, and sound and picture are not far apart.

## Result

Built. Helper: `Helper/Sound.swift`, a global process tap that leaves out the helper itself (the voice of the phone goes through the helper), speakers muted while tapped. Stereo Int16 at the rate of the tap, as `SoundPacket` on the picture stream (first byte 2). Only for a phone that sent `screenSound(true)`. Silence is not sent. No sound goes out while the phone is behind on pictures. Phone: `App/SoundPlayer.swift`, an audio engine with a quarter-second limit on the queue; it waits while the microphone of the phone is in use.

Found: the first start of the tap waits for the answer to the permission prompt and hung the helper in a session. The tap now runs on its own queue, and the helper asks for the permission one time at its start, outside a session.

Not tested: any sound end to end (the permission prompt needs the owner), that the speakers are silent, the delay to the picture, talk and sound in one session, Tailscale (1.5 Mbit/s, not compressed).
