# Dynamac

A Mac menu bar app that turns the notch area (or a floating pill on Macs without one) into a small live surface for what is happening now.

## Language

**Island**:
The single borderless surface pinned at the top-centre of a screen. It is the whole product UI.
_Avoid_: Notch (the hardware cutout, not our UI), widget, popup

**Dot**:
The Island's smallest state, a simple dark dot. The default resting state.
_Avoid_: Collapsed, icon

**Pill**:
The Island's middle state, widened with one line of context. Opens on hover, and can be set as the resting state.
_Avoid_: Peek, bar

**Card**:
The Island's largest state, opened by click or file drag, showing full detail for the active Module.
_Avoid_: Expanded, panel, window

**Notice**:
A macOS notification shown in the Island for a moment, in place of the Dot or Pill, or below an open Card.
_Avoid_: Toast, popup

**Banner**:
The window macOS itself shows for a notification. A notification shows as a Notice or as a Banner, never as both.
_Avoid_: Notice

**Module**:
One self-contained capability shown in the Island, such as Playing, Shelf, Calendar or Clipboard.
_Avoid_: Feature, plugin, tab

**Playing**:
The Module that shows and controls the audio or video playing on the Mac.
_Avoid_: Now Playing, Music

**Source**:
The app that is playing the audio or video, such as Safari, Chrome or Spotify.
_Avoid_: Provider, player, integration

**Shelf**:
A temporary holding area in the Island where the user drops files to carry between apps.
_Avoid_: Tray, drawer

**Shelf Item**:
One file held in the Shelf, referenced by its original location and not copied.
_Avoid_: Attachment, upload

**Calendar**:
The Module that shows the dates of a month, with today marked. It has no events.
_Avoid_: Agenda, schedule

**Clipboard**:
The Module that keeps what the user copied, in memory only.
_Avoid_: Pasteboard (the macOS API), paste history

**Clip**:
One copied text or image held in the Clipboard. Copied files belong to the Shelf.
_Avoid_: Snippet, entry

**Level**:
The volume or brightness, shown in the Island for a moment after its key: an icon, a row of ticks and the percentage.
_Avoid_: HUD, OSD, bezel
