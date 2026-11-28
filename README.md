<h1 align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="branding/shoji/lockup-dark.svg">
    <img alt="Kumiko" src="branding/shoji/lockup-light.svg" width="360">
  </picture>
</h1>

**Workspaces for the [Omarchy](https://omarchy.org) bar, the way YASB and
komorebi do them on Windows:** named workspaces with an icon for every app,
a layout button of their own, Grid, Columns and Rows beside Omarchy's
layouts, and patterns that open a workspace's apps for you.

![Kumiko on Omarchy's Tokyo Night theme: named workspaces with their app icons on the bar, and the layout menu open on workspace Code, which is in Grid with Neovim, Ghostty, Files and Chrome](media/hero.png)

Kumiko takes the place of Omarchy's workspaces widget. Name your workspaces
(Main, Web, Code), see what's open on each at a glance, pick a layout from a
menu instead of cycling with Super+L, and save a workspace's arrangement so
it opens the same way tomorrow. (Kumiko is the Japanese craft of fitting
thin strips of wood into lattices without nails. This one fits windows.)

Based on [Konospaces](https://github.com/xvvhang/omarchy-konospaces-plugin)
by Alec Xu, which is derived from Omarchy's own workspaces widget.

![A first visit to workspace Code: its pattern starts Neovim, Ghostty, Files and Chrome, and each lands in its own tile of a Grid while Omarchy's on-screen display shows the progress](media/pattern.gif)

## What you get

- **Patterns: a workspace that sets itself up.** Arrange a workspace once
  and save it as a pattern: its layout, its sizes and the app in each
  place. Assign it to a workspace and it opens there on your first visit
  after logging in, every visit, at login, or only when you ask. Missing apps are
  started and each lands in its own place (straight into its tile in Grid,
  Columns and Rows); apps already there stay; nothing is ever closed. See
  [Patterns](#patterns) for the details.
- **Keep an app on its workspace.** Every Chrome window on Web, every
  terminal on Code: wherever you start the app, its new windows open on its
  workspace, and take you there or arrive quietly, your choice. Set it per
  app on a pattern's page in the settings ("Keep Google Chrome here"), for
  the apps of a pattern assigned to that workspace.
- **More tiling layouts.** Grid, Columns and Rows, next to Tiling, Master,
  Monocle, Scrolling and Floating, all in one menu on the layout button.
  Super+arrows move focus and Super+Shift+arrows move windows, as usual,
  and Super+minus / Super+equals resize them, like Omarchy's own resize
  keys.
  (Optional, one step: [Grid, Columns and Rows](#optional-grid-columns-and-rows).)

  ![Workspace Code going through Tiling, Master, Monocle and Scrolling, then the layout menu, then Grid, Columns and Rows, and a tile in Grid made wider and taller with the keyboard](media/layouts.gif)

- **Named workspaces, with an icon for every app on them.** The names are
  Hyprland's own workspace names, so every other tool sees them too:
  `hyprctl`, Alt+Tab switchers, taskbars like
  [Transom](https://github.com/cwilliams5/omarchy-transom). Super+1
  to Super+9 still work as always. Each monitor's workspaces have names of
  their own. Optionally, a click on an icon goes straight to that window.

  <img alt="Kumiko's part of the bar, close up: the layout button showing Grid, then Main, Web, Code, Media and Notes, each with its app icons, Code in a pill" src="media/bar.png" width="560">

- **A layout button of its own.** Clicking a workspace only ever switches
  to it (Omarchy 4.5 cycles the layout when you click the workspace you're
  already on, easy to do by accident). The button opens the layout menu,
  or cycles like Super+L if you prefer. Each workspace keeps its layout
  across restarts, in Omarchy's own files, so Super+L and Kumiko always
  agree.
- **Your look.** Names, icons or both; the workspace in view as a pill, a
  fill, an outline or bold; icons in true colour, grayscale or the theme's
  accent; empty workspaces shown or not; the layout button on either side.
  It follows your Omarchy theme.

  ![The workspace picker configured ten ways: names and icons in a pill, numbers and icons, names only, icons only, number and name outlined, filled with grayscale icons, bold with theme-coloured icons, icons on the workspace in view only, only workspaces in use, and the layout button on the right as text](media/picker.gif)

  ![Kumiko's bar in seven Omarchy themes: Tokyo Night, Ristretto, Matte Black, Hackerman, Lumon, Ethereal and Catppuccin Latte, the workspace in view in each theme's accent](media/themes.png)

- **Settings in a panel, or a file.** Right-click Kumiko for its settings:
  your workspaces and their names and patterns up front, the look behind
  summary rows. Every setting also lives in `~/.config/omarchy/kumiko.json`,
  which you can edit by hand and keep in your dotfiles.

  ![Kumiko's settings panel: the main page with workspaces, names and patterns, and the page of the pattern Code: when it opens, what happens to windows already there, apps open elsewhere, and which apps are kept on the workspace](media/settings.png)

- **Commands for keys of your own.** Kumiko takes no keys from Omarchy.
  It gives commands to bind the keys you like: the layout menu, open or save
  this workspace's pattern, open a pattern by name. See [Keys](#keys).

## Install

```bash
omarchy plugin add https://github.com/cwilliams5/omarchy-kumiko --enable
```

When it asks where on the bar to put it, keep **left** (the default):
Kumiko takes the place of Omarchy's workspaces widget there (turning it off
brings Omarchy's back). Right-click it for its settings: workspace names,
what each workspace shows, and patterns. Click the layout button for the
layout menu.

Then, optionally, the extra layouts (Grid, Columns and Rows): one command,
in [Optional: Grid, Columns and Rows](#optional-grid-columns-and-rows).

**Dependencies:** none beyond Omarchy 4.5 (Hyprland 0.56 with its Lua
config, Quickshell, and `jq`, which Omarchy ships). Only for development:
`node`, `lua`.

**What it changes:** only its own settings file,
`~/.config/omarchy/kumiko.json`, and Omarchy's layout file for a workspace
when you pick its layout (as Super+L does), plus a few small runtime files
for the session. It never edits your Hyprland config or `shell.json`. The optional layouts' `install.sh` adds one marked
block to `~/.config/hypr/hyprland.lua` and a link beside it, only when you
run it, and `uninstall.sh` takes them out again. While it runs, Kumiko adds
window rules and workspace names to Hyprland (never to its config files)
and takes the rules back when it's turned off (a name stays on a workspace
that exists until it closes).

## Uninstall

If you installed the extra layouts, take them out first (removing the plugin
deletes this script):

```bash
~/.config/omarchy/plugins/io.github.cwilliams5.kumiko/uninstall.sh
```

Then:

```bash
omarchy plugin remove io.github.cwilliams5.kumiko
```

Omarchy's own workspaces widget comes back. Then, to forget your names and
patterns too: `rm ~/.config/omarchy/kumiko.json`. A workspace left on Grid,
Columns or Rows falls back to Hyprland's default layout. (Removed without
`uninstall.sh`, the layouts stay loaded until Hyprland next reloads, and the
line left in `hyprland.lua` then does nothing.)

## Resources

Kumiko is event-driven: nothing polls and nothing runs between events. On a
laptop over two minutes of normal use it started no process, the NVIDIA GPU
stayed asleep, and the whole Omarchy shell (every plugin, not Kumiko alone)
used 1.2% of one core. Switching workspace starts no process and changes
nothing in Hyprland (it only reads); a window opening redraws only its own
icon.

**Tested with** Omarchy 4.5.0, Hyprland 0.56.2, Quickshell 0.3.2, Qt 6.12, on
a 2x-scaled laptop screen and a second virtual monitor.

## Known limits

- **A window moved into a pattern may not fill its tile** (a strip of
  wallpaper beside it) until it's resized. That's a Hyprland 0.56.2 bug,
  fixed for Hyprland 0.57. By default a pattern starts a fresh window rather
  than moving one, so it rarely shows.
- **Dragging a window's edge doesn't resize Grid, Columns or Rows:** use
  Super+minus / Super+equals (with Shift for height).
- **A pattern on a floating workspace** brings back its apps, not where each
  window sat: Omarchy places floating windows itself.
- **While a pattern opens,** a window of one of its apps that you open
  yourself goes to its place too (a window rule by app can't tell them
  apart), until the pattern's own windows have come (at most 30 seconds).
- **Without the extra layouts' module,** Kumiko gives Hyprland its names and
  keep-here rules again after every config reload, which empties
  `hyprctl configerrors`. Install the module to avoid it.
- The settings panel's explanations are in English (the rest of Kumiko is
  in English and Simplified Chinese), and its name fields take typed keys,
  not an input method: type Chinese names in the settings file.
- **With the layout button set to cycle** (`layoutClick: cycle`), there's no
  menu click to save a pattern: bind `omarchy-shell kumiko layoutMenu` to a
  key (see [Keys](#keys)).

## Built on

- [Konospaces](https://github.com/xvvhang/omarchy-konospaces-plugin) by Alec
  Xu (MIT): the code Kumiko is forked from: per-window icons, the separate
  layout button, per-monitor labels.
- [Omarchy](https://omarchy.org)'s workspaces widget (MIT), which Konospaces
  is derived from; Omarchy's layout modes, workspace blocks, on-screen
  display and UI kit, which Kumiko uses as they are.
- [Hyprland](https://hyprland.org) and its Lua layouts;
  [Quickshell](https://quickshell.org).
- [komorebi](https://github.com/LGUG2Z/komorebi) and
  [YASB](https://github.com/amnweb/yasb), the Windows tools whose workflow
  Kumiko brings to Omarchy (ideas only, no code).

---

The rest of this page is the reference.

## Patterns

A pattern is a workspace's arrangement, saved to open again: its layout, its
sizes, and the app in each place. Arrange a workspace, then choose **Save as
a pattern…** in the layout menu (click the layout button). Open one from the
same menu, or assign it to a workspace in Kumiko's settings (right-click
Kumiko). Each pattern opens by itself the first time you go to its
workspace in a session, every time, at login, or only when you ask.

- **Missing apps are started.** In Kumiko's own layouts each lands straight
  in its place (the others wait as empty tiles); in Hyprland's, a few swaps
  put them in order at the end. Omarchy's on-screen display shows the
  progress.
- **An app already open on another workspace** gets a fresh window (or is
  moved, or left: your choice, per pattern), except apps that only ever have
  one window, like Signal, which are moved. Kumiko learns which those are
  (started again, they only raise the window they have). A window Kumiko
  has nothing to start for (no app entry: a game, an AppImage, something
  started from a terminal) is left where it is, unless the pattern says
  "Move it here".
- **Nothing is ever closed,** and nothing is taken from another workspace
  unless the pattern asks; a window of yours in one of the pattern's places
  gives way to it, on the same workspace. When it opens by itself on a
  workspace that already has windows, a pattern fills in what's missing,
  goes ahead only if those windows are all its own apps, or opens only on an
  empty workspace (your choice); opened by hand, it always fills in.
- **Keep here:** an app of a pattern can be kept on its workspace: its new
  windows open there wherever you start them, following you there or
  quietly.

## Keys

The bar widget binds no keys: Omarchy's are yours. (The optional layouts
add resize keys beside Omarchy's own, acting only on those layouts.)
Kumiko gives commands to bind the keys you like, in
`~/.config/hypr/bindings.lua`, the way Omarchy adds user keys. For example:

```lua
o.bind("SUPER + ALT + M", "Layouts and patterns", "omarchy-shell kumiko layoutMenu")
o.bind("SUPER + ALT + O", "Open this workspace's pattern", "omarchy-shell kumiko openAssigned")
o.bind("SUPER + ALT + SHIFT + O", "Save this workspace's pattern", "omarchy-shell kumiko saveAssigned")
o.bind("SUPER + ALT + P", "Open the Music pattern here", "omarchy-shell kumiko openPattern 'Music'")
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
command for it; quote a name with spaces (`openPattern 'Deep work'`).

With the optional layouts, in Grid, Columns and Rows:

| Keys | What they do |
|---|---|
| Super + minus / equals | Make the focused tile narrower / wider |
| Super + Shift + minus / equals | Shorter / taller |
| with Alt / with Ctrl | In small / large steps |

## Settings

All in `~/.config/omarchy/kumiko.json`, and all but `windowNameMaxWidth` in
the settings panel (right-click Kumiko). Sizes are in Omarchy's spacing
units. Workspace and pattern names must be unique, may not hold quotes or
backslashes, and may not start with a digit, `+`, `-` or `~` (Hyprland would
read them as a workspace number).

| Setting | Default | What |
|---|---|---|
| `names` | none | Workspace names by number: `{ "1": "Main" }`. A second monitor's workspaces are 11-20. |
| `workspacesShown` | `upTo` | `upTo`: workspaces 1 to `slots` always show, empty or not. `inUse`: only those with windows, and the one in view. |
| `slots` | `5` | How many `upTo` shows (0 to 10). |
| `chipShows` | `both` | What a workspace shows: `both` (name and windows), `name`, `windows`. |
| `windowsAs` | `icons` | Windows as app `icons` or app `names`. |
| `showNumber` | `false` | A named workspace's number before its name: "1 Main". |
| `activeStyle` | `pill` | The workspace in view: `pill`, `fill`, `outline` or `bold`. |
| `hoverHighlight` | `true` | A faint fill under the pointer. |
| `tooltips` | `true` | Tooltips for workspaces and the layout button. |
| `specialWorkspaces` | `none` | Chips for the scratchpad, Quake console and other special workspaces: `both` (glyph and icons), `icons`, `none`. |
| `layoutButtonSide` | `left` | The layout button's side of the workspaces. |
| `layoutButtonShows` | `icon` | The layout's `icon`, its name (`text`), or `both`. |
| `layoutClick` | `menu` | A left-click on the layout button opens the `menu`, or `cycle`s like Super+L. |
| `iconsShown` | `unminimized` | Which windows get an icon: `all` (minimized ones faded, on the workspace they came from), `unminimized`, or each workspace's `active` window. |
| `iconsOn` | `all` | Which workspaces show icons: `all`, the one in view (`active`), the others (`inactive`). |
| `iconSort` | `launch` | Icon order: as the windows opened (`launch`), by app name (`alpha`), most `recent`ly used first. |
| `iconColour` | `activeWindow` | Which icons are in colour: the focused window's (`activeWindow`), the workspace in view's (`activeWorkspace`), or `all`. The rest take the bar's text colour. |
| `colourType` | `true` | What "in colour" means: `true` colour, `grayscale`, or the `theme`'s accent. |
| `focusedTrueColour` | `false` | The focused window's icon in true colour whatever the two above say. |
| `dimIcons` | `allButActive` | Faded icons: all but the focused window's, those on workspaces not in view (`inactiveWorkspaces`), or `none`. |
| `iconClickFocusesWindow` | `false` | A click on an app icon focuses that window, instead of acting like a click on its workspace. |
| `iconSize` | `16` | App icon size (10 to 32). |
| `iconSpacing`, `workspaceSpacing`, `chipPadding`, `labelGap` | `4`, `2`, `5`, `4` | Space between icons, between workspaces, inside a workspace's edges, between a name and its icons. |
| `pillPadding` | `0` | How far the highlight reaches past a workspace's sides, for a roomier pill without spreading the bar. |
| `windowNameMaxWidth` | `100` | How wide a window's name may get with `windowsAs: names`. |
| `patterns`, `assign` | none | Your patterns, and the workspace each is assigned to (made in the settings panel or the layout menu). |
| `oneWindowAlways`, `oneWindowNever` | none | Apps you've marked as only ever having one window (moved, never started again), or never. |
| `oneWindowApps` | none | Apps Kumiko learned have only one window. |
| `oneWindowDetect`, `oneWindowSeconds`, `oneWindowRemember` | `true`, `6`, `true` | Whether Kumiko learns them, how long it waits for a new window before deciding, and whether it remembers. |

A file Kumiko can't read is never overwritten: saving pauses, and the layout
button's tooltip and a notification say what's wrong. Keys Kumiko doesn't
know are kept as they are.

## Turning it off

`omarchy plugin disable io.github.cwilliams5.kumiko` (or Omarchy's plugin
settings) turns Kumiko off and brings Omarchy's own workspace widget back.
(Dragging the widget off the bar removes it without bringing the stock one
back.) Kumiko takes back the window rules and names it added (keep here,
and an opening's; with the optional module, about 20 seconds later, so a
shell restart doesn't undo and redo them; with two monitors, once it's gone
from both bars), and Omarchy's layout settings stay as they are. What
lingers: workspace names stay on workspaces that exist until they close or
Hyprland restarts; a disabled (not removed) plugin's folder is still there,
so the optional Grid, Columns and Rows module and its resize keys stay
loaded until you run `uninstall.sh` or remove the plugin; Kumiko's small
runtime files stay until you log out; and a workspace left on Grid, Columns
or Rows falls back to Hyprland's default layout once the module is gone.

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
nothing). The layout menu then offers Grid, Columns and Rows; Super+arrows
and Super+Shift+arrows move focus and windows as usual, and the resize keys
above size the tiles.

## Developing

The tests need nothing on screen: `for t in tests/test_*.js; do node "$t"; done`,
`lua tests/layouts.test.lua`, and `tests/widget.test.sh`, which runs the real
widget offscreen against a hidden nested Hyprland (about eight minutes).
`CLAUDE.md` has the rules, how it all works, and the platform facts it
depends on.

## License

MIT. See [LICENSE](LICENSE).
