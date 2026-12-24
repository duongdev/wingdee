# Helper for Windows

Status: needs-triage
Blocked by: 14

The helper for a Windows PC. Needs a spec.

Open questions:
- One shared core for all desktop helpers (Rust or another language) or a native helper for each system. The Mac helper is Swift and stays.
- The protocol as a written document with test vectors, so a second implementation can be checked. Today it lives in WingdeeKit only.
- Input injection, a virtual microphone and discovery on Windows.
- Which voice tools exist there.
