<div align="center">

<img src="assets/brand/logo-lockup-dark-bg.png" alt="Dynamac" width="600">

**A free Dynamic Island for your Mac.**

Your music, notifications, files, calendar and clipboard, one hover away at the top of your screen.

![Free](https://img.shields.io/badge/price-free-FF8A5B)
![macOS 14+](https://img.shields.io/badge/macOS-14%2B-black?logo=apple)
![License: MIT](https://img.shields.io/badge/license-MIT-blue)
![Version 1.3](https://img.shields.io/badge/version-1.3-8A5BFF)

### [Download Dynamac.dmg](https://github.com/nguyen-duong-tien-phat/dynamac/releases/latest/download/Dynamac.dmg)

<img src="docs/screenshot.png" alt="The four tabs of Dynamac: Playing, Shelf, Calendar and Clipboard" width="820">

</div>

> macOS blocks Dynamac the first time you open it. [Install](#install) shows how to allow it.

## What is it?

Dynamac is a small dot at the top of your screen. **Hover** over it for a quick look, **click** it to open, move away and it closes. It stays out of your way until you need it.

It is made for Macs with a notch and Macs without one: with no notch, it sits in the middle of the menu bar.

## What you can do with it

- 🎵 **Control what is playing.** Songs and videos from Safari, Chrome, Spotify, Music or another app: see the title and artwork, pause, skip and seek.
- 🔔 **See your notifications.** They show in Dynamac instead of as macOS banners, for about 5 seconds. Click one to open it. They stay in Notification Center as always. Notifications that wait for an answer, such as alerts with buttons, still show the macOS way.
- 🔊 **See volume and brightness.** Press the keys and Dynamac shows a row of ticks and the percentage, in place of macOS's own display. Brightness works on the built-in display and on Apple's own.
- 📂 **Carry files between apps.** Drop files on the Shelf, switch apps, drag them out again. The originals stay where they are.
- 📅 **Check the date.** A month at a glance, with today marked.
- 📋 **Find what you copied.** Your last 30 texts and images. Click one to copy it again.

**Make it yours.** In **Settings**, from the menu bar icon, turn off the tabs you do not need and drag the rest into the order you like. Pick one of six theme colours, or any colour of your own. Found a bug or have an idea? **Settings > Feedback** opens a ready email to me in Gmail. If the menu bar has no room for the icon, open Dynamac again from **Applications** to get to Settings.

## Free, and private

- **Free for everyone.** No ads, no account, no paid version. The code is open under the MIT licence.
- **Nothing about you leaves your Mac.** Dynamac connects to the internet for one thing: once a day it asks GitHub whether there is a new version. Turn that off with *Update automatically* in **Settings**. Feedback goes out only when you send it.
- **Nothing is kept.** The Shelf and the clipboard history are gone when you quit, and a notification is forgotten once it has been shown. Anything your password manager marks as secret is skipped. A password copied from somewhere else can still appear in the history, and you can turn the Clipboard tab off in Settings.

## Install

1. Download [`Dynamac.dmg`](https://github.com/nguyen-duong-tien-phat/dynamac/releases/latest/download/Dynamac.dmg). Older versions and notes are under [Releases](../../releases).
2. Drag **Dynamac** into **Applications** and open it.
3. macOS blocks it the first time, because the app is not signed with a paid Apple developer account:
   - **macOS 15 and later:** close the warning with **Done**, go to **System Settings > Privacy & Security**, scroll down and click **Open Anyway** next to Dynamac.
   - **macOS 14:** right-click the app, choose **Open**, then **Open** again.

4. Dynamac asks for **Accessibility**, once. It needs this for two things. For notifications: to read the banner that macOS shows, move it out of sight, and open it when you click. For volume and brightness: to get those keys before macOS does. It asks macOS for these special keys only, so it does not see what you type. macOS has no smaller permission for that, so know that Accessibility would let an app read and control other apps too. Dynamac uses it for these two only. Say no, and everything else works while macOS shows its own banners, volume and brightness. You can change your mind in **System Settings > Privacy & Security > Accessibility**, or turn either one off in Dynamac's **Settings**.

Dynamac has been tried on macOS 26 with Apple silicon only. It is built for macOS 14 and later, and for Intel Macs too, but nobody has tested it there yet. It updates itself from version 1.3 on: it downloads a new version in the background, checks that it has the same signature, and installs it when you quit.

To open it every time you start your Mac, turn on *Launch at login* in **Settings**, from the menu bar icon.

## Coming next

A Timer.

Found a problem or have an idea? [Open an issue](../../issues).

## For developers

<details>
<summary>How it is built, and how to build it yourself</summary>

<br>

- Native **Swift + SwiftUI**, no third-party dependencies, with a borderless `NSPanel` pinned to the top-centre of the main display, or of the display the pointer is on.
- Playing through macOS's own now-playing data, so it needs no permission. This is a **private framework** (MediaRemote) that only answers Apple-signed processes, so a small helper library runs inside the system's `perl`. A macOS update can break it; the rest of the app would keep working. It reads titles and artwork, never web addresses.
- Notifications through the **Accessibility API**: an observer on Notification Center's process reads a new banner and moves its window off the screen. It is event driven, and the text stays in memory. A banner it cannot read or move, alerts, anything with buttons and widgets stay where macOS puts them. macOS does not document how its banners are built, so an update can break this; you then see the normal banners.
- Volume and brightness keys through an **event tap** that only receives system-defined events, never key presses. Volume uses Core Audio. Brightness has no public API, so it uses the **private framework** DisplayServices; without it, and for outputs that Dynamac cannot change, the key goes to macOS as always.
- Shelf through AppKit drag and drop on the panel.
- Solid black, with moving parts drawn by Core Animation, so the app stays idle.
- Clipboard history checks twice a second whether something new was copied, and reads it only then. It is never written to disk, and it skips what password managers mark as [concealed, transient or auto-generated](https://nspasteboard.org), files, texts over 1 MB and images over 20 MB. Text comes back without its formatting. macOS can ask before an app reads the clipboard; if it blocks Dynamac, the Clipboard tab says so and opens the right System Settings page. Turn the tab off in **Settings** and it stops checking.
- Menu bar only (`LSUIElement`), with the hardened runtime. **Not sandboxed**: a sandboxed app cannot use the Accessibility API.

Build it yourself with Xcode: open `dynamac.xcodeproj` and run, or run `scripts/make-dmg.sh` to make `build/Dynamac.dmg`. macOS ties the Accessibility permission to the app's signature. The script signs with a code signing certificate named `Dynamac Self-Signed` if your keychain has one, so the permission survives a rebuild. Without it the app is signed ad hoc, and every new build has to be allowed again.

See [docs/PLAN.md](docs/PLAN.md) for the scope and build plan.

</details>

## Licence

[MIT](LICENSE). Made by [Phat Nguyen](https://github.com/nguyen-duong-tien-phat).
