# Dynamac plan

Version 1.3 is released on GitHub (2026-12-25).

**Goal:** a free, open-source (MIT) menu bar app for macOS 14+ (Apple Silicon and Intel, notch and no notch) that anyone can download as a `.dmg` without a paid Apple signature from GitHub Releases or a portfolio button. Never on the App Store.

**How we work:** Claude implements, the user reviews and gives feedback. Work the milestones in order, no dates. A milestone is done only when its "Done when" is true. Publishing a release or pushing needs the user's OK.

## v1 scope

In: Island (3 states), Playing (audio and video from any app), Shelf, Calendar, Clipboard, notifications, volume and brightness, a small Settings window, release `.dmg`.
Out for now: Timer, Shelf persisted across restarts.

## The Island's three states

1. **Dot**: a small dark dot, with a moving waveform in it while something plays. The default resting state.
2. **Pill**: appears on hover, wider, one line of context.
3. **Card**: opens on click (or a file drag), bigger, full detail and controls for the active Module.

A **Notice** (a macOS notification) takes the place of the Dot or Pill for a moment. While a Card is open it goes below it, and the Card stays as it is.

In Settings the resting state is **Dot** or **Pill**. On a Mac without a notch the resting Island stays visible; on a notch Mac it blends into the notch. Shows on the main display, or on the one the pointer is on (a setting). Stays above full-screen apps.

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
- **Dot rule:** a screen with a notch always uses the notch Dot (the screen's real notch size, and nothing outside it; the Pill grows straight down from it at the same width). A screen without a notch (external monitor) uses the no-notch Dot (capsule 56 px wide) placed inside the menu bar with a small gap above it. Everything bigger (Pill, Card, notices, volume and brightness) joins the top edge of the screen, with square corners there. The Island sits on the main display only.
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
- **Do:** Settings window from the menu bar icon: resting state (Dot/Pill), Show on (main or active display), theme colour (six, coral by default, or any other, made lighter when it is too dark to read), Launch at login, version; Tabs (each on or off, drag to reorder, at least one stays on); Notifications (on or off, and a test); Feedback (written in Settings, opened as a filled-in email on Gmail in the browser). Opening the app again also opens Settings.
- **Done when:** changing a setting takes effect immediately and survives a relaunch.

### M7b. Calendar and Clipboard
- **Order:** Playing, Shelf, Calendar, Clipboard. This is the default; the user can change it in Settings. The first tab that has something to show gets the Pill.
- **Calendar:** a month grid with only the days of that month, and today marked. Follows the user's region for the first weekday. No events, so no permission. With Playing off and the Shelf empty, the Pill shows today's date.
- **Clipboard:** the last 30 copied texts and images, 60 MB at most, in memory only. macOS has no notification for a copy, so the change count is polled twice a second. Skips concealed, transient and auto-generated content, and files. The Pill shows only a count.
- **Lists:** no scroll bars. A moving double chevron shows while there is more below.
- **Done when:** the month and today are right after midnight and after wake, and a copied text or image can be copied again with a click.

### M7d. Notifications
- **Do:** every notification shows in the Island and not as a macOS banner. On by default. About 5 seconds, 2.5 while others wait, and the time stands still under the pointer. A click opens it, a cross dismisses it. An open Card stays open and does not move: the Island grows down for the notice and shrinks back. In a burst they show one after the other, 5 waiting at most, and the rest is in Notification Center. Alerts, and anything with buttons, stay macOS notifications: they wait for an answer that the Island cannot give. While one is on the screen, banners show the macOS way too, because they share its window.
- **Route:** the Accessibility API, watching Notification Center's process. A new banner's window is moved off the screen at once, then read, and goes straight back if it is not a readable banner. macOS puts every new window in its normal place, so nothing lasts. It is also moved back when the feature is turned off or Dynamac quits. One rule: a notification is never lost, so what cannot be read or moved stays a macOS banner. A Focus hides notifications here too. The text is never logged or saved.
- **Test:** Settings has a button that shows a sample notification, for everyone. It needs no permission and sends nothing to macOS, so it does not prove that real ones work.
- **Permission:** Accessibility, asked once. Without it macOS shows its banners as usual.
- **No App Sandbox:** a sandboxed app cannot use the Accessibility API. Settings are copied once from the old container.
- **Signature:** the permission is tied to it, so builds are signed with the self-signed "Dynamac Self-Signed" certificate when the keychain has it, else ad hoc.
- **Done when:** a notification shows only in the Island, with no flash of the banner, and a click opens the right message.

### M7c. Look
- **Do:** solid black Dot, Pill and Card with a thin edge. Icon-only tabs in a dark violet column on the left; the active tab and the content are one black shape that slides to the next tab. The Card grows with the number of tabs, and the column never scrolls. No scroll bars: two moving chevrons show that a list goes on. (Black frosted glass was built and dropped.)
- **Done when:** changing tabs is smooth, and white and coral text is easy to read.

### M8. Release
- **Do:** archive a universal (arm64 + x86_64) build, make `Dynamac.dmg`, add the MIT `LICENSE`, publish a GitHub Release, document the first launch of an app without a paid Apple signature (macOS 15+: System Settings > Privacy & Security > Open Anyway; macOS 14: right-click then Open), add a Download button to your portfolio.
- **Done when:** someone else can download the `.dmg` and run it on their Mac.

### M9. Volume and brightness
- **Look:** board V19b in the design artifact: an icon, thin equal ticks 6 pt apart (a wider row gets more) and the percentage. The ticks go from white on the left to the theme colour on the right, and digits that change slide, blur and fade. It takes the place of the Dot or Pill, and goes below an open Card, which stays as it is. A drop was built first and dropped by the user.
- **Route:** an event tap on system-defined events takes the keys, Dynamac changes the level itself and macOS shows nothing. If it cannot (HDMI volume, a display that is not Apple's, a private function gone), macOS gets the key. Needs the same Accessibility permission as notifications.
- **Only keys:** a change made in Control Center or on headphones shows nothing in the Island.

### M10. Automatic updates
- **Do:** once a day (and from Settings) ask the GitHub API for the latest release. If it is newer, download the `.dmg`, copy the app out of it, and check its signature against the running app's own designated requirement (same bundle identifier, same certificate), so only a build made with the "Dynamac Self-Signed" key is accepted. It replaces the app on quit, or at once when the user clicks the notice or the row in Settings.
- **Why not by itself while running:** a restart empties the Shelf and the clipboard history.
- **Why not Sparkle:** a framework would need library validation turned off, as the certificate has no team, and the check above is what Sparkle's own key would add.
- **The key:** without it no installed copy accepts a new version any more. Keep a backup of it outside this Mac.

## Later
Timer, Shelf persistence, notarisation if you ever get a developer account.

## Decide when you reach it
- Playing: what shows with no Source playing.
- Card layout when two Modules are active at once.
- Whether the Intel build can be tested (no Intel Mac).

## Risks
- Playing depends on the private MediaRemote framework and on the system perl being allowed to read it. A macOS update can break or remove either; then the Card says "Not available" and the Shelf keeps working. Tested on macOS 26.3 only.
- Clipboard privacy (`NSPasteboard.accessBehavior`, macOS 15.4+): a future macOS may ask before an app reads the clipboard. On macOS 26.3 it is not enforced by default (every app reports "always allow"). Dynamac stops reading when macOS would ask each time or refuses, and points to System Settings. The alert itself is untested.
- Notifications depend on how macOS builds its banners, which Apple does not document. A macOS update can change it; then the normal banners show.
- If Dynamac is killed, or loses the permission, while a banner is off the screen, that banner stays there until it leaves, about 5 seconds. It is still in Notification Center, and the next one shows normally.
- No paid Apple signature: macOS blocks the first launch and the user has to allow it by hand. The README says how.
- Full-screen and multi-display window behaviour has quirks. Test on every milestone from M1.
