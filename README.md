<div align="center">

<img src="assets/brand/logo-lockup-dark-bg.png" alt="Dynamac" width="600">

**A free Dynamic Island for your Mac.**

Your music, files, calendar and clipboard, one hover away at the top of your screen.

![Free](https://img.shields.io/badge/price-free-FF8A5B)
![macOS 14+](https://img.shields.io/badge/macOS-14%2B-black?logo=apple)
![License: MIT](https://img.shields.io/badge/license-MIT-blue)
![Status](https://img.shields.io/badge/status-in%20progress-orange)

<img src="docs/screenshot.png" alt="The four tabs of Dynamac: Playing, Shelf, Calendar and Clipboard" width="820">

</div>

> **Dynamac is in progress and no build is released yet.** Want to know when it is ready? Watch this repository for releases.

## What is it?

Dynamac is a small dot at the top of your screen. **Hover** over it for a quick look, **click** it to open, move away and it closes. It stays out of your way until you need it.

It is made for Macs with a notch and Macs without one: with no notch, it sits in the middle of the menu bar.

## What you can do with it

- 🎵 **Control what is playing.** Songs and videos from Safari, Chrome, Spotify, Music or another app: see the title and artwork, pause, skip and seek.
- 📂 **Carry files between apps.** Drop files on the Shelf, switch apps, drag them out again. The originals stay where they are.
- 📅 **Check the date.** A month at a glance, with today marked.
- 📋 **Find what you copied.** Your last 30 texts and images. Click one to copy it again.

## Free, and private

- **Free for everyone.** No ads, no account, no paid version. The code is open under the MIT licence.
- **Nothing leaves your Mac.** Dynamac has no access to the internet.
- **Nothing is kept.** The Shelf and the clipboard history are gone when you quit. Anything your password manager marks as secret is skipped. A password copied from somewhere else can still appear in the history, and you can turn the history off in Settings.

## Install

There is nothing to download yet. When the first version is out:

1. Download `Dynamac.dmg` from [Releases](../../releases).
2. Drag **Dynamac** into **Applications** and open it.
3. macOS blocks it the first time, because the app is not signed with a paid Apple developer account:
   - **macOS 15 and later:** close the warning with **Done**, go to **System Settings > Privacy & Security**, scroll down and click **Open Anyway**.
   - **macOS 14:** right-click the app, choose **Open**, then **Open** again.

To open it every time you start your Mac, turn on *Launch at login* in **Settings**, from the menu bar icon.

## Coming next

First the release of version 1, then a Timer and a display for volume and brightness.

Found a problem or have an idea? [Open an issue](../../issues).

## For developers

<details>
<summary>How it is built, and how to build it yourself</summary>

<br>

- Native **Swift + SwiftUI**, no third-party dependencies, with a borderless `NSPanel` pinned to the top-centre of the main display.
- Playing through macOS's own now-playing data, so no permission is needed. This is a **private framework** (MediaRemote) that only answers Apple-signed processes, so a small helper library runs inside the system's `perl`. A macOS update can break it; the rest of the app would keep working. It reads titles and artwork, never web addresses.
- Shelf through AppKit drag and drop on the panel.
- Frosted glass from `NSVisualEffectView`, with the blur turned up through a private filter setting. If macOS changes that, the normal blur stays. Edges, shine and moving parts are Core Animation layers, so the app stays idle.
- Clipboard history checks twice a second whether something new was copied, and reads it only then. It is never written to disk, and it skips what password managers mark as [concealed, transient or auto-generated](https://nspasteboard.org), files, texts over 1 MB and images over 20 MB. Text comes back without its formatting. macOS can ask before an app reads the clipboard; if it blocks Dynamac, the Clipboard tab says so and opens the right System Settings page. Turn the history off in **Settings**.
- Menu bar only (`LSUIElement`) and sandboxed, with access limited to files you drop on it.

Build it yourself with Xcode: open `dynamac.xcodeproj` and run, or run `scripts/make-dmg.sh` to make `build/Dynamac.dmg`.

See [docs/PLAN.md](docs/PLAN.md) for the scope and build plan.

</details>

## Licence

[MIT](LICENSE). Made by [Phat Nguyen](https://github.com/nguyen-duong-tien-phat).
