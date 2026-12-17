# Dynamac sketch

## States

```
 collapsed (pill)         peek (hover)                 expanded (click)
 ┌────────────┐      ┌──────────────────────┐    ┌──────────────────────────────┐
 │ ▮  ·  ▁▃▅ │      │ ♪ Song title   ▁▃▅  │    │ [cover]  Song title          │
 └────────────┘      └──────────────────────┘    │          Artist    ⏮ ⏯ ⏭    │
   notch width         grows a little wider      │ ──────●─────────  1:12 / 3:40 │
                                                 │ Next: Standup in 12 min      │
                                                 │ ┌ shelf: drop files here ┐   │
                                                 └──────────────────────────────┘
```

- **Collapsed**: matches the notch width and height. Without a notch, a pill 200x32 under the menu bar. Shows one live glyph at most (waveform, timer ring, charging bolt).
- **Peek**: pointer enters the pill, it widens and shows one line of context.
- **Expanded**: click, or drag a file over it. Tabs: Media, Timer, Calendar, Shelf. Move away for 0.4 s and it closes.

## Architecture

```
DynamacApp (menu bar, LSUIElement)
 └─ IslandController            owns the NSPanel, screen and notch geometry
     ├─ IslandView (SwiftUI)    state machine: collapsed / peek / expanded
     └─ Modules (protocol: glyph + expandedView)
         ├─ NowPlayingModule
         ├─ TimerModule
         ├─ CalendarModule      EventKit
         ├─ ShelfModule         drag and drop, files kept as bookmarks
         └─ HUDModule           volume, brightness, power
```

One protocol, five modules, one panel. No plugin system, no settings window in v1 (a few toggles in the menu bar menu).

## Build order

1. Panel + notch geometry + collapsed/expanded animation (spring, 0.35 s)
2. Now Playing
3. Timer
4. Shelf
5. Calendar
6. HUD
7. Release: archive, sign, `.dmg` via `create-dmg`, GitHub Release

## Risks

- Now Playing on recent macOS needs the private MediaRemote bridge or per-app notifications. Start with Music/Spotify notifications, which are public.
- Replacing the system volume HUD needs an accessibility permission and key interception. Do last, ship without it if it fights the OS.
- No Apple Developer account means no notarisation: first launch needs right-click, Open.
