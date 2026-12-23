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

Dynamac fills that gap. It lives at the top-centre of the screen, stays a small dot until you need it, and grows into a live surface for whatever is happening right now: the song or video playing, or the files you are carrying between apps.

It also works on Macs with no notch: a small capsule sits in the middle of the menu bar.

## What it does

| | |
|---|---|
| **Playing** | Whatever audio or video is playing on your Mac: Safari, Chrome, Spotify, Music or any other app. Artwork, title, a scrubber and controls, and a tiny waveform in the Pill while it plays. |
| **Shelf** | Drag files onto the Island, switch apps, drag them out where you need them. Files are referenced, never moved, and the Shelf empties when you quit. |
| **Quiet by design** | Hover for the Pill, click for the Card, move away to close. No Dock icon, no account. |

Later: Timer, Calendar glance and System HUD (volume, brightness, charging).

## Install

> Dynamac is in progress, the first build is not out yet.

When it is released:

1. Download `Dynamac.dmg` from [Releases](../../releases).
2. Drag **Dynamac** into **Applications**.
3. First launch: the build is not notarised, so macOS blocks it once.
   - **macOS 15 and later:** open Dynamac, close the warning with **Done**, then go to **System Settings > Privacy & Security**, scroll down, click **Open Anyway** and confirm. The button only appears after a blocked launch, so if it is missing, open Dynamac again first.
   - **macOS 14:** right-click the app, choose **Open**, then **Open** again.
4. Optional: turn on *Launch at login* in **Settings**, from the menu bar icon.

## How it is built

- Native **Swift + SwiftUI**, no third-party dependencies, with a borderless `NSPanel` pinned to the top-centre of the main display.
- Playing through macOS's own now-playing data, so no permission is needed. This is a **private framework** (MediaRemote) that only answers Apple-signed processes, so a small helper library runs inside the system's `perl`. A macOS update can break it; the rest of the app would keep working. It reads titles and artwork, never web addresses.
- Shelf through AppKit drag and drop on the panel.
- Menu bar only (`LSUIElement`) and sandboxed, with access limited to files you drop on it.

Build it yourself with Xcode: open `dynamac.xcodeproj` and run, or run `scripts/make-dmg.sh` to make `build/Dynamac.dmg`.

See [docs/PLAN.md](docs/PLAN.md) for the states, scope and build plan.

## Roadmap

v1, in progress:

- [ ] Island window: Dot, Pill and Card, hover and click animations (built, needs testing by hand)
- [ ] Playing: audio and video from any app (built, needs testing by hand)
- [ ] Shelf (built, needs testing by hand)
- [ ] Settings window (built, needs testing by hand)
- [ ] First `.dmg` release

Later:

- [ ] Timer
- [ ] Calendar glance
- [ ] System HUD
- [ ] Signed, notarised build and `brew install --cask`

## Licence

[MIT](LICENSE)

## Author

Made by [Phat Nguyen](https://github.com/nguyen-duong-tien-phat).
