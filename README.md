<div align="center">

<img src="assets/brand/logo-lockup-dark-bg.png" alt="Dynamac" width="600">

**Dynamic Island for your Mac.**
The notch stops being dead space and becomes the quietest, fastest place on your screen.

![macOS 14+](https://img.shields.io/badge/macOS-14%2B-black?logo=apple)
![Swift](https://img.shields.io/badge/Swift-SwiftUI-F05138?logo=swift&logoColor=white)
![Status](https://img.shields.io/badge/status-in%20progress-orange)

</div>

---

## Why

iPhone turned a camera cutout into the most useful pixels on the phone. Mac got the same cutout and nothing else: a black blob you work around.

Dynamac fills that gap. It lives at the top-centre of the screen, stays a small pill until you need it, and grows into a live surface for whatever is happening right now: the song playing, the timer running, the file you are carrying between apps.

It also works on Macs with no notch: the pill simply floats under the menu bar.

## What it does

| | |
|---|---|
| **Now Playing** | Cover art, title, a scrubber and controls for Music and Spotify. A tiny waveform in the collapsed pill while it plays. |
| **Timers & focus** | Start a countdown from the island and watch it tick in the pill, without opening anything. |
| **Calendar glance** | Your next event and how long until it starts. |
| **File shelf** | Drag a file onto the island, switch apps, drop it where you need it. |
| **System HUD** | Volume, brightness and charging appear in the island instead of the big grey square. |
| **Quiet by design** | Hover or click to open, move away to close. No dock icon, no windows, no account. |

## Install

> Dynamac is in progress, the first build is not out yet.

When it is released:

1. Download `Dynamac.dmg` from [Releases](../../releases).
2. Drag **Dynamac** into **Applications**.
3. First launch: right-click the app, choose **Open** (the build is not notarised yet).
4. Optional: turn on *Launch at login* from the menu bar icon.

## How it is built

- Native **Swift + SwiftUI**, with a borderless `NSPanel` pinned over the notch area.
- Now Playing through the system media-remote bridge and Music/Spotify notifications.
- Calendar through **EventKit**, shelf through drag and drop on the panel.
- Menu bar only (`LSUIElement`), around 20 MB of RAM when idle.

See [docs/PLAN.md](docs/PLAN.md) for the states, scope and build plan.

## Roadmap

- [ ] Island window: collapsed pill, expanded card, hover and click animations
- [ ] Now Playing
- [ ] Timer
- [ ] Calendar glance
- [ ] File shelf
- [ ] System HUD
- [ ] Signed, notarised `.dmg` and `brew install --cask`

## Author

Made by [Phat Nguyen](https://github.com/nguyen-duong-tien-phat).
