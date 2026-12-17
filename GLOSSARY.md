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

**Module**:
One self-contained capability shown in the Island, such as Now Playing, Timer or Shelf.
_Avoid_: Feature, plugin, tab

**Source**:
An app that Now Playing reads media state from, such as Music or Spotify.
_Avoid_: Provider, player, integration

**Shelf**:
A temporary holding area in the Island where the user drops files to carry between apps.
_Avoid_: Clipboard, tray, drawer

**Shelf Item**:
One file held in the Shelf, referenced by its original location and not copied.
_Avoid_: Attachment, upload
