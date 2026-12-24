<p align="center">
  <img src="docs/images/icon.png" width="128" height="128" alt="Wingdee icon">
</p>

<h1 align="center">Wingdee</h1>

<p align="center">Control a Mac from the sofa with an iPhone: trackpad, air pointer, keyboard and voice. Talk to Wispr Flow, ChatGPT or Mac dictation from the phone microphone.</p>

<p align="center">
  <img src="docs/images/remote.png" width="200" alt="The remote on a folded iPhone Duo: quick keys, trackpad, scroll strip with the talk button and two keys, and the point button">
  <img src="docs/images/keyboard.png" width="200" alt="The keyboard view with arrow and modifier keys">
  <img src="docs/images/edit.png" width="200" alt="The edit mode: buttons with remove badges, places to add a button or a new line, and the trackpad resize handle">
  <img src="docs/images/settings.png" width="200" alt="The settings: the paired Mac, features, and pages for the remote and the Mac screen">
</p>
<p align="center">
  <img src="docs/images/unfolded.png" width="548" alt="The remote on an unfolded iPhone Duo: keyboard view on the left, trackpad on the right">
</p>

Wingdee is for a Mac that is too far away to touch, for example a MacBook that shows its screen on a TV. It has two parts: an iPhone app, and a small menu bar app on the Mac (the helper). They talk directly on your Wi-Fi. There is no account and no server.

> **Status:** early (0.1). It is in daily use by the author, but there is no signed release yet. You build it from source.

## Features

- **Trackpad.** Move, tap to click, two-finger tap for right click, tap then move to drag, two-finger scroll and pinch to zoom as real trackpad gestures, a full screen mode, a two-finger swipe from the right edge for Notification Centre, and three-finger swipes for Mission Control and Spaces.
- **Air pointer.** Hold a button and turn your wrist to move the cursor, like a presentation remote. A stabilizer removes hand shake. Slide your thumb up on the button to lock the pointer on, and tap the button to stop. While it is locked, a tap on the trackpad is a click, and a phone that lies flat does not move the cursor.
- **Scroll strip.** A tall strip for the thumb, with momentum that stops the moment you touch it again.
- **Keyboard.** Text goes to the Mac as you type, with any iPhone keyboard or language. Arrow, modifier and quick keys repeat while held. Text is typed past an input method on the Mac (Vietnamese Telex, Pinyin), so it arrives as you wrote it.
- **Voice modules.** Hold a button to talk to a voice tool on the Mac. The phone microphone becomes the Mac microphone, so you do not need to be near the Mac. Modules are data, not code: each one is a name plus a URL or key sequence for start, stop and cancel. Wispr Flow and Skydive are included, and you can add others such as Spokenly or superwhisper.
- **Dictation.** A built-in voice module that needs nothing on the Mac: the iPhone turns your speech into text and types it on the Mac as you talk. The language is a setting in the app. Recognition stays on the iPhone when the language allows it; for other languages iOS sends the audio to Apple.
- **One-hand layout.** All main controls sit in reach of the right thumb. The layout changes for a folded and an unfolded iPhone Duo.
- **Your own buttons.** An edit mode on the remote, like the Home Screen: drag buttons between four places (above and below the trackpad, above and below the scroll strip), add or remove keys, shortcuts (copy, paste, undo, zoom in and out, and more), media and volume buttons, and system buttons (lock, display off, Mission Control, screenshot), make a button wide, move the talk button, and drag the trackpad edge to change its height. The rows above and below the trackpad can have more lines: drag a button to the line you want. The keyboard view has the same edit mode for its keys. A setting puts the keyboard view at the bottom, in reach of the left thumb on an unfolded iPhone Duo.
- **Raise to talk.** Bring the top of the iPhone to your mouth to talk, and move it away to stop. It uses the proximity sensor, so the screen is off while you talk. Start and stop each have their own haptic pattern, and talk stops by itself after 10 seconds with no voice. This is a setting, off by default.
- **Push to send.** After a talk, push the iPhone away and stop it suddenly to press Return on the Mac. A 2-second countdown covers the screen first, and a tap anywhere cancels. You teach the app your own gesture with six samples: it learns how strong, how fast and in which direction you push, so a move the other way does nothing. You set how long after a talk the gesture works, or no limit. This is a setting, off by default.
- **Screen stays on.** The iPhone does not lock by itself while the remote is open. This is a setting.
- **Mac screen (experimental).** See and use the Mac desktop on the iPhone, at home or away over Tailscale. The Mac makes a screen with the shape of the iPhone, so the picture has no bars, and it follows a fold or a turn of an iPhone Duo. Double tap the picture to zoom. The sound of the Mac plays on the iPhone. The quality goes down by itself on a slow connection, and a setting allows up to 120 frames each second on a good one. For privacy, the displays of the Mac are dark and its keyboard and trackpad do nothing in a session, and the Mac locks when the session ends. The iPhone can unlock the Mac after Face ID.
- **Cast button (experimental).** Starts or stops screen mirroring to an Apple TV that you select in the helper.
- **Control Center button.** Opens the remote from Control Center or the Lock Screen.
- **Low latency.** Pointer and scroll data use encrypted datagrams. The header shows the round-trip time, usually 1 to 5 ms on a good Wi-Fi.

## Requirements

| | Minimum |
|---|---|
| iPhone | iOS 27 |
| Mac | macOS 15 |
| To build | Xcode 27, [XcodeGen](https://github.com/yonaskolb/XcodeGen), an Apple developer team (a free one is enough for your own devices) |
| Network | Both devices on the same Wi-Fi. Bonjour must not be blocked. |

## Build from source

```bash
git clone https://github.com/duongdev/wingdee.git
```

```bash
cd wingdee && cp Local.xcconfig.example Local.xcconfig
```

Set your team ID and a bundle prefix that you own in `Local.xcconfig`. Then generate the Xcode project:

```bash
brew install xcodegen && xcodegen generate
```

Open `Wingdee.xcodeproj`. Run the `WingdeeHelper` scheme on the Mac and the `Wingdee` scheme on the iPhone. For daily use, build the helper in the Release configuration and copy `Wingdee Helper.app` to `/Applications`, because macOS ties the Accessibility permission to the app's path and signature.

## Set up

The helper opens a setup guide at first start. It has five steps, and it updates as you go.

<p align="center">
  <img src="docs/images/helper-setup.png" width="420" alt="The setup guide of the Mac helper with its five steps">
</p>

1. **Accessibility.** Allow Wingdee Helper in System Settings > Privacy & Security > Accessibility. The helper needs this to move the cursor and press keys.
2. **Local Network.** Allow it on the Mac and on the iPhone when the system asks.
3. **Pair.** Open the iPhone app and scan the QR code that the helper shows. Check that both devices show the same six-character code.
4. **Voice (optional).** Click "Install voice driver". This downloads [BlackHole 2ch](https://github.com/ExistentialAudio/BlackHole), checks its hash and signature, and installs it with one admin password prompt. No restart is necessary.
5. **Cast (optional).** Type the exact name of your Apple TV.

If you use a voice tool that has its own microphone setting (Wispr Flow or Spokenly, for example), set it to the system default input. A tool that is fixed to the MacBook microphone does not hear the phone.

## How it works

```
iPhone app                                   Wingdee Helper (Mac menu bar)
----------                                   -----------------------------
touches, motion, text, microphone            CGEvent: cursor, clicks, scroll, keys
        |                                    audio engine -> BlackHole -> Mac input
        |   TCP, TLS 1.2 PSK    commands, text, state        ^
        +---------------------------------------------------+
        |   UDP, DTLS 1.2 PSK   move, scroll, ping, audio    |
        +---------------------------------------------------+
            found with Bonjour (_wingdee._tcp)
```

- The helper advertises itself with Bonjour. The phone connects to it by name, so no IP address is necessary.
- Commands that must arrive (clicks, keys, text, module start and stop) use the TCP channel. Data that is only useful when fresh (pointer movement, scroll, ping, audio) uses datagrams.
- Voice: the phone records 16 kHz mono audio and sends it in datagrams. The helper plays it into the BlackHole virtual device, through an audio queue that is bound to that device so the voice cannot come out of the Mac speakers. It makes BlackHole the Mac's default input only while you talk, then puts the old input back.
- Dictation does not use that path: the phone recognizes the speech and sends text.
- Up to four paired devices can be connected at one time.

### Voice modules

A module has three actions: on start, on stop, and cancel. Each action is empty, a URL (`spokenly://start`), or a key sequence (`ctrl+space`, `esc esc`). A module can be "hold to talk" or "tap to start and stop", and it can use the phone microphone or not. The Wispr Flow module presses the hands-free shortcut of Wispr Flow (`ctrl+opt+space`) to start and to stop: set the same shortcut in Wispr Flow, or change the module. Edit modules in the Voice tab of the helper Settings. The phone gets the list from the helper.

<p align="center">
  <img src="docs/images/helper-settings.png" width="420" alt="The Voice tab of the helper Settings: the voice driver status and the voice modules">
</p>

## Security

- Pairing makes a random 32-byte key on the Mac. The QR code carries it to the phone. Both sides keep it in the Keychain.
- Both channels use that key as a pre-shared key (cipher suite `TLS_ECDHE_PSK_WITH_CHACHA20_POLY1305_SHA256`), so traffic is encrypted and has forward secrecy. A device without the key cannot complete the handshake.
- The six-character check code lets you confirm that the phone has the key of the Mac in front of you.
- "New key (unpairs all phones)" in the helper pairing window makes a new key and disconnects every paired device.
- Anyone who has the key and is on your Wi-Fi can control the Mac. Do not share the QR code or a screenshot of it.
- The helper is not sandboxed. It needs Accessibility to do its job, and the voice driver install runs one command as administrator.

To report a security problem, use GitHub's private vulnerability reporting on this repository ("Security" tab > "Report a vulnerability"). Please do not open a public issue.

## Project layout

| Path | Contents |
|---|---|
| `App/` | The iPhone app (SwiftUI) |
| `Control/`, `Shared/` | The Control Center button and its intent |
| `Helper/` | The Mac menu bar app: server, input, audio, voice modules, cast, setup guide |
| `WingdeeKit/` | Swift package used by both apps: wire format, channels, pairing, pointer filter. It has the tests. |
| `Icon/` | The app icon as an Icon Composer document |
| `project.yml` | XcodeGen project definition. `Wingdee.xcodeproj` is generated and not in git. |
| `.scratch/`, `docs/agents/` | The original spec and issue files, and notes for coding agents |

## Development

```bash
cd WingdeeKit && swift test
```

The tests cover the wire format, the pairing link, the typing delta, the dictation phrase buffer, the pointer filter, the push gesture detector, and a loopback TLS and DTLS connection. Gestures, haptics, the proximity sensor and audio have no automated tests. Check them on a real iPhone.

To read the log of both apps on the Mac:

```bash
/usr/bin/log stream --info --predicate 'subsystem == "dev.duong.wingdee"'
```

## Known limits

- No signed, notarized release. You must build the apps yourself.
- The Cast button drives the macOS Screen Mirroring menu through Accessibility. It can break when macOS changes that menu.
- Key codes use the ANSI (US) layout for shortcuts. Typed text is not affected.
- When one of several connected phones disconnects, the helper releases held buttons and ends an active talk for all phones.
- Dictation types a phrase when it is finished (at a pause), not word by word.
- Voice audio has no jitter buffer. On a weak Wi-Fi, lost or late packets are heard as cuts. The helper log shows the gaps of each talk.
- Raise to talk needs the top of the iPhone near your mouth, and iOS reports the sensor only in portrait. The distance is fixed by the sensor; an app cannot change it.
- Push to send learns the direction relative to the phone. Hold the phone the same way when you teach the gesture and when you use it.
- Mac screen: with the 120 frames setting on, the Mac sends up to 120 frames each second; it is not measured how many of them an iPhone shows. During a session the displays of the Mac show the picture of the session at brightness 0. A monitor that does not let the Mac set its brightness stays lit and shows the session. If the helper is killed in a session, the displays stay dark until the helper starts again or you press the brightness key. In a session the keyboard and trackpad of the Mac do nothing: hold Escape for 2 seconds at the Mac to end the session. The sound of the Mac plays on the iPhone and the Mac speakers are silent in a session; the Mac asks one time to allow audio capture. The sound stops while you talk to the Mac from the iPhone. The Mac locks when a session ends. The phone can unlock it with the Mac password, kept in the iPhone Keychain behind Face ID.
- English interface only.

## Contributing

Issues and pull requests are welcome. Read [CONTRIBUTING.md](CONTRIBUTING.md) first.

## Acknowledgements

- [BlackHole](https://github.com/ExistentialAudio/BlackHole) by Existential Audio is the virtual audio device for voice. It is GPL-3.0, so Wingdee does not include it. The helper downloads the official installer.
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) generates the Xcode project.

## License

[MIT](LICENSE)
