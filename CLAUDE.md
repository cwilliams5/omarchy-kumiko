# CLAUDE.md: Kumiko

For an agent (or the maintainer, months later) picking this up with no memory
of how it was built. Read this first. Then read `docs/PLAN.md` (what's left,
the decisions not to reopen, the review findings already accepted), `README.md` (what users see) and `branding/BRANDING.md` (the
name, logo and palette). The reasons below matter as much as the rules.

This file becomes public with the repo: no personal details, nothing about
Cody's work setup.

## Status (2026-11-27)

In development, **installed and in daily use on Cody's bar** (since
2026-11-24, in place of Omarchy's workspace widget): names, icons, the
layout button and menu, Grid/Columns/Rows, patterns, the settings panel, all
passed by his manual tests (2026-11-25). The strict review is done (five
rounds; the last two found no critical or high, and every planted mutation
is killed), and its cost measured (no process at idle, the dGPU asleep).
**1.0.0 is public** (2026-11-27, GitHub release `v1.0.0`). **Next:** the
Omarchy marketplace submission (go-public stage 5), then its review.

Tests: `for t in tests/test_*.js; do node "$t"; done` (7 suites),
`lua tests/layouts.test.lua` (156), `tests/install.sh` (30),
`tests/widget.test.sh` (366, about 8 minutes), `tests/layouts.nested.sh`
(26: Grid's focus, swap and reload in a nested Hyprland, about a minute).
`tests/mutations.md`: the planted regressions each round re-runs.

## What Kumiko is

Kumiko replaces Omarchy's workspaces widget on the bar, to give Omarchy what
Cody had on Windows with YASB (a bar) and komorebi (a tiling window manager):

1. **Named workspaces** (Main, Media, Com, ...) shown on the bar.
2. **App icons** for the windows on each workspace.
3. **A separate layout button**, so clicking a workspace only switches to it
   (Omarchy 4.5 cycles the layout when you click the workspace you're on,
   which is easy to do by accident). Each workspace's layout is remembered
   across restarts.
4. **More tiling layouts:** Hyprland's dwindle (BSP), master, scrolling and
   monocle, plus Grid, Columns and Rows from an optional Lua module.
5. **Patterns:** a workspace's arrangement (layout, spacing, the app in each
   place) saved by capture, assigned to a workspace, opened on first visit,
   at login or on demand; apps can be kept on their workspace
   (`docs/PATTERNS.md`).
6. **Names other programs can see:** the names are Hyprland's own workspace
   names, so Transom, Latch, `hyprctl` and any other tool read them.

It is not a tiling window manager. Hyprland does the tiling; Kumiko adds a
few layouts, a bar, and launching. The widget never edits the user's
Hyprland config or `shell.json` (the optional `install.sh`, run by the user,
adds one guarded block), and takes no keys away from Omarchy.

## The people and the projects around it

- **Maintainer: Cody** (GitHub `cwilliams5`). Came to Linux from Windows and
  knows Windows deeply. Explain Linux things plainly, with Windows
  comparisons where they help. Cody reviews anything outward-facing
  (publishing, posting, filing upstream) before it happens, and writes any
  upstream bug report in his own words.
- **Sister projects** (read their CLAUDE.md for interactions):
  - **Transom** (`cwilliams5/omarchy-transom`), the bottom taskbar: already
    reads `workspace.name` (`TasksModel.js:184`), so Kumiko's names reach it.
  - **Latch** (`cwilliams5/omarchy-latch`), Alt+Tab: shows Hyprland's
    workspace names in Super+Tab and its workspace views since Latch
    93700f0 (Alt+Tab rows always did). Latch owns Alt+Tab: never bind it.
  - **Legend** (`cwilliams5/omarchy-legend`) owns Super+H. **Sash**
    (`cwilliams5/omarchy-sash`) maximizes windows on Omarchy's floating
    workspaces, so floating must stay Omarchy's own mode.
- **On Cody's laptop:** a working copy of this repo; installed
  with `omarchy plugin add` from the private repo, so the live folder
  `~/.config/omarchy/plugins/io.github.cwilliams5.kumiko` is a plain git clone
  (never commit in it). His dotfiles (a chezmoi repo) track it in
  `plugins.yaml`, his settings in `kumiko.json`, the Lua block in
  `hyprland.lua` and the `kumiko.lua` link (`symlink_kumiko.lua.tmpl`); after
  he changes settings, `chezmoi re-add ~/.config/omarchy/kumiko.json` and
  commit per that repo's CLAUDE.md.
- **Origin:** a hard fork of **Konospaces** by Alec Xu
  (`xvvhang/omarchy-konospaces-plugin`, MIT, forked at `ef08005`,
  2026-11-19), itself derived from Omarchy's `omarchy.workspaces`. The full
  history is kept; the original is the git remote `original`. It was chosen
  after a review of 44 workspace plugins (2026-11-24) as the only one with
  per-window icons and a separate, Omarchy-native layout button.

## Identity

- Name: Kumiko. Repo: `cwilliams5/omarchy-kumiko`.
- Ids:
  - plugin id `io.github.cwilliams5.kumiko`
  - settings file `~/.config/omarchy/kumiko.json` (hand-editable, so dotfile
    managers can track names and patterns)
  - IPC target `kumiko` (plus `omarchy.workspaces`, which Super+L refreshes)
  - log prefix `Kumiko`
  - Lua module: `hypr/kumiko.lua`, global `kumiko`, layouts named
    `lua:kumiko-grid`, `lua:kumiko-columns`, `lua:kumiko-rows`
- Version: 1.0.0, the first public release (2026-11-27); numbering restarted
  from Konospaces' 1.4.3 (a different product). Tag `v1.0.0`.
- Branding: `branding/` (`python3 branding/build.py` regenerates it). See
  BRANDING.md for words to avoid in later renames.

## Layout

The repo root is the plugin's folder (Omarchy installs it as a clone), kept
short so the README comes up fast on GitHub: the plugin's code is in `src/`
(the manifest's entry point is `src/Workspaces.qml`; `bin/`, `i18n/` and
`shaders/` sit beside the QML that finds them by relative path), everything
else in a folder of its own. `hypr/kumiko.lua` stays at the root: installed
links (`install.sh`, the maintainer's dotfiles) point there.

```
manifest.json              plugin manifest (bar-widget; clonedFrom omarchy.workspaces)
install.sh, uninstall.sh   link hypr/kumiko.lua and add/remove its hyprland.lua block
hypr/kumiko.lua            the optional Lua layouts (Grid, Columns, Rows) + resize binds
src/Workspaces.qml         the widget: layout button, workspace chips, events, actions
src/WorkspaceChip.qml      one workspace: label, icons, highlight, hover
src/AppIcon.qml            one app icon: true colour, grayscale, theme or plain; faded
src/PatternEngine.qml      patterns: save, open (plan, claims, launch, arrange), keep rules, first visits
src/PatternModel.js        pure pattern decisions: capture, plan, arrange, keepRules (tested)
src/SettingsStore.qml      kumiko.json: read, watch, re-read before save, problems
src/Settings.js            pure settings: spec, read, the edits a save applies
src/WorkspaceModel.js      pure policy: grouping, labels, block file, every
                           dispatch Kumiko sends, luaQuote, bounded (tested)
src/Live.js                the widgets alive in this shell (last one leaving)
src/ApplicationResolver.qml  window → desktop entry → icon
src/ApplicationIdentity.js pure identity policy, PID fallback matching (tested)
src/LayoutButton.qml       the layout button (two instances, left/right; one shows)
src/LayoutMenu.qml         the layout button's dropdown
src/SettingsPanel.qml      Kumiko's settings on right-click
src/NameField.qml, Stepper.qml   text and number inputs without native fields
src/MinimizedStrip.qml     Omarchy 4.5 minimized windows, inline
src/bin/kumiko-layout      sets a workspace's layout through Omarchy's own mode
src/shaders/               icon shaders (.frag source + compiled .qsb, provenance
                           in its README): monochrome (plain), tint (grayscale, theme)
src/i18n/                  en, zh-CN strings
tests/test_*.js            unit tests (node); test_dispatch.js runs dispatches
                           in a real Lua against a recording stand-in;
                           test_rig.js checks media/make/rig.sh stop ends
                           only the rig's processes (by scratch HOME)
tests/layouts.test.lua     the layout math and wiring in real Lua
tests/layouts.nested.sh    Grid in a nested Hyprland: focus, swap, a reload
tests/install.sh           the installer round trip + the block in a nested Hyprland
tests/widget.test.sh       the real widget offscreen against a nested Hyprland
tests/nested.sh            a hidden nested Hyprland (scratch HOME, private bus)
tests/nested-bus.conf      its D-Bus config: a session bus that starts nothing
tests/mutations.md         the planted regressions each round re-runs
docs/PLAN.md               what's left, decisions, accepted findings
docs/PATTERNS.md           patterns: the design and as built
docs/review-notes.md       what reaches Hyprland's Lua, for the marketplace
docs/research/             the native spike (names, Lua layouts, Super keys)
docs/konospaces-testing.md Konospaces' test log (before the fork)
branding/                  logo kit; icon.svg at the root is the app tile
media/                     the README's images and GIFs; preview.png (root) is
                           the marketplace card (the hero)
media/make/bin/            pkill and killall for the shell inside the rig:
                           they reach only the rig's processes
media/make/                how they're made: rig.sh (Omarchy's real shell and
                           Kumiko in the hidden nested Hyprland, a scratch HOME,
                           an Omarchy theme), shoot.sh (the scenes), compose.sh
                           (captions, GIFs), themes.sh (the bar in seven
                           themes); nothing touches the real desktop
```

## Omarchy plugin design

Decided at setup, with Cody. The `omarchy-plugin` skill
(`~/.claude/skills/omarchy-plugin/`) has the reasons, the how-to and the
Omarchy facts behind each answer.

- **A top-bar widget? Yes, and it's the product.** Kumiko is its widget.
  Its manifest declares `omarchy.clonedFrom: "omarchy.workspaces"`, so
  Omarchy puts Kumiko in the built-in widget's place when it's enabled and
  restores the built-in when it's disabled (`PluginRegistry.qml` 514-587).
  Dragging the widget off the bar only removes it (`Bar.qml` splices the
  entry): the stock widget comes back on disable, not then. Either way the
  widget's teardown takes back the rules it added.
- **Settings live in the plugin's own file,** `~/.config/omarchy/kumiko.json`.
  The widget only views and edits it; the bar entry in `shell.json` (which
  Omarchy deletes on disable) is never read or written. (An early version copied a
  Konospaces-era entry in; removed: it could overwrite the
  file, and Kumiko's own entry never held those settings.)

## Rules that must not be broken (and why)

1. **Names are Hyprland's own names; ids stay numbers.** Every tool sees a
   real name, and Omarchy's Super+N, per-monitor blocks and layout files,
   all keyed by id, keep working. (Spike: `default_name` and rename keep
   id 3 and report "Media".)
2. **Address workspaces by id, never by name.** A bare name in a dispatcher
   only works while that workspace exists; an empty one doesn't exist until
   it's opened, and then it's "Bad workspace". `name:Media` creates a
   *different* workspace. Kumiko shows names for empty workspaces, so
   clicks go by id (Omarchy's `o.workspaces.focus(slot, monitor)`, as the
   stock widget does). Names must be unique and never look like selectors
   (numbers, `next`, `special…`, `+1`). (Spike, and the widget test.)
3. **Layout state lives only in Omarchy's own mode files**
   (`~/.local/state/omarchy/workspace-layouts/<id>.lua`, written as
   `o.workspace_mode({ workspace = "N", mode = "..." })`). Never a parallel
   store, never re-asserting rules. Two reviewed plugins wiped or clobbered
   these files, undoing every Super+L choice.
4. **No global key takeovers, and no keys of Kumiko's own** (Cody: augment
   Omarchy, never fight it). Kumiko gives commands for the user to bind
   (README "Keys"); it never registers keys from its settings. The one
   exception is the optional Lua module's resize binds: they sit beside
   Omarchy's own resize keys and act only on a Kumiko layout. A reviewed
   layout plugin unbound Omarchy's lock key and Latch's Alt+Tab.
5. **The widget never writes the user's Hyprland config or `shell.json`.**
   The Lua module loads only through a `require` line the user adds, by hand
   or by running `install.sh` (opt-in, documented, one marked block that
   `uninstall.sh` removes again, refusing one whose end line was edited away,
   and a guarded line that does nothing once the plugin is gone). Both touch
   only Kumiko's own `kumiko.lua` link, and a failed install takes back what
   it added. Reviewed plugins that edited `hyprland.lua` by
   themselves left lines behind that outlive an uninstall.
6. **Text reaches Hyprland's Lua only through `WorkspaceModel.js`, and
   leaves through its `hyprctl()`.** Omarchy 4.5's `hyprctl dispatch`/`eval`
   take Lua, window titles are set by whatever runs in the window (any web
   page), and the marketplace reviewer blocks untrusted text reaching
   Hyprland's Lua (Transom's rule 18). So: ids are numbers, addresses must
   pass `isAddress`, every string goes through `luaQuote` (one function,
   tested against a real Lua with hostile input in `test_dispatch.js`),
   names the user types are checked against an allow-list first, titles
   never go in at all, and a window class only inside a rule's `match`,
   regex-escaped then quoted (patterns, `windowRule`), or as a quoted plain
   string the Lua module compares with `==` (reserved places,
   `reserveCall`); both tested in `test_patterns.js`. Sizes go in as checked
   numbers. **No `/` ever reaches `hyprctl`** (it routes a request by
   searching the whole text for `/--batch` and the like): `luaQuote` writes
   it as `\047`, and `hyprctl()` refuses a chunk with one and pads a
   1023-byte-multiple request. Commands run as argv, never a shell
   (`test_static.js`); the one Lua built elsewhere is `src/bin/kumiko-layout`'s,
   from a number and a whitelisted mode (tested). An app a pattern starts is
   an installed desktop entry id that passed `appProblem`. Names are typed
   into `NameField.qml`, never a native text input.
   `docs/review-notes.md` is the explanation for the reviewer: keep it
   current.
7. **Event-driven, no polling, nothing per workspace switch.** A click is one
   short process (a layout pick, Omarchy's own steps in `src/bin/kumiko-layout`);
   only a pattern opening runs several in a row. Most reviewed plugins polled
   every 1 to 5 seconds all day.
8. **Custom layouts are selected as `lua:<name>`.** A plain name silently
   gives dwindle. (Spike.)
9. **Never launch test windows on a hidden workspace of the real desktop.**
   They never draw, and Hyprland shows a "not responding" dialog. Use the
   nested Hyprland (`docs/research/`), or a visible workspace after asking.
10. **Floating is Omarchy's mode, not ours.** Titlebars, the dock and Sash
    depend on it; Kumiko switches to it through Omarchy's own
    `o.workspace_mode`, never by floating windows itself.
11. **An eval or repl only to do something**. Hyprland's `eval` (and
    in Lua mode every `dispatch`) empties `hyprctl configerrors`, which
    Omarchy's own keyboard-layout check and every "reload, then check the
    errors" relies on. So never one to read state: not on a workspace switch
    (the layout comes from files and the workspace list), not to find the Lua
    module (`hyprctl binds`), not for an unrelated setting (keep rules are
    sent only when they change), not on a visit to an empty named workspace
    (names are `default_name` rules), and not after a config reload when the
    module is loaded (it re-adds the keep rules and names itself). What
    remains acts: a click, a pattern opening or saved (capture reads sizes
    with a `repl`), keep rules or names added or changed, a rename of a
    workspace that exists, and, without the module, the rules re-added after
    a reload.

## How it works, in one screen

No Python, no polling.

- **One widget per bar** (`Workspaces.qml`, a `BarWidget`). It draws a layout
  button, one chip per workspace, overlay chips (scratchpad, Quake console,
  other special workspaces) and the minimized windows inline.
- **What shows:** `WorkspaceModel.js` `partition()` takes Quickshell's
  `Hyprland.workspaces`: this monitor's occupied workspaces, the active one,
  and slots 1..`slots` of its block even when empty (setting, default 5, like
  Omarchy's widget; an empty one is a placeholder `{ empty: true }`), and the
  special workspaces open here or occupied. `label()` prints the
  monitor-local slot (1-9, 0) for a numbered workspace still called by its
  number, and Hyprland's name otherwise.
- **Monitors:** each monitor's active and special workspace come from
  Quickshell's `HyprlandMonitor.lastIpcObject`, refreshed by
  `Hyprland.refreshMonitors()` 30 ms after any workspace or monitor event.
  **Per-monitor blocks** come from Omarchy's state file, both paths (4.5's
  `monitor-workspaces`, the next release's `monitors/workspaces`, which
  wins), re-read on every refresh.
- **The layout button** shows the active workspace's mode,
  `Policy.layoutFrom`: no process and no eval. Floating from
  Omarchy's mode file or its default file (read in place by FileViews), a
  tiled layout from Hyprland's workspace list (Quickshell's
  `lastIpcObject.tiledLayout`), except that Hyprland names every Lua layout
  after the first one registered, so for those the mode file says which.
  Read again on a refresh: Kumiko answers the stock widget's IPC target,
  `omarchy.workspaces`, whose `refresh` Omarchy's layout scripts send after
  Super+L (Kumiko replaces that widget, `clonedFrom`), and on
  `configreloaded` and its own clicks. Left-click opens the layout menu
  (`LayoutMenu.qml`, Omarchy's KeyboardPanel and Button rows), or runs
  Omarchy's toggle if `layoutClick` is "cycle"; right-click opens the
  settings panel. A pick runs `src/bin/kumiko-layout <id> <mode>`: Omarchy's toggle
  steps (o.workspace_mode, its mode file, bar and dock refresh, title bars
  for floating) to a chosen mode, whitelisted, with the monitor focused
  first if needed.
- **Icons:** `ApplicationResolver.qml` maps each window (Wayland app id,
  class, initial class) to a desktop entry through `ApplicationIdentity.js`
  (exact id, `org.omarchy.*` launchers, the default terminal, Omarchy web
  app URLs, then a relaxed match). Only windows still unmatched are looked
  up by executable: one `find /proc/<pid>/exe ... -printf` call when that
  set changes, matched by path, then basename (`processMatches`). Icons
  come from `Quickshell.iconPath`. Each icon is drawn by `AppIcon.qml` in one
  of four looks: true colour, grayscale or theme accent
  (`src/shaders/tint.frag`, Transom's), or plain, the bar's text colour
  (`src/shaders/monochrome.frag`, byte-identical to a rebuild, checked
  2026-11-24), and maybe faded.
- **Which icons, in what order, how they look**: pure functions in
  `WorkspaceModel.js`: `shownWindows` (iconsShown, iconsOn, iconSort),
  `iconLook` (iconColour, colourType, focusedTrueColour), `iconDimmed`
  (dimIcons). Launch order is Hyprland's own window order; "recent" comes
  from `activewindowv2` events (`focusOrder`), then Hyprland's
  `focusHistoryID` for windows not focused since Kumiko started. With
  iconsShown "all", a minimized window (Omarchy 4.5 moves it to
  `special:minimized` with an `omarchy-minimized-from-<id>` tag) shows faded
  on its home workspace, and its icon restores it there; the rest stay in the
  strip at the end. The workspace in view is highlighted (activeStyle pill,
  fill, outline, bold) in the theme's accent, with a faint hover fill.
- **Clicks** are one `hyprctl dispatch` each, built in `WorkspaceModel.js`:
  a workspace of this monitor's block through Omarchy's own
  `o.workspaces.focus(slot, monitor)`, a guest by id, a special workspace by
  `toggle_special`, a minimized window moved back by id, focused and raised
  (as Omarchy's dock does). Several steps go as one Lua function
  (`chunk`). Every `hyprctl` call runs under `timeout`. The wheel moves
  along the row, as on Omarchy's own widget.
- **Settings** (`Settings.js` SPEC: the layout button's side, look and
  click; which workspaces show (in use only, or 1 to N); special workspace
  chips (off by default); what a workspace shows, the number with the name,
  the highlight, pill padding, hover, tooltips; the icon options; spacings;
  names; patterns, their assignments and the one-window lists and
  detection) are edited in the settings panel (`SettingsPanel.qml`:
  right-click anywhere on Kumiko, or `omarchy-shell kumiko settings` /
  `settingsAt <page>`). It has pages (main: how many workspaces show, one
  row per workspace, Patterns, and a summary row per set-and-forget group;
  the groups' pages: bar, look, icons, spacing; a workspace's; the patterns
  list; a pattern's; one-window apps), explains the
  row under the cursor at the bottom, scrolls with the cursor, and goes back
  on Esc. They live in `~/.config/omarchy/kumiko.json`,
  through `SettingsStore.qml` (file I/O, one per widget instance) and
  `Settings.js` (pure: read, and the edits a save applies). **A save is a
  list of edits** (`Settings.applyEdits`: set, remove, rename a pattern, add
  to or drop from a class list), each changing one thing, applied to the
  file's object as read from disk just before, and checked on its own, so
  nothing Kumiko doesn't understand is ever rebuilt or dropped: unknown keys,
  bad values, entries the reader refused and fields it doesn't know (inside
  places too) stay as written; the refusals are listed on the panel's main
  page. A file Kumiko can't read pauses saving and is notified once, by the
  first monitor's bar, and shown in the layout button's tooltip; a failed
  write points the file view at the file afresh, so trying again lands;
  numbers are saved once they settle;
  the file is read again before every save (except while a write of its own
  is still landing: two quick saves once lost the first), and a change that depends on the
  settings (a toggle) is computed after that read; a failed save rolls back
  and says so. `displayMode`
  (one key before the icon options) still reads as what it meant, for keys the file doesn't
  set. Nothing is ever written to `shell.json`.
- **Names**: `names` in `kumiko.json`, by workspace number
  (`{ "1": "Main" }`; a second monitor's are 11-20). `Settings.readNames`
  checks them (the allow-list in `docs/review-notes.md`). They're given to
  Hyprland as `default_name` workspace rules, so a workspace is born with
  its name (no rename, no number shown first): sent with one eval when they
  differ from the shared record `kumiko-names` (runtime folder), which the
  Lua module re-adds at each config load (`Policy.namesFile`/`nameRules`,
  `syncNameRules`; verified to merge with Omarchy's own rules for the same
  workspace). The notifying bar still renames workspaces that exist with
  another name (`Policy.renames`, one dispatch): at start, on
  `createworkspacev2`/`renameworkspace`/`changeworkspaceid`/
  `moveworkspacev2`/monitor changes/`configreloaded`, and when they change.
  Empty workspaces show their name from the settings. A workspace visiting
  from an unplugged monitor (Omarchy's `monitor-workspaces-merged` file, both
  paths) keeps its home name. Each monitor's block belongs to the physical
  monitor (Omarchy keeps make/model/serial → block), so names by number are
  per-screen names (Cody's choice).
- **Patterns** (`docs/PATTERNS.md`): `PatternEngine.qml`, one per
  bar (the notifying bar does the automatic part), runs one command at a
  time. Save: the workspace in view's layout, sizes and windows (app and
  class, centre as a fraction) into `patterns` in kumiko.json. Each pattern
  says when it opens by itself (first visit, every visit, at login, by
  hand), what that does on a workspace with windows, whether the layout menu
  lists it, and what to do with an app open elsewhere. Open: plan
  (`PatternModel.plan`: here, bring, start, leave, missing; an app open
  elsewhere is started again by default, except a one-window app, which is
  moved: learned when starting it again raised its open window (focused, or marked urgent) and no new one came, so a slow app is never taken for one and kept in `oneWindowApps`), the layout through
  `src/bin/kumiko-layout`, sizes (`kumiko.set_weights`), moves, a claim rule per
  app to start, the launches (Omarchy's way, argv), then once every place is
  filled (or 30 s) the claims off. In Kumiko's own layouts the places are
  held open meanwhile (`kumiko.reserve`/`release`), so each app lands in
  its tile; in Hyprland's, a few swaps by geometry (`PatternModel.arrange`)
  at the end. Omarchy's on-screen display shows the progress while something
  is coming. Keep here: named rules per kept app of each
  assigned pattern, re-added after every reload. First visit: `workspacev2`
  to an assigned workspace not opened this session. State in the Hyprland
  instance's runtime folder: `kumiko-rules`, `kumiko-opened`. Turning
  rules off (claims and keep rules alike) keeps them listed until Hyprland
  answers ok; a failure is retried. **Kumiko's shared Hyprland state** (keep
  rules and names) is sent by one function, `syncState` (the notifier's
  engine): what differs from the records `kumiko-keep` and `kumiko-names`
  goes in one eval, and each record is read and written through the same
  FileView (a view skips writing text it already holds, even after the file
  was emptied behind it). **The teardown:** each widget's opening's claims
  and held places go at once; the keep rules and names only when the last
  Kumiko widget in the shell goes (`Live.js`, a count every bar's widget
  shares), so a monitor's bar going leaves them to the other. Without the
  Lua module they go off then; with it the module decides 20 s later
  (`kumiko.leaving(20, token)`; longer than a shell restart on a large bar):
  only if `kumiko-alive` still holds the
  leaving run's token (each run of Kumiko writes its own when its first
  widget starts), so a shell restart or a plugin reload costs one eval and
  undoes nothing. The notice is kept in `kumiko-leaving`, so a config reload
  during the wait takes it up again at the module's load. A widget gone
  before its module probe answered takes the no-module path (right for a
  turn-off; a restart then costs one more eval). Nothing is synced until
  the user's settings were read (a file broken at start leaves Kumiko on
  defaults). Renames of workspaces that already exist go separately
  (`Workspaces.applyNames`) and aren't taken back: a given name stays until
  its workspace closes. Held places last
  the claims' time (`claimLife`, passed to `kumiko.reserve`), checked at the
  workspace's next layout after it: one clock per opening.
  `PatternModel.fill` is the one answer to which window fills which place
  (plan, check, probe, arrange).
- **IPC:** target `kumiko` (`status`, a JSON diagnostics dump; `refresh`;
  `settings`, the panel on the focused monitor's bar; `layoutMenu`, the
  layout menu there; `openAssigned`, `saveAssigned` (the workspace in
  view's pattern); `openPattern <name>`
  and `savePattern <name>`, on the focused monitor's workspace in view),
  and `omarchy.workspaces` (`refresh`).
- **Helpers** run through `Policy.bounded`: a deadline (`timeout`) and
  `setpriv --pdeathsig KILL`, so a command dies with its `timeout` when
  Omarchy unloads the plugin (the shell kills only its direct child).
  `test_static.js` fails on a helper started any other way.
- **Cost:** nothing resident, no repeating timers; per workspace switch, two
  `refreshMonitors` (at once and 30 ms later; no process), a 400 ms visit
  timer, and the mode file read in place (and `refreshWorkspaces`, a socket
  request, for a workspace Hyprland hasn't described yet). Chips and icons
  are ScriptModels keyed by workspace and window, so a window event makes
  only its own icon; app lookups are cached per window (the PID fallback
  pass over unmatched windows isn't). The focus order is read only for a
  setting that uses it. Measured on the real bar (2026-11-27, two minutes
  of normal use): no process started, no icon made, the dGPU never woke.

## Platform facts this depends on (re-check after updates)

Tested on Omarchy 4.5.0-3, Hyprland 0.56.2 (Lua config), Quickshell 0.3.2,
Qt 6.12. Details and evidence: `docs/research/native-spike.md`.

- Omarchy's workspaces widget has no settings; clicking the active
  workspace cycles dwindle → scrolling → floating (Super+L does the same,
  `omarchy-hyprland-workspace-layout-toggle`). Each workspace's mode is
  saved to `~/.local/state/omarchy/workspace-layouts/<id>.lua` and
  reapplied at login (`default/hypr/workspace-modes.lua`).
- `o.workspace_mode` passes any mode except `floating` to
  `hl.workspace_rule({ workspace, layout })`, so `master`, `monocle` and
  `lua:<name>` survive reboot through Omarchy's own file. The toggle sends
  any unknown mode back to dwindle, and `omarchy-hyprland-workspace-layout-current`
  can't read `lua:` names back (its `[a-z]*` pattern; upstream PR #15599).
- `hyprctl workspaces -j` `.tiledLayout` misreports Lua layouts (shows the
  first registered one); Lua's `hl.get_workspace(id).tiled_layout` is right.
- Custom Lua layouts (`hl.layout.register`): Super+arrows (focus) and
  Super+Shift+arrows (swap) work by geometry (grids of 3, 5, 6 checked; with
  no window in a direction Hyprland wraps to the far side, in dwindle too); Super+-/= (resize) does
  nothing; `hl.dsp.layout("<msg>")` reaches the provider's `layout_msg`
  (the way to add resizing). A rule naming a layout before it's registered
  still applies once it is.
- Per-monitor workspaces: each monitor has a block of ten ids (1-10, 11-20,
  ...), state in `~/.local/state/omarchy/monitor-workspaces` on 4.5. **The
  next Omarchy release moves it to `~/.local/state/omarchy/monitors/workspaces`**
  (upstream `quattro`, 2026-10-18): read both.
- **Renaming:** `hl.dsp.workspace.rename({ workspace = "2", name = "Media" })`.
  Leaving `name` out sets an *empty* name, not the number: to clear a name,
  rename it to its id. A rename isn't kept across a Hyprland restart, and
  it travels with the workspace if Omarchy renumbers it.
- `clonedFrom`: Omarchy resolves calls for the built-in's id to the enabled
  clone (`shell.qml` `pluginOwnsTarget`, `omarchy-plugin-clone`), so
  `omarchy-shell -q omarchy.workspaces refresh` (sent by Super+L) can reach
  Kumiko if it answers to that target.
- Qt 6.12 adds a QtQuick `Color` type: bare `Color.x` in plugin QML can
  resolve to it. Use `import qs.Commons as Commons` + `Commons.Color`.
- Hyprland 0.57 (not yet in Arch) deprecates `on_created_empty` and splits
  workspace names into addressable and display names: re-check names then.
- **A config reload starts Hyprland's Lua state fresh** (the layout itself
  survives: Omarchy re-applies it from its mode file). Omarchy reloads on
  monitor plug/unplug, theme changes, bar and window toggles, a workspace's
  first float in a session, and a new default layout. So `hypr/kumiko.lua`
  keeps its sizes (`kumiko.weights`) in
  `$XDG_RUNTIME_DIR/hypr/$HYPRLAND_INSTANCE_SIGNATURE/kumiko-weights`:
  written on each resize, read when the module loads, gone with the session.
  Hyprland's Lua has `io` and `os`, and sees its own instance signature.
- Hyprland 0.56.2 can leave a window's content smaller than its tile after a
  resize (any layout; fixed upstream for 0.57). Seen with a Ghostty moved
  into a pattern; a README known issue (Cody: no workaround).
- **Omarchy's bar lays its own press handler over every widget** (to drag
  them) and only calls the widget button's `triggerPress(button)`: a
  MouseArea inside a widget never gets a click on the real bar. Hover still
  arrives (HoverHandler), so per-item clicks are "the item under the pointer"
  plus the button's press (WorkspaceChip `pointerIcon`). Test clicks that
  way, never by calling the action directly (the icon click passed its test for a day
  without ever working).
- `hl.dsp.window.swap({ window = A, target = B })` swaps two named windows,
  in any tiled layout (Lua ones too); it reorders Hyprland's own target list,
  which a reload keeps.
- `misc.focus_on_activate` is global (Omarchy sets it); there's no
  per-window version, and `suppress_event` rules apply only when a window
  opens. So a one-window app started again pulls the user to its window.
  Desktop entries almost never set `SingleMainWindow` (Signal doesn't).
- Omarchy's on-screen display takes `omarchy-shell osd show '<json>'`
  (icon, message, value, max, progressText, duration) and never takes clicks.
- Omarchy starts apps with `uwsm-app -- gtk-launch <id>.desktop`, terminal
  ones with `omarchy-launch-tui` (its `services/AppLibrary.qml`); a rule tied
  to the launch's process can't follow the window, a rule by class can.
- **`hyprctl` routes a request by substring** (`hyprctl/src/main.cpp`): it
  searches the whole text for `/--batch`, `/hyprpaper`, `/hyprsunset`,
  `/plugin`, `/dispatch`, ... before `/eval`, and a batch is split on every
  `;`. Every route starts with `/`, so no `/` may reach it.
- **Hyprland's `eval` empties the config error list** (`ConfigManager.cpp`
  `eval()` clears `m_errors`), and with the Lua config every
  `hyprctl dispatch` is an eval (`HyprCtl.cpp` `dispatchRequest`). Omarchy's
  keyboard-layout picker compares `configerrors` around its reload. Plain
  requests (`binds -j`, `workspaces -j`, `clients -j`) don't clear it.
- **A request of exactly k × 1023 bytes** stalls Hyprland's IPC for 5 s (it
  reads 1023 bytes at a time and waits after a full read): pad.
- **`hl.workspace_rule({ workspace, default_name })` merges** with
  Omarchy's own rules for that workspace (its layout mode, its monitor
  block): checked in the nested Hyprland, both orders. A plain focus by id
  still creates a workspace on the current monitor; Omarchy's
  `o.workspaces.focus` puts it on its own.
- Omarchy's `Ui/TextField` is a QtQuick Controls `TextField`, and its
  `NumberField` an editable `SpinBox` with a `TextInput` inside: both native
  text inputs, which Qt 6.12 fills from the clipboard by itself and the
  marketplace reviewer blocks. Kumiko uses `NameField` and `Stepper`.

## Working on it

- **Unit tests** (all pass, 2026-11-27): `for t in tests/test_*.js; do node "$t"; done`
  (`test_static.js` fails on a bare `Color.` or any Python in the QML).
  `test_dispatch.js` needs a `lua` binary (`/usr/bin/lua`) to check quoting
  against a real parser; without one it says SKIP.
- **The shaders:** after editing `src/shaders/<name>.frag`, rebuild with
  `/usr/lib/qt6/bin/qsb --glsl '100 es,120,150' --hlsl 50 --msl 12 -o src/shaders/<name>.frag.qsb src/shaders/<name>.frag`.
- **The widget test** (`tests/widget.test.sh`, about 8 minutes): the real
  `Workspaces.qml` on Qt's offscreen platform, connected to a hidden nested
  Hyprland (`tests/nested.sh`, NESTED_OMARCHY=1) that runs Omarchy's own
  workspace modules: per-monitor blocks (TEST-A has 1-10, TEST-B 11-20),
  `o.workspace_mode`, `o.workspaces.focus`. The nested Hyprland and the
  widget share a scratch HOME, so mode files are scratch files. `hyprctl`
  is a stand-in that refuses anything but the nested instance;
  `omarchy-shell` and notifications are logging stand-ins.
  The harness pins HOME and every XDG folder to the scratch HOME,
  `XDG_DATA_HOME` included (Cody's environment sets it to his real one, so
  DesktopEntries would read his real apps). Apps a pattern starts go through
  a `uwsm-app` stand-in that opens a window in the nested Hyprland only.
  Offscreen nothing can take focus: test focus wiring by its flag.
  Seams: `KUMIKO_CLAIM_SECONDS` (the harness uses 8) puts an opening's
  deadline and a claim's lapse in reach; a file `fail-once-<x>` in the temp
  folder holding text makes the next `hyprctl` call containing it fail as a
  timeout would. The nested Hyprland runs with `suppress_errors` (a config
  error's overlay once hung it) and every command under `timeout`.
  `KEEP=1 tests/widget.test.sh` leaves the temp folder (`qs.log`,
  `calls.txt`) and the nested Hyprland running (`tests/nested.sh stop`).
- **Hyprland behavior by hand:** `tests/nested.sh start|run|eval|window|stop`
  (from Latch, with a scratch HOME always: Omarchy's Lua writes state files).
  `eval` uses `hyprctl repl`, which returns values; `hyprctl eval` only says
  "ok". Never test on the real desktop.
- **The nested desktop is sealed from the real session** (2026-12-03). Its
  D-Bus (`dbus-run-session` with `tests/nested-bus.conf`) lists no service
  folders, so nothing auto-starts on it. Before, apps inside started the
  portals, dconf, gvfs and the accessibility bus there, and those inherited
  the bus's own environment: the real desktop's display and Hyprland
  instance. The rig's Hyprland portal attached to the real compositor and
  crashed at every teardown (17 crash notifications from the 2026-11-27
  media shoot). Everything started from outside it uses the same private
  bus: `nested.sh` writes `DBUS_SESSION_BUS_ADDRESS` into its env file (and
  refuses to start without one), so `run`, the media rig and the widget
  test's Quickshell are on it; the widget test checks that, and that the bus
  can start nothing. A test that needs a service starts it on the private
  bus itself, with the nested display and instance; never widen the conf.
  The env file also carries the scratch HOME and XDG folders, so `nested.sh
  run` never reaches Cody's real folders (a caller's own `HOME=...` still
  wins), and the launch sets `HYPRLAND_NO_SD_VARS=1` (Hyprland otherwise
  imports and unsets its display variables in the real systemd user
  environment, which no bus seal stops).
  `media/make/rig.sh stop` ends only processes with the rig's scratch HOME,
  and Omarchy's shell inside the rig gets `pkill`/`killall` stand-ins
  (`media/make/bin/`) that signal only those: its clipboard plugin's
  `pkill -f "wl-paste .*--watch ..."` killed the real desktop's clipboard
  watchers at every rig start (found 2026-12-03 by the rig audit).
- **Deploy to Cody's bar:** commit and push in the working copy, then
  `omarchy plugin update io.github.cwilliams5.kumiko --yes` and `omarchy
  restart shell` (Quickshell caches loaded QML; refuse while
  `omarchy-shell lock isLocked` is true). A change to `hypr/kumiko.lua` also
  needs `hyprctl reload` (a fresh Lua state). Check the shell log
  (`ls -t /run/user/$UID/quickshell/by-pid/*/log.log | head -1`, grep
  `Kumiko`) and `omarchy-shell kumiko status`. Turning Kumiko off:
  `omarchy plugin disable io.github.cwilliams5.kumiko` brings the stock widget
  back.
- **Before Hyprland Lua work, read Latch's CLAUDE.md** rules 2
  and 3: load once and tear nothing down (removing a stale keybind object
  segfaults 0.56.2), and one guarded `loadfile` line in `hyprland.lua`,
  never `require(...).setup()`. **Transom's CLAUDE.md "Platform facts"**
  covers Quickshell `Process` (no `exited` if it can't start; `running =
  false` signals only the direct child), `FileView` (replaced symlinks,
  `saved`/`saveFailed`), `qs ipc` splitting arguments at commas, and that
  Quickshell caches loaded QML (`omarchy restart shell` after a change).

## Credits

Everything Kumiko builds on or borrows from. Add each one when it lands, not
at release. The README's "Built on" section is made from this list.

- Konospaces by Alec Xu: the code Kumiko is forked from: icons, the separate
  layout button, per-monitor labels, Lua quoting
  (https://github.com/xvvhang/omarchy-konospaces-plugin, MIT)
- Omarchy's `omarchy.workspaces` widget, which Konospaces is derived from
  (https://github.com/omacom/omarchy, MIT)
- komorebi and YASB, the Windows tools whose workflow Kumiko brings to
  Omarchy (ideas only, no code)
- The README's media show only Omarchy's own content: its Tokyo Night theme
  and wallpaper, its logo, its config files, its theme list and its website
  (omarchy.org), in Omarchy's own shell (https://omarchy.org, MIT)

## Distribution

The Omarchy plugin marketplace, as a normal bar widget: names, icons, the
layout button and patterns need no Hyprland config. The extra layouts (Grid,
Columns, Rows, and their resize keys) must run inside Hyprland, which the
marketplace can't ship, so they're an optional Lua module in this repo, loaded
by one `require` line the README's optional setup gives (as Transom documents
its Super+M bind). Without it, the picker offers Hyprland's built-in layouts
only. Rejected: a clone-and-`install.sh` project (no marketplace), and
loading the Lua into Hyprland from the plugin after every reload (the layouts
drop out for a moment on each reload). Decided with Cody, 2026-11-24.

## Releasing

1. CLAUDE.md current (status, rules, platform facts, Credits).
2. The `go-public` skill: README and media, independent reviews, the privacy
   scan last, then publish and distribute.

## Voice and conventions

Plain, practical, Windows terms where they help, no hype, no emoji.
