# Reach the Mac over Tailscale, selected by itself

Status: ready-for-agent
Blocked by: none

The helper reads its own Tailscale address (the interface address in 100.64.0.0/10) and sends it to the phone in the hello message. The phone stores it with the pairing. To connect, the phone starts the Bonjour search as today and, a moment later, also tries the stored Tailscale address; the first connection that finishes the handshake wins. It tries again when the network of the phone changes. The header shows which path is in use. Bonjour does not work over Tailscale, so the stored address is the only way from outside.

Done when the remote of today works with the phone on mobile data and Tailscale on, the phone at home still uses the LAN, a change from Wi-Fi to mobile data connects again with no action, and a test covers the selection of the Tailscale address from a list of interface addresses.
