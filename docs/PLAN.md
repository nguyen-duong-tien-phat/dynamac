# Dynamac plan

Dynamac is in progress and no build is released yet.

**Goal:** a free, open-source (MIT) menu bar app for macOS 14+ (Apple Silicon and Intel, notch and no notch) that anyone can download as an unsigned `.dmg` from GitHub Releases or a portfolio button. Never on the App Store.

**How we work:** Claude implements, the user reviews and gives feedback. Work the milestones in order, no dates. A milestone is done only when its "Done when" is true. Publishing a release or pushing needs the user's OK.

## v1 scope

In: Island (3 states), Playing (audio and video from any app), Shelf, Calendar, Clipboard, a small Settings window, release `.dmg`.
Out until v1.1: Timer, System HUD, auto-update, other displays, Shelf persisted across restarts.

## The Island's three states

1. **Dot**: a small dark dot, with a moving waveform in it while something plays. The default resting state.
2. **Pill**: appears on hover, wider, one line of context.
3. **Card**: opens on click (or a file drag), bigger, full detail and controls for the active Module.

Settings has one toggle: resting state is **Dot** or **Pill**. On a Mac without a notch the resting Island stays visible; on a notch Mac it blends into the notch. Main display only. Stays above full-screen apps.

## Milestones

### M0. Create the project
- **Do:** create the Dynamac Xcode project (macOS app, SwiftUI, macOS 14), show a menu bar icon with a Quit item, no Dock icon.
- **Done when:** running the app shows only a menu bar icon that quits the app.

### M1. Design
- **Do:** design the Dot, Pill and Card, the Playing Card, the Shelf Card (empty, with files, drag-over) and the Settings window. Done separately, in Figma or on paper.
- **App icon / menu bar glyph:** variation 2e (card with a pill-shaped notch cut from its top edge and a coral dot). The solid glyph replaces the star in `MenuBarExtra` at M8/M2.
- **Design file:** https://claude.ai/artifact/MwRTYog9Wu9GSnBtjnh5R9
- **Done when:** every v1 screen has a design you can build from, and the Dot size on a notch Mac and a no-notch Mac is decided.

### M2. A window pinned to the top
- **Do:** a borderless panel, top-centre of the main display, always on top, over full-screen apps. Read the notch size from the screen (`safeAreaInsets`, `auxiliaryTopLeftArea`) with a fallback size when there is no notch.
- **Dot rule:** a screen with a notch always uses the notch Dot (the screen's real notch size, made 16 px wider on each side so it can be hovered; height unchanged). A screen without a notch (external monitor) uses the no-notch Dot (capsule 56 px wide) placed inside the menu bar, and the Pill and Card grow down from the same top edge, which never moves. The Island sits on the main display only.
- **Done when:** a dark dot sits in the notch on your Mac, and on an external monitor it shows the small capsule instead.

### M3. The three states
- **Do:** Dot, Pill (hover) and Card (click) with a spring animation, closing when the pointer leaves for ~0.4 s.
- **Done when:** hover and click move between all three states smoothly and never get stuck.

### M4. Modules
- **Do:** one small `Module` protocol (what the Dot/Pill shows, and the Card view). Add a dummy module to prove it.
- **Done when:** the Island shows whichever Module is active, with no Module-specific code in the Island itself.

### M5. Playing
- **Do:** read title, artist, artwork and play state of whatever is playing on the Mac, browser video first, show them with the app's icon, add play/pause/next/previous and a scrubber. Tiny waveform in the Pill while playing.
- **Route:** the private MediaRemote framework. Since macOS 15.4 it only answers Apple-signed processes, so `PlayingHelper` (our own library) is loaded into `/usr/bin/perl` and talks to the app over pipes. It exits when the app does.
- **Done when:** playing a video in a browser updates the Island, and the buttons control it.

### M6. Shelf
- **Do:** drop files on the Island, list them as Shelf Items (references, not copies), drag them back out, mark missing files, clear on quit.
- **Done when:** you can drag a file from Finder to the Shelf, switch apps, and drop it into another.

### M7. Settings and Sources
- **Do:** Settings window from the menu bar icon: resting state (Dot/Pill), Sources ("Show what is playing" on or off), Keep clipboard history, Launch at login.
- **Done when:** changing a setting takes effect immediately and survives a relaunch.

### M7b. Calendar and Clipboard
- **Order:** Playing, Shelf, Calendar, Clipboard. Playing keeps the Pill and the Card's first tab unless it is turned off.
- **Calendar:** a month grid, always 6 weeks, with today marked. Follows the user's region for the first weekday. No events, so no permission. With Playing off and the Shelf empty, the Pill shows today's date.
- **Clipboard:** the last 30 copied texts and images, 60 MB at most, in memory only. macOS has no notification for a copy, so the change count is polled twice a second. Skips concealed, transient and auto-generated content, and files. The Pill shows only a count.
- **Lists:** no scroll bars. A moving double chevron shows while there is more below.
- **Done when:** the month and today are right after midnight and after wake, and a copied text or image can be copied again with a click.

### M7c. Glass
- **Do:** black frosted glass for the Dot, Pill and Card, so the desktop shows through blurred. Icon-only tabs with a glass capsule that slides. On a notch Mac the top stays black and fades into glass below the notch.
- **Done when:** text is readable over a busy photo and a page of text, and opening the Card or changing tabs does not stutter.

### M8. Release
- **Do:** archive a universal (arm64 + x86_64) build, make `Dynamac.dmg`, add the MIT `LICENSE`, publish a GitHub Release, document the first launch of an unsigned app (macOS 15+: System Settings > Privacy & Security > Open Anyway; macOS 14: right-click then Open), add a Download button to your portfolio.
- **Done when:** someone else can download the `.dmg` and run it on their Mac.

## Later (v1.1+)
Timer, System HUD (needs accessibility permission, may fight the OS), Shelf persistence, multiple displays, Sparkle auto-update, notarisation if you ever get a developer account.

## Decide when you reach it
- Playing: what shows with no Source playing.
- Card layout when two Modules are active at once.
- Whether the Intel build can be tested (no Intel Mac).

## Risks
- Playing depends on the private MediaRemote framework and on the system perl being allowed to read it. A macOS update can break or remove either; then the Card says "Not available" and the Shelf keeps working. Tested on macOS 26.3 only.
- Clipboard privacy (`NSPasteboard.accessBehavior`, macOS 15.4+): a future macOS may ask before an app reads the clipboard. On macOS 26.3 it is not enforced by default (every app reports "always allow"). Dynamac stops reading when macOS would ask each time or refuses, and points to System Settings. The alert itself is untested.
- The stronger blur changes a private filter of `NSVisualEffectView`. If a macOS update moves it, the glass falls back to the normal blur.
- Unsigned app: macOS blocks the first launch and the user has to allow it by hand. The README says how.
- Full-screen and multi-display window behaviour has quirks. Test on every milestone from M1.
