# PocketDisplayJoe

<p align="center">
  <img src="screenshots/icon.png" alt="PocketDisplayJoe Logo" width="128" height="128"/>
</p>

<h3 align="center">PocketDisplayJoe</h3>

<p align="center">
  <b>Use your iPhone or iPad as a second display for your Mac, or to control it remotely over Tailscale. Native Swift &amp; SwiftUI.</b>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/macOS-14.0%2B-brightgreen?style=flat-square&logo=apple" alt="macOS 14+">
  <img src="https://img.shields.io/badge/iOS-17.0%2B-brightgreen?style=flat-square&logo=apple" alt="iOS 17+">
  <img src="https://img.shields.io/badge/SwiftUI-Native-orange?style=flat-square&logo=swift" alt="Built with SwiftUI">
  <img src="https://img.shields.io/badge/Dependencies-None-success?style=flat-square" alt="No dependencies">
  <img src="https://img.shields.io/badge/License-MIT-blue?style=flat-square" alt="MIT License">
  <a href="https://github.com/joemockdao/PocketDisplayJoe/stargazers">
    <img src="https://img.shields.io/github/stars/joemockdao/PocketDisplayJoe?style=flat-square&color=yellow&label=Stars" alt="GitHub Stars">
  </a>
</p>

---

PocketDisplayJoe has two modes, chosen on the iPhone or iPad:

- **Second display** – an extra monitor for your MacBook or Mac mini, over USB or Wi-Fi.
- **Remote control** – see and use the Mac's main screen with touch, mouse and keyboard, at home or anywhere through [Tailscale](https://tailscale.com).

You always need a Mac: it is the computer whose screen you extend or control.

**Contents:** [Features](#-key-features) · [Requirements](#️-requirements) · [Install](#-install) · [How to use](#-how-to-use) · [Troubleshooting](#-troubleshooting) · [How it works](#️-how-it-works) · [Limitations](#️-limitations)

<p align="center">
  <img src="screenshots/iphone-home.png" alt="Choosing the mode on the iPhone" width="560">
  <img src="screenshots/mac-panel.png" alt="PocketDisplayJoe menu bar panel on the Mac" width="220">
</p>

## 🚀 Key Features

- **Real second display** – a virtual monitor sized to your device's screen (HiDPI, 60 fps), so you can drag windows onto it.
- **Hardware video pipeline** – ScreenCaptureKit → VideoToolbox (HEVC, with automatic H.264 fallback) → hardware decoding on the device.
- **Remote control** – full screen in your device's own resolution, trackpad or direct touch, zoom, on-screen and hardware keyboard, shortcuts, automatic reconnection, and a bitrate that adapts to slow networks. Off by default.
- **USB or Wi-Fi** – the cable needs no setup; Wi-Fi is encrypted (TLS with a pre-shared key) and works only with devices you paired.
- **Private by design** – no accounts, no cloud, no analytics. Everything stays between your two devices.
- **Native and small** – Swift/SwiftUI only, no third-party dependencies (~4,200 lines).
- Menu bar app on the Mac with one-click **Disconnect / Reconnect**, launch at login, and a UI in English, Italian, French, Spanish and German.

> PocketDisplayJoe is a personal project, shared as-is. It uses a **private macOS API** (see *Limitations* below), so it is meant to be built from source and is not distributed through the App Store.

## 🛠️ Requirements

| | |
|---|---|
| Mac | macOS 14 or later (developed on macOS 27 with Xcode 27.1, Apple Silicon) |
| iPhone / iPad | iOS / iPadOS 17 or later (iPhone landscape only) |
| Build tools | Xcode, [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`) |
| Signing | A free Apple ID is enough (Xcode → Settings → Accounts) |

## 📦 Install

There is no ready-made download: you build the two apps with Xcode, once.

**1. Get the project**

```sh
brew install xcodegen
git clone https://github.com/joemockdao/PocketDisplayJoe.git
cd PocketDisplayJoe
cp Config/Local.xcconfig.example Config/Local.xcconfig
open -e Config/Local.xcconfig
```

**2. Fill in `Local.xcconfig`** (it is git-ignored, so it stays on your Mac):

- `DEVELOPMENT_TEAM`: your Apple Team ID.
- `BUNDLE_ID_PREFIX`: any unique identifier, for example `com.yourname.pocketdisplay`.

**3. Open the project**

```sh
xcodegen generate
open PocketDisplayJoe.xcodeproj
```

**4. Install the Mac app.** Choose the **PocketDisplayJoeMac** scheme and press Run. The app has no window: look for its icon in the **menu bar**. Click it and grant the two permissions it asks for, then press **Reopen**:

- **Screen Recording**, to capture the screen it sends. It takes effect only after the app is reopened.
- **Accessibility**, to turn your touches and keys into mouse and keyboard input.

**5. Install the iPhone or iPad app.**

- Connect the device with a data cable, unlock it and tap *Trust*.
- Turn on **Developer Mode** on the device (Settings → Privacy & Security), which restarts it.
- Choose the **PocketDisplayJoePhone** scheme, select your device and press Run.
- If iOS blocks the app, trust your certificate in Settings → General → VPN & Device Management.

With a free Apple ID the app stops opening after 7 days: run it again from Xcode. Always update both apps together, because different versions may not understand each other.

## 📖 How to Use

### Pair once, with the cable

Open PocketDisplayJoe on both the Mac and the device, and connect them with a data cable. The Mac hands over a secret key that both keep in the Keychain. From then on the cable is optional. Allow the *Local Network* permission when asked.

Pair each device you want to use. The Mac panel lists them, and **Forget** removes one.

**Android devices:** the Mac app also works with the Android version of PocketDisplayJoe, a separate project. Its cable goes through `adb`, so turn on *USB debugging* on the device and keep adb running on the Mac (`adb start-server`, or open Android Studio).

### 🖥️ Second display

1. On the device choose **Second display**.
2. Connect the cable, or just stay on the same Wi-Fi network once paired. The Mac connects by itself.
3. A new display appears. Move the pointer past the edge of the Mac's screen to reach it, and drag windows onto it. Arrange it in *System Settings → Displays*.

One finger clicks and drags, two fingers scroll, a two-finger tap right-clicks. To stop, use **Disconnect** in the Mac panel.

### 🖱️ Remote control

**Set it up once:**

1. In the Mac panel turn on **Remote control**.
2. On the device choose **Remote control** and connect the cable until the name of your Mac appears.
3. To connect away from home, install [Tailscale](https://tailscale.com) on the Mac and on the device, with the same account, and keep it on. On the same local network it is not needed.

**Every time:** open the app, tap **Connect**. No cable needed. The Mac must be on, awake and logged in. If its address changes, edit it from the **⋯** menu.

**Gestures**

| Action | Trackpad mode (default on iPhone) | Direct touch (default on iPad) |
|---|---|---|
| Move the pointer | Slide one finger | – |
| Click | Tap anywhere: it clicks where the pointer is | Tap the spot |
| Drag | Hold until it vibrates, then slide | Slide one finger |
| Right-click | Tap with two fingers | Tap with two fingers |
| Scroll | Slide two fingers | Slide two fingers |
| Zoom, up to 5× | Pinch | Pinch |

**The bar** at the bottom has, from left to right: disconnect, options, the keys a device lacks (⌘, esc, tab, arrows…), the keyboard, and an arrow that collapses the bar to give the Mac the whole screen. On iPad it starts collapsed: tap the small arrow at the bottom left to open it.

For a shortcut such as ⌘C, tap **⌘** and then the letter.

**The options menu** chooses the pointer mode and what you see:

- **Fill this device** (default on iPad): the Mac temporarily uses a Retina desktop with your device's exact size, so there are no black bands and text is sharp. The Mac's own monitors show the same desktop until you disconnect, and some windows may end up moved or resized.
- **Same as the Mac** (default on iPhone): you see the Mac's screen as it is.

One device at a time controls the Mac: a new connection replaces the previous one. To block access, turn off **Remote control** in the Mac panel.

## ⚙️ How It Works

```
Mac                                                         iPhone
CGVirtualDisplay ─▶ ScreenCaptureKit ─▶ VideoToolbox ──▶ AVSampleBufferDisplayLayer
 (virtual monitor)       (NV12)        (HEVC / H.264)      (hardware decoding)
        ▲                                   │ framed TCP: USB (usbmuxd) or Wi-Fi (Bonjour + TLS-PSK)
        └──── mouse events (CGEvent) ◀──────┴──────────────────────── touches
```

- **Transport:** the iPhone listens, the Mac connects. Over USB the Mac talks to `usbmuxd` (the same service Xcode uses) which forwards to a loopback-only port on the iPhone. For Android devices the local `adb` server does the same job. Over Wi-Fi the iPhone advertises `_pocketdisplay._tcp` and accepts only TLS 1.2 connections authenticated with the pre-shared key.
- **Remote control:** the direction is reversed: the Mac listens on TCP port 9001 (IPv4) only while the switch is on and at least one device is paired, and accepts only TLS connections authenticated with a paired key. It streams the main display, or a virtual one sized to the device and mirrored by the Mac's monitors, and is the only mode that accepts keyboard input.
- **Adaptive bitrate:** the device acknowledges every frame; when acknowledgements lag, the Mac skips frames and lowers the bitrate, then raises it again.
- **Sharp when still:** when the picture stops changing, the last frame is re-encoded a few times so that text becomes sharp again.
- **Local pointer:** in remote control the device draws the Mac's pointer itself, so it does not wait for the video.
- **Pairing:** the key travels only through the cable and is accepted by the iPhone only when it arrives over the cable.
- **Low latency:** no B-frames, frames are dropped *before* encoding when the link is congested, and the Wi-Fi path adds a small 50 ms playout buffer driven by capture timestamps to absorb radio jitter (the cable path has none).
- **Wire protocol:** length-prefixed binary messages (`Shared/Wire.swift`).

## 🗂️ Project Layout

| Path | Contents |
|---|---|
| `Shared/` | Wire protocol, `Link` (network framing, TLS-PSK), pairing/Keychain, shared SwiftUI components, localization catalog |
| `Mac/` | Virtual display, capture, encoder, usbmuxd and adb clients, Bonjour, input injection, menu bar UI |
| `Phone/` | iPhone and iPad app: second-display listeners, remote-control client, video player, touch and keyboard, UI |
| `Tests/` | Swift Testing: protocol, pairing, TLS dialing, bitrate, keyboard, localization completeness |
| `UITests/` | XCUITest on iPhone/iPad simulators, against a fake Mac |
| `Tools/` | `fakephone` and `fakeremote` (fake devices for end-to-end tests of the two modes), `icongen` (regenerates the app icons) |
| `Config/` | Build settings; `Local.xcconfig` holds your personal values |

Run the tests with `xcodebuild -project PocketDisplayJoe.xcodeproj -scheme PocketDisplayJoeMac -destination 'platform=macOS' test`. Code comments are in Italian.

## ✅ Tested With

- **1.0:** MacBook Pro (Apple Silicon), macOS 27.0, with iPhone 11 over USB and Wi-Fi
- **Remote control:** Mac mini (Apple Silicon), with iPhone 17 Pro Max over Tailscale and iPad Pro 12.9" (4th generation) on the local network

Not tested: remote control over a cellular network, hardware mouse and keyboard on real devices, Intel Macs (the H.264 fallback has only been exercised by forcing it).

## ⚠️ Limitations

- **Private API.** The virtual display uses `CGVirtualDisplay`, an undocumented CoreGraphics API. It works today but a macOS update may break it, and it makes the Mac app unsuitable for the App Store.
- The Mac app is not sandboxed (needed for input injection and `usbmuxd`).
- The first Wi-Fi pairing requires the cable; there is no QR/code pairing.
- Wi-Fi uses TLS 1.2 with a pre-shared key: authenticated and encrypted, but without forward secrecy. The USB channel is not encrypted (it is point-to-point).
- Remote control shows one display only, without audio or clipboard sharing. It cannot wake a sleeping Mac or reach the login window.
- With little bandwidth, text can look soft while it scrolls and becomes sharp when it stops.
- The iPhone app must stay in the foreground; iOS suspends it when the screen locks.
- In second-display mode Wi-Fi adds ~50 ms of latency compared to the cable. Dark theme only; landscape only on iPhone.

## 🩺 Troubleshooting

- **"Update the iPhone app"** in the Mac panel: the iPhone runs a different version of PocketDisplayJoe; install the latest build on both.
- **Permission granted but the Mac still asks for it, or nothing appears:** Screen Recording works only after reopening the app. Press **Reopen** in the panel, or quit and open it again.
- **The Mac's name does not appear on the device:** use a data cable plugged straight into the Mac rather than a hub, keep the device unlocked with the app open, and unplug and reconnect it once.
- **Remote control does not connect:** check that the Mac is awake, that **Remote control** is on in its panel, and that Tailscale is connected on both.
- **No Wi-Fi connection:** both devices need the Local Network permission and the same network; guest/isolated Wi-Fi networks block device discovery. Re-connect the cable once to repair the pairing.

## 📬 Feedback & Support

Found a bug or have an idea? [Open an issue](https://github.com/joemockdao/PocketDisplayJoe/issues).

### Other Apps by the Developer
Check out my other projects on the App Store and beyond:
* 🛌 [SleepRec](https://apps.apple.com/it/app/sleeprec/id1528754113) ([Google Play](https://play.google.com/store/apps/details?id=it.joe.sleeprec)) — Night-time audio analysis and sleep statistics.
* 📝 [JoeNote](https://apps.apple.com/it/app/joenote/id6738133424) ([Google Play](https://play.google.com/store/apps/details?id=it.note.joeNote)) — Notes, checklists and reminders.
* 📸 [ScreenShotJoe](https://github.com/joemockdao/ScreenShotJoe) — Store screenshots with mockups in 12 languages.
* 🎬 [Klipzen](https://github.com/joemockdao/Klipzen) — macOS video editing app.
* 🧹 [CleanMacJoe](https://github.com/joemockdao/CleanMacJoe) — macOS disk cleaner & app uninstaller.
* 🔗 [Linktree](https://linktr.ee/joemockdevmobile) — All my projects in one place.

## 📄 License

[MIT](LICENSE) © 2026 Giovanni Trenta
