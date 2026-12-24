# Mac sound on the phone

Status: ready-for-agent
Blocked by: 02

The helper captures the system sound with a Core Audio process tap, with the speakers muted while it captures, and sends it to the phone, which plays it. Start with PCM; use a compressed codec if Tailscale needs it. The setup guide asks for the audio capture permission. Talk from the phone to a voice module must still work in the same session.

Done when the voice answer of Skydive is heard on the phone, the Mac speakers are silent in the session and sound again after it, and sound and picture are not far apart.
