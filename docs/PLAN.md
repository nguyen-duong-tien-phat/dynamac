# Dynamac plan

Dynamac is in progress and no build is released yet.

**Goal:** a free, open-source (MIT) menu bar app for macOS 14+ (Apple Silicon and Intel, notch and no notch) that anyone can download as an unsigned `.dmg` from GitHub Releases or a portfolio button. Never on the App Store.

**How we work:** you write every line of code. No study phase: you learn while building. Each time a step needs new Swift syntax or a new macOS concept, Claude explains it first (what it is, why we need it, a tiny example), then you write it in Dynamac. Claude also gives hints, reviews and unblocks. Work the milestones in order, no dates. A milestone is done only when its "Done when" is true. The "Learn" lines below are the concepts Claude will teach at that point, not homework.

## v1 scope

In: Island (3 states), Now Playing (Music first), Shelf, a small Settings window, release `.dmg`.
Out until v1.1: Timer, Calendar, System HUD, auto-update, other displays, Shelf persisted across restarts.

## The Island's three states

1. **Dot**: a small dark dot. The default resting state.
2. **Pill**: appears on hover, wider, one line of context.
3. **Card**: opens on click (or a file drag), bigger, full detail and controls for the active Module.

Settings has one toggle: resting state is **Dot** or **Pill**. On a Mac without a notch the resting Island stays visible; on a notch Mac it blends into the notch. Main display only. Stays above full-screen apps.

## Milestones

### M0. Create the project
- **Learn (when needed):** what Xcode, a target and `@main` are; the shape of a SwiftUI app; `MenuBarExtra`; `LSUIElement`.
- **Do:** create the Dynamac Xcode project (macOS app, SwiftUI, macOS 14), show a menu bar icon with a Quit item, no Dock icon.
- **Done when:** running the app shows only a menu bar icon that quits the app.

### M1. Design
- **Learn (when needed):** how states and layout map to SwiftUI views; sizes, spacing and colour for a dark surface.
- **Do:** design the Dot, Pill and Card, the Now Playing Card, the Shelf Card (empty, with files, drag-over) and the Settings window. Done separately, in Figma or on paper.
- **App icon / menu bar glyph:** variation 2e (card with a pill-shaped notch cut from its top edge and a coral dot). The solid glyph replaces the star in `MenuBarExtra` at M8/M2.
- **Design file:** https://claude.ai/artifact/MwRTYog9Wu9GSnBtjnh5R9
- **Done when:** every v1 screen has a design you can build from, and the Dot size on a notch Mac and a no-notch Mac is decided.

### M2. A window pinned to the top
- **Learn:** `NSPanel`, `NSScreen`, window levels, hosting SwiftUI in AppKit (`NSHostingView`).
- **Do:** a borderless panel, top-centre of the main display, always on top, over full-screen apps. Read the notch size from the screen (`safeAreaInsets`, `auxiliaryTopLeftArea`) with a fallback size when there is no notch.
- **Dot rule:** a screen with a notch always uses the notch Dot (the screen's real notch size, made 16 px wider on each side so it can be hovered; height unchanged). A screen without a notch (external monitor) uses the no-notch Dot (56x20 capsule just under the menu bar), as in the Figma design. The Island sits on the main display only.
- **Done when:** a dark dot sits in the notch on your Mac, and on an external monitor it shows the small capsule instead.

### M3. The three states
- **Learn:** SwiftUI animation, `onHover`, a simple state enum, tracking areas.
- **Do:** Dot, Pill (hover) and Card (click) with a spring animation, closing when the pointer leaves for ~0.4 s.
- **Done when:** hover and click move between all three states smoothly and never get stuck.

### M4. Modules
- **Learn:** protocols, `ObservableObject` / `@Observable`.
- **Do:** one small `Module` protocol (what the Dot/Pill shows, and the Card view). Add a dummy module to prove it.
- **Done when:** the Island shows whichever Module is active, with no Module-specific code in the Island itself.

### M5. Now Playing (Music first)
- **Learn:** `DistributedNotificationCenter`, AppleScript / `ScriptingBridge` for controls, macOS permission prompts.
- **Do:** read title, artist, cover and play state from the Music app, show them, add play/pause/next/previous and a scrubber. Tiny waveform in the Pill while playing.
- **Done when:** playing a song in Music updates the Island, and the buttons control Music.

### M6. Shelf
- **Learn:** drag and drop in SwiftUI (`onDrop`, `.draggable`), `URL`, file existence checks.
- **Do:** drop files on the Island, list them as Shelf Items (references, not copies), drag them back out, mark missing files, clear on quit.
- **Done when:** you can drag a file from Finder to the Shelf, switch apps, and drop it into another.

### M7. Settings and Sources
- **Learn:** SwiftUI `Settings` scene, `@AppStorage`, `SMAppService` for launch at login.
- **Do:** Settings window from the menu bar icon: resting state (Dot/Pill), Sources list (Music on, others addable later), Launch at login.
- **Done when:** changing a setting takes effect immediately and survives a relaunch.

### M8. Release
- **Learn:** archiving in Xcode, universal builds, `create-dmg`, GitHub Releases, README writing.
- **Do:** archive a universal (arm64 + x86_64) build, make `Dynamac.dmg`, add the MIT `LICENSE`, publish a GitHub Release, document right-click then Open for first launch, add a Download button to your portfolio.
- **Done when:** someone else can download the `.dmg` and run it on their Mac.

## Later (v1.1+)
Timer, Calendar glance, System HUD (needs accessibility permission, may fight the OS), more Sources (Spotify, browser media), Shelf persistence, multiple displays, Sparkle auto-update, notarisation if you ever get a developer account.

## Decide when you reach it
- Now Playing: what shows with no Source playing.
- Card layout when two Modules are active at once.
- Whether the Intel build can be tested (no Intel Mac).

## Risks
- Reading Now Playing from apps other than Music needs the private MediaRemote bridge, which can break on macOS updates. Music via public notifications first.
- Unsigned app: first launch needs right-click then Open. Tell users in the README.
- Full-screen and multi-display window behaviour has quirks. Test on every milestone from M1.
