# Contributing

Thank you for your help. Wingdee is a small project, so the rules are short.

## Before you start

- For a bug, open an issue with the steps, what you expected, and the debug log (phone: Settings > Debug log > Copy; Mac: Settings > Copy debug log). The log has no key and no typed text.
- For a new feature, open an issue first. This prevents work on something that will not be merged.
- For a security problem, do not open a public issue. See "Security" in the README.

## Build and test

See "Build from source" in the README. Before you open a pull request:

```bash
cd WingdeeKit && swift test
```

Also build the `WingdeeHelper` and `Wingdee` schemes. There are no UI tests, so say in the pull request what you tried by hand, and on which devices.

## Code style

- Match the code around your change. Make the smallest change that solves the problem.
- Comment only the reason that the code cannot show. Do not write comments that repeat the code.
- A known limit gets a comment in this form: `// shortcut: <the limit>, <when to upgrade>`.
- Text in the apps uses simple English and sentence case.
- Run `xcodegen generate` after you add a file or change `project.yml`. Do not commit `Wingdee.xcodeproj`.

## Commits and pull requests

- Commit titles use the semantic style, lowercase, with no body: `fix(helper): keep the phone input during a conversation`.
- One topic for each pull request.
- A change to the wire format (`WingdeeKit/Sources/WingdeeKit/Wire.swift`) needs a round-trip test, and the phone app and the helper must change together.

## Voice modules

A new voice tool usually needs no code. Add it in the helper Settings as a module (a URL or a key sequence for start, stop and cancel). If it works well, open a pull request that adds it to `VoiceModule.defaults` in `Helper/Voice.swift`.
