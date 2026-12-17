<div align="center">

# NewBar

**A desktop shell for Hyprland, written in [Quickshell](https://quickshell.org).**

A floating pill bar, control center, launcher, lock screen, window overview, notifications,
screenshot and screen-recording tool. Tokyo Night colours with Material 3 Expressive
shapes and motion.

![License: GPL-3.0](https://img.shields.io/badge/license-GPL--3.0-7aa2f7?style=flat-square)
![Hyprland](https://img.shields.io/badge/Hyprland-supported-bb9af7?style=flat-square)
![niri](https://img.shields.io/badge/niri-partial-9ece6a?style=flat-square)
![Quickshell](https://img.shields.io/badge/built%20with-Quickshell-e0af68?style=flat-square)

</div>

![Control center](docs/control-center.jpg)

## Screenshots

| | |
| --- | --- |
| ![Media panel with synced lyrics](docs/media-panel.jpg) | ![Lock screen](docs/lock-screen.jpg) |
| Media panel with synced lyrics and cover colours | Lock screen with the player and lyrics |
| ![Overview, all workspaces](docs/overview-all.jpg) | ![Overview, one workspace](docs/overview-workspace.jpg) |
| Overview of all workspaces | Overview of one workspace |
| ![Taking a screenshot](docs/screenshotting.jpg) | ![Recording a window](docs/recording.jpg) |
| Capture tool: screenshot | Capture tool: recording |

## Contents

- [Features](#features)
- [Requirements](#requirements)
- [Installation](#installation)
- [Keybinds and IPC](#keybinds-and-ipc)
- [Configuration](#configuration)
- [Feature guide](#feature-guide)
- [niri](#niri)
- [Project layout](#project-layout)
- [Troubleshooting](#troubleshooting)
- [Contributing](#contributing)
- [License](#license)

## Features

- **Bar**: floating rounded pills with workspaces, the active window, clock and date, the
  player (with live lyrics when Kaiku has them), system tray, volume, a recording timer and
  the control center button.
- **Control center**: Wi-Fi, Bluetooth, do not disturb and night mode tiles, Wi-Fi and
  Bluetooth pages, the player, output volume, notifications grouped by app, notification
  history, and log out / restart / power off.
- **Launcher**: app search with frequently used apps, favorites and hidden apps. Also has a
  calculator, unit converter, clipboard history with pictures, window search, shell actions,
  web search, a settings page and word tools (unscrambler, fill in the blanks, reverser).
- **Overview**: live previews of the windows on each workspace in a grid. Search, keyboard
  navigation, closing windows, and dragging windows to another workspace. Opens over a
  blurred copy of the desktop.
- **Capture tool**: screenshots and recordings of a region, window or screen, taken from a
  frozen picture of the screen. Markup tools (pen, marker, arrow, box, text, blur, pixelate)
  with undo and redo, text reading (OCR), a delay, audio in recordings (desktop, microphone,
  single apps) and a list of recent captures.
- **Lock screen**: password through PAM, a large player card with blurred cover art, synced
  lyrics and colours taken from the cover. Auto-locks after a set idle time.
- **Notifications**: NewBar is the notification daemon. Toasts appear under the bar, apps
  can be muted, and the history is kept.
- **Media**: a media panel with a visualiser (cava), full synced lyrics for Kaiku, and
  colours that follow the album cover.
- **Also**: an on-screen display for volume and brightness, a wallpaper switcher
  (hyprpaper), night mode at sunset (hyprsunset), and a screenshot toast with quick actions.
- **Settings**: changed from the launcher (`:settings`) and applied at once. No config file
  to edit.

## Requirements

### Required

| Package | Why |
| --- | --- |
| [Quickshell](https://quickshell.org) (a recent release, 0.3 recommended) | runs the shell |
| Hyprland (or niri, see [below](#niri)) | the compositor |
| PipeWire | audio and volume |
| `wl-clipboard` | copying and clipboard history |
| Google Sans | text font |
| JetBrainsMono Nerd Font | icons |

### Optional

NewBar checks for these at start-up and names anything missing in its log.

| Package | Used for |
| --- | --- |
| `networkmanager` (`nmcli`) | Wi-Fi tile and page |
| `bluez` | Bluetooth tile and page |
| `upower` | battery |
| `brightnessctl` | brightness slider and OSD |
| `hyprpaper` | wallpapers |
| `hyprsunset` | night mode (niri: `gammastep` or `wlsunset`) |
| `cava` | media panel visualiser |
| `grim` | screenshots |
| `wf-recorder`, `wl-screenrec` or `gpu-screen-recorder` (native or Flatpak) | screen recording |
| `tesseract` and a language pack (e.g. `tesseract-data-eng`) | reading text from screenshots |
| `words` (`/usr/share/dict`) | the launcher's word tools |
| `xdg-user-dirs` | finding your Pictures and Videos folders |
| `libnotify` (`notify-send`) | recording and OCR notifications |
| Plasma Browser Integration (browser add-on) | browser media in the player |
| [Kaiku](https://github.com/Su0pp/Kaiku) | synced lyrics (only if you use it as your player) |

On Arch Linux most of these can be installed in one go. Some packages, such as the Google
Sans font and `gpu-screen-recorder`, may only be in the AUR:

```sh
yay -S quickshell wl-clipboard networkmanager bluez upower brightnessctl hyprpaper \
       hyprsunset cava grim wf-recorder tesseract tesseract-data-eng words \
       xdg-user-dirs libnotify ttf-jetbrains-mono-nerd ttf-google-sans
```

## Installation

NewBar is plain QML, so there is nothing to build. Quickshell loads it straight from the
config folder.

```sh
git clone https://github.com/Su0pp/NewBar.git ~/.config/quickshell/NewBar
qs -c NewBar
```

To start it with Hyprland, add this to your Hyprland config (`hyprland.lua`):

```lua
hl.on("hyprland.start", function()
    hl.exec_cmd("qs -c NewBar")
end)
```

To update it, run `git pull` in `~/.config/quickshell/NewBar` and restart the shell (the
launcher has a "Restart the shell" action).

### Recommended Hyprland rules

```lua
-- keep the capture overlay out of screenshots as it closes
hl.layer_rule({ match = { namespace = "capture" }, no_anim = true })
```

## Keybinds and IPC

Everything else is opened from the bar. These commands are meant to be bound to keys:

| Command | Does |
| --- | --- |
| `qs -c NewBar ipc call launcher toggle` | open or close the launcher |
| `qs -c NewBar ipc call launcher clipboard` | open the launcher on the clipboard history |
| `qs -c NewBar ipc call overview toggle` | open or close the overview |
| `qs -c NewBar ipc call overview cycle` | open the overview, or step to the next window (Alt+Tab style) |
| `qs -c NewBar ipc call lock lock` | lock the screen |
| `qs -c NewBar ipc call capture screenshot` | open the capture tool for a screenshot |
| `qs -c NewBar ipc call capture record` | open the capture tool for a recording, or stop the running one |
| `qs -c NewBar ipc call capture cancel` | drop a delayed capture that is still waiting |

Example binds (`hyprland.lua`):

```lua
local mainMod = "SUPER"
local newbar = "qs -c NewBar ipc call "

hl.bind(mainMod .. " + R", hl.dsp.exec_cmd(newbar .. "launcher toggle"))
hl.bind(mainMod .. " + V", hl.dsp.exec_cmd(newbar .. "launcher clipboard"))
hl.bind(mainMod .. " + TAB", hl.dsp.exec_cmd(newbar .. "overview toggle"))
hl.bind("ALT + TAB", hl.dsp.exec_cmd(newbar .. "overview cycle"))
hl.bind(mainMod .. " + L", hl.dsp.exec_cmd(newbar .. "lock lock"))
hl.bind(mainMod .. " + SHIFT + S", hl.dsp.exec_cmd(newbar .. "capture screenshot"))
```

## Configuration

### Settings

Type `:settings` in the launcher. On/off settings have a switch. The others have − / +
buttons (or ← → on the selected row), or you can click the value and type one. The reset
button puts the default back. Changes apply at once.

The list of settings and their defaults is in `services/Config.qml`. Adding an entry there
adds a setting to the page.

### Theme

Colours, shapes, fonts and animation timings are all in `Theme.qml`. Nothing else in the
code sets a colour, radius or duration.

### Files NewBar keeps

Everything is in `~/.local/state/newbar/` (or `$XDG_STATE_HOME/newbar/`). Delete a file to
reset that part.

| File | Holds |
| --- | --- |
| `settings.json` | settings changed from `:settings` |
| `launcher.json` | favorite, hidden and frequently used apps |
| `clipboard.json`, `clipboard-images/` | clipboard history (readable only by you) |
| `notifications.json` | muted apps |
| `notification-history.json` | the last 200 notifications |
| `wallpapers` | the wallpaper chosen for each monitor |

Caches (word list, frozen screenshots, recorder log) are in `~/.cache/newbar/`.

## Feature guide

<details>
<summary><b>Launcher</b></summary>

Type to search apps. Up/Down/Tab move, Enter starts, Esc closes, and right-click (or the
menu key) opens an app's menu.

- Apps you start often rise to the top. The five most used show under "Frequent" when the
  search is empty.
- Right-click an app to add it to favorites (shown first, with a star) or to hide it.
- A search also lists open windows whose title or app matches. Enter switches to that window.
- **Actions**: lock, night mode, do not disturb, mute, play/pause, wallpaper, overview,
  clipboard history, capture, settings, restart the shell, log out, restart and shut down.
  The last three ask for a second Enter.
- **Maths**: `2*(3+4)`, `sqrt(16)`, `200*10%`, `2^10`. Enter copies the answer.
- **Units**: `5 km in mi`, `100 f to c`, `1 gib in mb`, `3 tbsp in tsp`. Covers length,
  mass, volume, speed, area, data, time and temperature.
- The last row of a search is "Search the web for …". It opens Startpage (`searchUrl` in
  `popups/Launcher.qml`).

Pages (`:shortcuts` lists them all):

| Page | Does |
| --- | --- |
| `:settings` | all settings |
| `:clip` | clipboard history with previews. Enter copies again, right-click deletes |
| `:calc` | answers copied from the calculator |
| `:hidden` | hidden apps, to unhide them |
| `:un letters` | word unscrambler (`?` is a blank tile) |
| `:fill ra__g_r` | words that fit the blanks (`_`, `?` or `.`) |
| `:reverse text` | reverses text (`camel` → `lemac`) |

The word tools use `/usr/share/dict` and any lists in `~/.local/share/newbar/words/` (one
word per line, so other languages can be added).

</details>

<details>
<summary><b>Capture: screenshots and recordings</b></summary>

`ipc call capture screenshot` dims the screen over a frozen picture of it:

- **Region**: drag an area. Drag inside it to move it, or drag its edges to resize it.
- **Window** (Hyprland): click a window to pick it.
- **Screen**: the whole monitor.

Press Capture (or Enter, or double-click) to take it. Keys: `1 2 3` pick the mode, Tab
switches between screenshot and recording, Esc closes.

**Markup** (screenshots without a delay): Select, Pen, Marker, Arrow, Box, Text, Blur and
Pixelate. There are seven colours and three sizes, which also set the blur strength.
Undo is Ctrl+Z, Redo is Ctrl+Y or Ctrl+Shift+Z, and Clear removes everything. Marks are
saved at the picture's full resolution.

**Read text**: turn it on in the bar and capture. The text in the area goes to the
clipboard. This needs `tesseract`.

**After a screenshot** a toast shows the picture, with Read text, Open, Folder and Delete.

**Recordings** use `wf-recorder`, `wl-screenrec` or `gpu-screen-recorder` (whichever is
installed, or the one set in `:settings`). They're saved to `Videos/Recordings`. A red timer
pill in the bar shows while recording, and clicking it stops the recording. The **Audio**
button picks desktop sound and/or the microphone. With gpu-screen-recorder you can also pick
single apps. If a recording fails, the recorder's output is in `~/.cache/newbar/recorder.log`.

Screenshots go to `Pictures/Screenshots` and/or the clipboard. **Recent** lists the newest
captures.

</details>

<details>
<summary><b>Overview</b></summary>

A strip of workspaces along the top ("All workspaces" first), with the windows of the chosen
one in a grid below.

- Arrow keys and Tab move between windows, and Ctrl+↑/↓ (or PgUp/PgDn) change workspace.
- Enter or a click focuses a window. Esc or a click outside closes the overview.
- Type to search windows by title or app.
- Delete, Ctrl+W, a middle click or the × button closes the selected window.
- Drag a window onto a workspace in the strip to move it there.
- Ctrl+M (or the chip by the search bar) shows only the current monitor.

Previews use Hyprland's window capture. Where that isn't available, the app icon is shown
instead.

</details>

<details>
<summary><b>Lock screen and auto-lock</b></summary>

`ipc call lock lock` locks the screen. The password is checked through PAM (`pam/password.conf`).
While music plays, the lock screen shows a large player card. With Kaiku's timed lyrics,
the lines appear under the controls and the words light up as they're sung.

The screen also locks by itself after 10 minutes idle (`:settings` → Auto-lock, 0 turns it
off). It only locks: it never suspends or turns the screen off. A video that keeps the
screen awake also stops it from locking.

</details>

<details>
<summary><b>Notifications</b></summary>

NewBar is the notification daemon, so turn off any other (mako, dunst, swaync). Toasts
appear under the bar, and everything lands in the control center, grouped by app. Hover a
notification and use the bell-off button to mute that app. Unmute it from the "Muted" chip.
The History chip lists the last 200 notifications.

</details>

<details>
<summary><b>Media and lyrics</b></summary>

The player pill opens the media panel, with a cava visualiser. When the player is
[Kaiku](https://github.com/Su0pp/Kaiku), the panel widens to show the full lyrics. The current line is
enlarged, and the words light up as they're sung when the lyrics have word timings. Scroll
to read ahead, or click a line to jump the song to it. The bar pill, the control center player
and the lock screen can show the current line too (`:settings`).

The players can take their colours from the album cover (`:settings` → "Players: cover
colours").

</details>

<details>
<summary><b>Night mode</b></summary>

The night mode tile uses `hyprsunset`. It turns on at sunset and off at sunrise, worked out
from the latitude and longitude in `:settings` (the default is Helsinki, so set your own).
Switching it by hand holds until the next sunset or sunrise.

</details>

## niri

NewBar detects niri at start-up (`NIRI_SOCKET`) and talks to it through `niri msg --json`.
Everything the shell asks of the compositor goes through `services/Compositor.qml`. On niri:

- Workspaces are numbered per monitor.
- Popups close on a click elsewhere through a click catcher (niri has no focus grab).
- Night mode uses `gammastep`, or `wlsunset` if that is missing.
- Wallpapers: hyprpaper is started with its own config in `~/.local/state/newbar/`.
- The capture tool has no Window mode, and the overview shows app icons instead of previews.

## Project layout

```
shell.qml        entry point, wiring only
Theme.qml        colours, shapes, type, motion
bar/             the bar and its pills
popups/          control center, launcher, overview, capture tool, media panel,
                 calendar, audio, tray menu, wallpaper switcher, toasts, OSD
lock/            lock screen
components/      shared pieces (buttons, cards, chips, sliders, annotation layer)
services/        state and system access (audio, network, notifications, clipboard,
                 capture, lyrics, settings...)
pam/             PAM service for the lock screen
```

## Troubleshooting

- **Run it from a terminal** (`qs -c NewBar`) to see the log. Missing programs are listed
  there at start-up.
- **"Quickshell was built against Qt …"**: Qt was updated without rebuilding Quickshell.
  Reinstall or rebuild the Quickshell package.
- **The capture overlay shows up in screenshots**: add the `no_anim` layer rule from
  [Installation](#recommended-hyprland-rules) to the Hyprland config.
- **gpu-screen-recorder (Flatpak) fails to record**: in `:settings`, turn on "Capture:
  gpu-screen-recorder uses the screen-share portal" to let the portal pick what to record.
- **No word tools**: install the `words` package, or put a word list in
  `~/.local/share/newbar/words/`.

## Contributing

Issues and pull requests are welcome. Some notes on the code:

- Keep all colours, radii, fonts and timings in `Theme.qml`.
- System access belongs in `services/` where possible; UI files mostly read state from
  services.
- Slow work (big lists, image processing, file scans) should run in an external process
  (`Process`) so the UI doesn't freeze.
- New settings go in `services/Config.qml`, which puts them on the `:settings` page
  automatically.

## License

NewBar is free software: you can redistribute it and/or modify it under the terms of the
[GNU General Public License](LICENSE) as published by the Free Software Foundation, either
version 3 of the License, or (at your option) any later version.

It is distributed in the hope that it will be useful, but WITHOUT ANY WARRANTY; without even
the implied warranty of MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
[LICENSE](LICENSE) file for details.
