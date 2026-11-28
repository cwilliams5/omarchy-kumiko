<h1 align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="branding/shoji/lockup-dark.svg">
    <img alt="Kumiko" src="branding/shoji/lockup-light.svg" width="360">
  </picture>
</h1>

Workspaces for the Omarchy bar: names, app icons, a layout button, more tiling
layouts, and patterns (saved workspace arrangements).

**In development.** Kumiko is a hard fork of
[Konospaces](https://github.com/xvvhang/omarchy-konospaces-plugin) by Alec Xu
(MIT), which is derived from Omarchy's own workspaces widget.

## Install

```bash
omarchy plugin add https://github.com/cwilliams5/omarchy-kumiko --enable
```

Kumiko takes the place of Omarchy's workspaces widget on the bar (turning it
off brings Omarchy's back). Right-click it for its settings: workspace names,
what each workspace shows, and patterns. Click the layout button for the
layout menu. Its settings live in `~/.config/omarchy/kumiko.json`, which you
can also edit by hand.

The extra layouts (Grid, Columns and Rows) take one more step: see
[Optional: Grid, Columns and Rows](#optional-grid-columns-and-rows).

**Dependencies:** none beyond Omarchy 4.5 (Hyprland 0.56 with its Lua
config, Quickshell).

## Patterns

A pattern is a workspace's arrangement, saved to open again: its layout, its
sizes, and the app in each place. Arrange a workspace, then choose **Save as
a pattern…** in the layout menu (click the layout button). Open one from the
same menu, or assign it to a workspace in Kumiko's settings (right-click
Kumiko). Each pattern opens by itself the first time you go to its
workspace in a session, every time, at login, or only when you ask. Missing
apps are started (in Kumiko's own layouts they land straight in their
places; in Hyprland's, a few swaps put them there at the end); an app already
open on another workspace gets a fresh window (or is moved, or left: your
choice), except apps that only ever have one window, like Signal, which are
moved; Kumiko learns which those are (started again, they only raise the
window they have). A window Kumiko has nothing to start for (no app entry: a
game, an AppImage, something started from a terminal) is left where it is. Nothing is ever closed, and nothing is
taken from another workspace unless the pattern asks; a window of yours in
one of the pattern's places gives way to it, on the same workspace. An app
can also be kept on its pattern's workspace: its new windows open there.
Omarchy's on-screen display shows the progress. On a floating workspace a
pattern brings back its apps, not where each window sat (Omarchy places
floating windows itself).

## Keys

The bar widget binds no keys: Omarchy's are yours. (The optional layouts
below add resize keys beside Omarchy's own, acting only on those layouts.)
Kumiko gives commands to bind the keys you like, in
`~/.config/hypr/bindings.lua`, the way Omarchy adds user keys. For example:

```lua
o.bind("SUPER + ALT + M", "Layouts and patterns", "omarchy-shell kumiko layoutMenu")
o.bind("SUPER + ALT + O", "Open this workspace's pattern", "omarchy-shell kumiko openAssigned")
o.bind("SUPER + ALT + SHIFT + O", "Save this workspace's pattern", "omarchy-shell kumiko saveAssigned")
o.bind("SUPER + ALT + 1", "Open the Music pattern here", "omarchy-shell kumiko openPattern Music")
```

| Command | What it does |
|---|---|
| `omarchy-shell kumiko layoutMenu` | Opens the layout menu: layouts, and patterns to open or save |
| `omarchy-shell kumiko settings` | Opens Kumiko's settings |
| `omarchy-shell kumiko openAssigned` | Opens the pattern of the workspace in view |
| `omarchy-shell kumiko saveAssigned` | Saves the workspace in view into its pattern (with none, a new one named after the workspace, assigned to it) |
| `omarchy-shell kumiko openPattern <name>` | Opens that pattern on the workspace in view |
| `omarchy-shell kumiko savePattern <name>` | Saves the workspace in view as that pattern |

Each acts on the focused monitor. A pattern's page in the settings shows the
command for it.

## Known issues

- **A window moved into a pattern may not fill its tile** (a strip of the
  wallpaper beside it) until it's resized. That's a Hyprland 0.56.2 bug,
  fixed for Hyprland 0.57. By default a pattern starts a fresh window rather
  than moving one, so it rarely shows.

## Turning it off

`omarchy plugin disable io.github.cwilliams5.kumiko` (or Omarchy's plugin
settings) turns Kumiko off and brings Omarchy's own workspace widget back.
(Dragging the widget off the bar removes it without bringing the stock one
back.) Kumiko takes back the window rules and names it added (keep here,
and an opening's; with the optional module, about 20 seconds later, so a
shell restart doesn't undo and redo them; with two monitors, once it's gone
from both bars), and Omarchy's layout settings stay as they are. Without the optional module, Kumiko gives Hyprland its names and
keep rules again after every Hyprland config reload; each time that empties
`hyprctl configerrors` (an eval does), so a check of the config's errors
made a second later reads clean: install the module to avoid it. What lingers:
workspace names stay on workspaces that exist until they close or Hyprland
restarts; a disabled (not removed) plugin's folder is still there, so the
optional Grid, Columns and Rows module and its resize keys stay loaded until
you run `uninstall.sh` or remove the plugin; Kumiko's small runtime files
stay until you log out; and a workspace left on Grid, Columns or Rows falls
back to Hyprland's default layout once the module is gone.

## Optional: Grid, Columns and Rows

The bar widget works on its own. Kumiko's extra layouts run inside Hyprland,
which a plugin can't set up by itself, so they take one step:

```sh
~/.config/omarchy/plugins/io.github.cwilliams5.kumiko/install.sh
```

It links `~/.config/hypr/kumiko.lua` to the plugin and adds one guarded line
to `~/.config/hypr/hyprland.lua` (if the plugin is ever removed, the line does
nothing). `uninstall.sh` takes both out again. Neither reloads Hyprland while
Omarchy has its reloads paused (during an update). Run `uninstall.sh` before
`omarchy plugin remove`, which deletes it (the line left behind does
nothing). The layout menu then offers
Grid, Columns and Rows; Super+arrows and Super+Shift+arrows move focus and
windows as usual, and Super+minus / Super+equals resize them.
