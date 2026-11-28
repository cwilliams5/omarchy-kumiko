# Kumiko: development plan

Written 2026-11-24 after naming and setup. It's the source of truth for what's
left: a session that starts cold (after a context compaction, or a different
Claude) reads CLAUDE.md, then this, and carries on from the first unchecked
item. Update it as you go: tick items, add what you learn, and keep the log at
the end.

## Goal

Kumiko replaces Omarchy's workspaces widget: named workspaces with app icons,
a separate layout button and picker that saves through Omarchy's own files,
Grid/Columns/Rows as an optional Lua module that answers the same Super keys,
and patterns (saved workspace arrangements, `docs/PATTERNS.md`). Event-driven, no Python, no config edits, no key takeovers. Ready
for the marketplace (`go-public`).

## Decisions already made (don't re-litigate)

- **Hard fork of Konospaces** (MIT, `ef08005`), named Kumiko, id
  `io.github.cwilliams5.kumiko`, version 0.1.0, `clonedFrom:
  "omarchy.workspaces"`. Branding locked: Shoji mark, Matcha palette.
- **Distribution:** marketplace plugin; extra layouts as an optional Lua
  module loaded by one documented `require` line (CLAUDE.md, Distribution).
- **Names:** kept in `~/.config/omarchy/kumiko.json`, applied as Hyprland's
  own names (rename when a workspace is created); ids stay numeric; unique;
  never selector-like.
- **Layouts:** Hyprland's dwindle, master, scrolling, monocle, plus Omarchy's
  floating mode, plus Kumiko's Grid, Columns, Rows. Not a tiling window
  manager: nothing more.
- **Layout state:** only Omarchy's mode files, written the way Omarchy's
  toggle writes them. Never a parallel store; never re-asserted.
- **Keys:** the extras answer Omarchy's Super keys. Focus and swap work
  natively; resize comes from extra binds beside Omarchy's that send
  `hl.dsp.layout(...)` and act only on Kumiko-layout workspaces. No key is
  unbound or taken. No default binds for the picker (Super+Alt+M and
  Super+Alt+O are free, for the README's optional setup).
- **Mouse:** dragging a window edge won't resize a Kumiko layout. Accepted.

## Phases

### A. Make it Kumiko (foundation)

- [x] A1 Read every file; write CLAUDE.md "How it works" and "Working on it".
  Run Konospaces' unit tests (`node test_*.js`, `python3 -m pytest` or
  `python3 test_*.py`); fix `test_workspace_actions.py`'s hard-coded
  `dir='/tmp/opencode'`. Check `shaders/monochrome.frag.qsb` is the compiled
  `.frag` (rebuild it with `qsb` and compare), since it's a binary blob.
  *Done 2026-11-24:* all tests pass after removing `/tmp/opencode` from both
  Python test files; the `.qsb` is byte-identical to a rebuild. Found:
  workspace clicks focus **by name** (`workspace-actions.py:117`) and
  restores move by name (`:127`): both break once workspaces are named, so
  A2 must address workspaces by id (and should use Omarchy's own
  `o.workspaces.focus(slot, monitor)`, as the stock widget does).
- [x] A2 **No Python.** Replace `bounded_process.py`/`FiniteProcess.qml`,
  `workspace-actions.py` and `process-apps.py` with Quickshell `Process`
  (argv), the Hyprland module's events, and a `FileView` watch on
  `workspace-layouts/`. Measure CPU per workspace switch before and after
  (Konospaces: ~20 ms of Python start-up per switch, plus a resident watcher).
  *Done 2026-11-24:* monitors from `HyprlandMonitor.lastIpcObject`; the
  watcher replaced by answering `omarchy.workspaces` refresh; clicks are one
  `hyprctl dispatch` each, by id, through Omarchy's `o.workspaces.focus`;
  the PID fallback is one `find` call for unmatched windows only. Now
  nothing is resident and a switch spawns at most Omarchy's layout script.
  `test_dispatch.js` replaces the Python tests (quoting in real Lua, a
  recording stand-in, four mutants killed); the widget test has 27 checks.
- [x] A3 Read both per-monitor state paths (4.5 and the next release).
  *Done with A2:* the newer file wins; both re-read on refresh (tested).
- [x] A4 `clonedFrom`: verify enabling swaps Kumiko into the built-in's place
  and disabling restores it; add a second IPC handler, target
  `omarchy.workspaces`, so Super+L's `omarchy-shell -q omarchy.workspaces
  refresh` reaches Kumiko. Test with `omarchy-shell`.
  *Half done with A2:* the handler exists and the widget test proves the
  refresh path (a stand-in forwards it as Omarchy routes it). Left for the
  live bar (A8): the `clonedFrom` swap, and Omarchy's real routing.
  *Done live 2026-11-24:* enabling put Kumiko in `omarchy.workspaces`' slot
  and turned the stock widget off; Cody's Super+L presses updated Kumiko's
  button (the refresh reaches it). Quickshell logged "handler ... will not be
  used because another handler is registered for target omarchy.workspaces"
  while the stock widget was being torn down; the target worked anyway.
- [x] A5 Settings to `~/.config/omarchy/kumiko.json` per the omarchy-plugin
  skill's `settings.md`: read before save, never save over an unreadable
  file, keep unknown keys, migrate the bar entry's values once.
  *Done 2026-11-24:* `Settings.js` + `SettingsStore.qml` (adapted from
  Transom); 23 widget checks (migration, no amnesia, unknown keys, broken
  file, in-place save, re-pointed symlink, read-only). Found and fixed: a
  toggle computed before the re-read cycled from stale state. Two mutants
  (no re-read, no pause) killed.
- [x] A6 Qt 6.12: the two bare `Color.foreground` fallbacks
  (`WorkspaceChip.qml:23`, `MinimizedStrip.qml:43`) to `Commons.Color`.
  *Done; `test_static.js` now fails on any bare `Color.`.*
- [x] A7 An offscreen widget test harness, from Transom's
  `tests/widget.test.sh` (omarchy-plugin skill, `testing.md`).
  *Done 2026-11-24, ahead of A2 so A2 has tests:* the real widget offscreen,
  connected to a nested Hyprland running Omarchy's workspace modules (14
  checks: labels, a Hyprland name on the bar, click on a named workspace,
  the layout button through Omarchy's toggle and mode file, no call outside
  the nested instance, no QML errors). Add a check with every change.
- [x] A8 First deploy to Cody's bar (ask first; record and restore
  `shell.json`; dotfiles entry; `chezmoi status` clean).
  *Done 2026-11-24:* `omarchy plugin add <repo> --yes`, then `omarchy plugin
  enable`; dotfiles b4413c6 (plugins.yaml, shell.json, kumiko.json, docs).
  Cody checked: the separate button, Super+L, icons, right-click modes.

### U. From Cody's first use (2026-11-24)

Cody's feedback the first time Kumiko was on his bar. Each new option goes in
`Settings.js` (and the settings panel, U8).

- [x] U1 **Empty workspaces show** (workspace 4, with no windows, was missing;
  Konospaces shows only occupied ones). Like Omarchy's widget: slots 1-N of
  this monitor's block always (setting `slots`, default 5; 0 = only occupied),
  plus any occupied one; clicking an empty one goes there. (Also the base for
  B2's named empty workspaces.)
  *Done 2026-11-24:* `slots` in `Settings.js`, placeholders in `partition()`
  (unit tests: own block only, not shown twice, capped at 10); widget test
  checks empty 3-5 show and a click on empty 4 goes there (53 checks).
- [x] U2 **Layout button left or right** of the workspaces (setting).
  *Done 2026-11-24:* `layoutButtonSide` (left/right), `LayoutButton.qml` twice, one shown.
- [x] U3 **Layout button click:** a dropdown menu (the picker, C1) or cycle
  (Omarchy's toggle), a setting; both must exist. **Decided (Cody,
  2026-11-24): the menu is the default**; cycle is the setting
  (`layoutClick: "menu" | "cycle"`). Super+L still cycles.
  *Done 2026-11-24 with C1/C2:* `LayoutMenu.qml` (Omarchy's KeyboardPanel +
  Button rows, keyboard j/k/Enter/Esc) lists dwindle, master, monocle,
  scrolling, floating; a pick runs `bin/kumiko-layout <id> <mode>`, which
  follows Omarchy's toggle (o.workspace_mode, the mode file, or no file for
  the default; bar + dock refresh; title bars for floating) to a chosen mode.
  Glyphs: master U+F0BCC, monocle U+F0293. 17 widget checks.
- [x] U4 **Special workspace chips** (scratchpad, Quake console, others)
  on by default, with a setting to hide them. Cody likes them.
  *Done:* `showSpecialWorkspaces` (on by default).
- [x] U5 **Icon spacing**, and icon size (settings).
  *Done:* `iconSize` 10-32 (16), `iconSpacing` 0-24 (8), Omarchy spacing units.
- [x] U6 **Click on an app icon focuses that window** after switching to its
  workspace: a setting, off by default (today an icon click = a workspace
  click, which Cody wants as the default).
  *Done:* `iconClickFocusesWindow` (off); a MouseArea per icon dispatches `Policy.focusWindow` (focus + raise, tested in real Lua).
- [x] U7 Cody's tweak list (2026-11-25, before the overnight run). The model
  is his YASB bar on Windows: compact, clear, the active workspace a pill
  (screenshots outside the repo: his YASB bar, and Kumiko's bar on
  2026-11-25: big grey icons, several
  generic fallback icons, and so wide that "Game" runs under the clock).
  Easy and medium items overnight; anything hard waits for him. His words,
  as settings:
  - Layout ("mode") button left or right: exists (U2, `layoutButtonSide`).
  - Workspace chip shows: name | icons | both.
  - Which icons show: all | unminimized | active only (the workspace's
    focused window).
  - Icons on which workspaces: all | active only | inactive only.
  - Sort icons: alphabetical | most recently used | launch order.
  - Dim icons: all but the active window | inactive workspaces | none.
  - Which icons are in colour: active window only | active workspace only |
    all.
  - Colour type: true colour | grayscale (to match Omarchy's bar) | theme
    (see how Transom does it).
  - Active window override: none | true colour.
  - Include the number with the name (`1 Main`): yes | no.
  - Padding: between icons, between workspaces; "smoosh things down".
  - Hover tooltip optional.
  - Highlight the current workspace (YASB's pill) and a hover state on the
    others.
  - A click on an icon activates that exact window: exists (U6,
    `iconClickFocusesWindow`, off by default).
  Found in the screenshot, fix too: generic icons for apps that have one,
  and the widget overrunning the bar's centre.
  *Done 2026-11-25 (2986bb5, deployed):* every item, as settings in
  `Settings.js` and the panel (now in sections, scrolling with the cursor;
  `omarchy-shell kumiko settings` opens it): `chipShows`, `windowsAs`,
  `showNumber`, `activeStyle` (pill default), `hoverHighlight`, `tooltips`,
  `iconsShown`, `iconsOn`, `iconSort`, `iconColour`, `colourType`,
  `focusedTrueColour`, `dimIcons`, `workspaceSpacing`, `chipPadding`,
  `labelGap` (`iconSpacing` default 8 to 4). `displayMode`, which these
  replace, still reads as what it meant. The "generic" icons weren't wrong:
  Flea's real icon is a spiral square and Chrome and Signal are round, all
  drawn flat in the bar's colour; true colour fixes the look. The overrun is
  gone with Cody's compact settings (his kumiko.json, dotfiles 3c3dd5d:
  pill, all icons true colour, none faded, icon size 13, spacing 2/2/4/3,
  icon click focuses). Interpretations to confirm with Cody: "Active only"
  icons = each workspace's most recently focused window; "Inactive" =
  icons on every workspace but the one in view; colour = which icons are
  coloured, colour type = what coloured means, the rest plain. Not done: a
  background behind the whole widget (YASB's dark container), which he
  didn't ask for; easy if he wants it.
  Then, from Cody before bed: the Quake console chip (on since U4) behind
  an option, off by default: `specialWorkspaces` both | icons | none
  (default none) replaces the `showSpecialWorkspaces` switch (which still
  reads as both/none) and covers every special workspace's chip, the
  scratchpad too. Also `omarchy-shell kumiko settings` (opens the panel).
- [x] U8 **A settings panel** for all of these, built from Omarchy's panel
  kit (Transom's top-bar dropdown is the model: `BarWidget.qml`,
  `KeyboardPanel`, `ToggleSwitch`, `Dropdown`). **Decided (Cody,
  2026-11-24): right-click anywhere on Kumiko opens it**; the display mode
  (icons / names / full colour / none) becomes a choice in the panel instead
  of a right-click cycle.

### B. Names (goals 1 and 6)

  *Done 2026-11-24:* `SettingsPanel.qml` (KeyboardPanel, ButtonGroup, ToggleSwitch, NumberField saved after 350 ms, a file row via `omarchy launch config editor`); right-click on the layout button or any workspace opens it; up/down rows, left/right values, Enter. Widget test: 87 checks.
- [x] B1 `names` in `kumiko.json`, by monitor-local slot (1-10). Apply with
  `hl.dsp.workspace.rename` at start and on `createworkspacev2`; validate
  against an allow-list before anything else (unique, not numeric or
  selector-like, 1-32 characters, no control characters; reject rather than
  repair), then `luaQuote` through `WorkspaceModel.js` only (CLAUDE.md
  rule 6). Add hostile names to `test_dispatch.js`; update
  `docs/review-notes.md`. To clear a name, rename it to its id.
  *Done 2026-11-24:* keyed by **workspace number** (a 2nd monitor's are 11-20), not slot: names must be unique, and per-slot names would repeat on every monitor. `Settings.readNames` (allow-list), `Policy.renames`/`renameDispatch`; one bar (the notifier) applies them at start, on `createworkspacev2`, `renameworkspace`, `configreloaded` and a change; a name Kumiko set that's no longer wanted goes back to the number, one someone else set is left alone. Not kept across a shell restart: `appliedNames` starts empty, so a name removed while the shell was down stays until Hyprland restarts.
- [x] B2 The bar shows configured names for empty workspaces too (as YASB
  does), number optional.
  *Done with B1:* placeholders carry the configured name. (A number beside the name is a possible tweak.)
- [x] B3 **Decided (Cody, 2026-11-24): a Names section in the settings panel**, one text field per
  workspace 1-N. Edit names from the widget (a small rename field or panel); writes
  `kumiko.json`.
  *Done 2026-11-24:* rows for this monitor's workspaces 1..max(5, slots); Enter or a click edits in place (Omarchy's TextField), Return or leaving keeps it, Escape doesn't; a refused or duplicate name says why and stays open; empty removes. 106 widget checks.
- [x] B4 **Decided (Cody, 2026-11-24): own names per screen** (each monitor's block named from its own
  bar; names stay unique, as Hyprland and Omarchy need). Two monitors and renumbering: a rename travels with a workspace when
  Omarchy renumbers it, so avoid duplicate names. Test in the nested
  Hyprland with two outputs.
  *Done 2026-11-24:* Omarchy ties each block to a physical monitor (make, model, serial; kept across plugs), so names by number are per-screen names. Found in the nested test: on unplug Omarchy moved 11 onto the laptop as free number 3, and Kumiko renamed it to 3's name. Fixed: Omarchy's merged file (`monitor-workspaces-merged`, both paths) marks visitors, which keep their home name and are never renamed back. Names are also re-checked on `changeworkspaceid`, `moveworkspacev2`, monitor added/removed. 112 widget checks.
- [x] B5 Latch shows names (`views/WorkspacesBody.qml:90`): in Latch's repo,
  under Latch's rules. Confirm Transom shows them.
  *Done 2026-11-24:* Latch 93700f0 (Super+Tab rows and its workspace views show a
  workspace's Hyprland name; Alt+Tab rows already did; Latch's overlay test checks it).
  Transom only uses the name to spot `special:minimized`, which a Kumiko name can't be
  (the allow-list refuses "special…"): no change needed.


### C. Layout button and picker (goals 3 and 4)

- [x] C1 Left-click cycles like Super+L (Omarchy's toggle); right-click (or a
  small arrow) opens a picker: dwindle, master, monocle, scrolling, floating,
  plus Kumiko's layouts when the Lua module is loaded (`hyprctl eval 'return
  kumiko ~= nil'`).
  *Done with U3 (the menu is the default click; cycle is the setting).*
- [x] C2 The picker writes Omarchy's mode file and applies it through
  `o.workspace_mode`, exactly as the toggle does, then refreshes the bar and
  dock (`omarchy-shell -q omarchy.workspaces refresh`, `... omarchy.dock
  refresh`). Floating stays Omarchy's mode. Verify reboot restores master and
  `lua:kumiko-grid`.
  *Done with U3 (`bin/kumiko-layout`); restart persistence of master and `lua:` modes still to verify live (D).*
- [x] C3 Read the real layout from Lua `tiled_layout` and the mode file, not
  `hyprctl .tiledLayout` or `-current` (both wrong for Lua layouts).
  *Done 2026-11-25:* one `sh` per uncached workspace (`modeReader` in
  Workspaces.qml): floating from Omarchy's mode file (the workspace's own,
  else `default.lua`), every tiled layout from `hl.get_workspace(id).tiled_layout`,
  the file's mode if Hyprland can't answer. Found: `-current` reads the mode
  file with `[a-z]*`, so a `lua:` workspace fell through to the default file
  and showed the default layout once one was set (Cody has none yet). Cheaper
  too: no Omarchy script, no jq. 3 widget checks (168).
- [x] C4 Glyphs for master, monocle, grid, columns, rows.
  *Master and monocle done (U+F0BCC, U+F0293); grid/columns/rows come with D.*
- [ ] C5 (Maybe) master's per-workspace orientation for komorebi's stack
  variants (`layout_opts`).

### D. Extra layouts (optional Lua module, goal 4)

- [x] D1 `hypr/kumiko.lua`: `hl.layout.register` for `kumiko-grid` (fills the
  last row; donor idea: qempexe/omarchy-tableau's Mosaic, MIT), `kumiko-columns`,
  `kumiko-rows`.
  *Done 2026-11-24:* grid (fills the last row: 3 → 2+1), columns, rows, with per-workspace weights; `tests/layouts.test.lua` (77 checks, real Lua, stand-in hl); the widget offers them only while the module is loaded (`hyprctl repl` probe at start and on reload) and reads them back through Lua `tiled_layout`. Glyphs: grid F0570, columns F056D, rows F056F.
- [x] D2 Resize: weights per workspace changed through `layout_msg`; extra
  binds on Omarchy's Super+-/= combos that act only on Kumiko layouts. Verify
  with real keys that both binds fire (simulated keys never trigger binds:
  test the action with `hyprctl`, Cody presses the keys).
  *Built 2026-11-24:* boundary moves like dwindle's (a negative step moves it left/up, either side focused; measured in nested); 12 binds mirror Omarchy's resize keys and act only on a tiled window on a `lua:kumiko-*` workspace. Widget test: grid placement, a resize, a reload keeping the grid, columns, rows (124 checks). **Left: Cody presses the real keys** (both binds on one combo must fire).
  *Confirmed live 2026-11-24 with Cody's real keys:* Hyprland runs both binds on one combo (Omarchy's resized tiling as before; Kumiko's counters showed its key and message). His first try found a bug: a grid of one full row (2 windows) ignored left/right; fixed in b97267d. Vertical: Super+Shift+minus/equals (Omarchy's own combos).
- [x] D3 Focus and swap on 3, 5 and 6 windows (the spike only tested 2x2);
  window order after a config reload.
  *Partly:* Cody shuffled windows (Super+Shift+arrows) in Grid (4 windows) and Columns live, all fine. Not yet checked: 5/6-window grids by test, window order after a config reload.
  *Done 2026-11-25:* `tests/layouts.nested.sh` (26 checks, about a minute):
  grids of 3, 5 and 6 in a nested Hyprland; from every window in every
  direction, the dispatch Super+arrows sends reaches the geometric
  neighbour wherever there is one; Super+Shift+Right trades exactly two
  windows; after `hyprctl reload` every window is where it was, swaps
  included. Found: with no window in a direction, Hyprland 0.56 wraps to a
  window on the far side, in dwindle too (checked): Hyprland's behaviour,
  not Kumiko's.
- [x] D4 README optional setup: the one `require` line.
  *Done:* `install.sh` / `uninstall.sh` (Latch's, adapted: link + marked block with Omarchy's require_optional), `tests/install.sh` (20 checks: byte-for-byte round trip, refuses others' files, loads in nested, binds not doubled on reload, plugin removed = absent).
- [ ] D6 Watch for Hyprland 0.56.2's content-smaller-than-tile bug (was a
  second "D5").

- [x] D5 **Sizes survive a config reload, for the session** (decided with
  Cody 2026-11-25). Kumiko's Grid/Columns/Rows weights live in Hyprland's Lua
  state, which every reload starts fresh, and Omarchy reloads often: monitor
  plug/unplug and clamshell (`omarchy-hyprland-monitor-watch`, `-clamshell`),
  a theme change (`omarchy-theme-set`), bar and window toggles, a
  workspace's first switch to floating in a session, a new default layout,
  and every Kumiko module update. Fix: `hypr/kumiko.lua` writes the weights
  to `$XDG_RUNTIME_DIR/kumiko-weights` on each resize (plain lines:
  `<workspace>\t<kind>\t<axis>\t<w1,w2,...>`, parsed with patterns, never
  loaded as code) and reads them back when it loads. Session only, on
  purpose: the runtime folder is wiped at logout, as komorebi forgets sizes
  (Cody: sizes shouldn't outlive the session, but a monitor plug mustn't wipe
  them). Not handled, on purpose: sizes coming back after floating and back
  (fine either way); a workspace Omarchy renumbers on unplug losing its sizes
  (rare). Patterns keep their own sizes (E2). Tests: `tests/layouts.test.lua`
  (write, read back, malformed lines ignored) and a widget-test check
  (resize, `hyprctl reload`, same sizes).
  *Done 2026-11-25:* as planned, except where the file lives:
  `$XDG_RUNTIME_DIR/hypr/<HYPRLAND_INSTANCE_SIGNATURE>/kumiko-weights`, this
  Hyprland instance's own runtime folder. Same session-only life (a new
  login is a new instance), and the nested test Hyprland can't share or
  overwrite the desktop's file (a plain `$XDG_RUNTIME_DIR/kumiko-weights`
  would have been shared). Written whole through a temporary file on every
  resize; read at module load; lines parsed with patterns (positive finite
  weights, at most 64 a list), never run. 14 Lua checks (scratch runtime
  folder, so tests never touch the desktop's file; three mutants killed),
  2 widget checks (165).

### E. Patterns (goal 5)

Design decided with Cody 2026-11-24: `docs/PATTERNS.md` (read it first). Name
"Pattern"; made by capture; assigned per workspace; opened on first visit
(default), at login (setting), from right-click/the layout menu, or by
command; "already open" per pattern (default bring it here); "keep here" per
app per pattern (new windows of that app open on that workspace).

- [x] E1 Model and storage: `patterns` (name → layout, weights, gaps, places
  [{ entry, class, keep, quiet }], alreadyOpen) and `assign` (workspace
  number → pattern) in `kumiko.json`; `Settings.readPatterns` with the
  name allow-list, desktop-entry ids checked against `DesktopEntries`, classes
  as exact strings. Unit tests.
  *Done 2026-11-25:* `patterns`, `assign`, `patternsAtLogin` in SPEC;
  `readPatterns`/`readAssign` (a bad pattern or assignment is dropped with a
  warning). Changed on the way: a place is `{ app, class, x, y, keep }`, with
  `keep` one choice (off, follow, quiet) instead of two switches, and `x, y`
  its centre (0..1 of the arrangement) for E3. `app` passes `appProblem`
  (no paths, quotes, `$`, control characters, leading `-`) and is looked up in
  `DesktopEntries` at launch. **Gaps left out**: Omarchy sets gaps for all
  workspaces, so a capture has none of its own to record; a pattern could
  carry its own later (`hl.workspace_rule` gaps_in/gaps_out). Up to 32
  patterns of 16 places. 30 unit checks.
- [x] E2 Capture: from the workspace in view: layout (Lua `tiled_layout`),
  Kumiko's weights (`kumiko.weights` via `hyprctl repl`), gaps, each window's
  desktop entry (ApplicationResolver) and class, in slot order. "Save as
  pattern…" on right-click; `savePattern <name>` command.
  *Done 2026-11-25:* `PatternEngine.capture` + `PatternModel.capture`: the
  layout as Kumiko reads it (C3), sizes from `kumiko.workspace_weights`
  (Kumiko's layouts), tiled windows (all of them on a floating workspace) in
  reading order by top-left corner, each with its app (resolver) and class.
  "Save as a pattern…" is in the layout menu (a name field in place), not on
  right-click (right-click is the settings panel); `omarchy-shell kumiko
  savePattern <name>`. Saving over a name keeps its choices for the apps it
  still has.
- [x] E3 Placement by app in Kumiko's Lua layouts (places matched by class,
  the rest after them) and per-workspace gaps (`hl.workspace_rule`, re-applied
  on reload). Lua tests with a fake context.
  *Done differently, 2026-11-25:* found in the nested Hyprland that
  `hl.dsp.window.swap({ window = A, target = B })` swaps two named windows in
  any layout. So once a pattern's windows are there, `PatternModel.arrange`
  works out a few swaps by geometry (each place's captured centre, in the
  arrangement's current bounding box) and sends them. Better than sorting
  inside the Lua layouts: works in every tiled layout (Hyprland's too, without
  the optional module), no class strings in Lua, the user's own swaps aren't
  undone afterwards, and Hyprland keeps the order through a reload (D3).
  Floating workspaces aren't arranged. Gaps: see E1.
- [x] E4 Opening: launch missing apps by entry (argv, `uwsm-app`, a workspace
  rule), bring over already-open ones (per pattern), claims for
  single-process apps; triggers: first visit (`createworkspacev2`, a
  per-session marker in `$XDG_RUNTIME_DIR`), at login (setting), right-click
  and the layout menu, `openPattern <name>`. Never close anything.
  *Done 2026-11-25:* `PatternModel.plan` (here, bring, launch, missing; each
  window serves one place) and `PatternEngine` (one command at a time):
  layout through `bin/kumiko-layout`, sizes (`kumiko.set_weights`), moves,
  then for each app to start a claim (a named silent window rule for its
  class, `kumiko-claim-<ws>-<place>`) and the launch the way Omarchy's
  AppLibrary does it (`uwsm-app -- gtk-launch <id>.desktop`, or
  `omarchy-launch-tui` for terminal apps; argv). Claims are used for every
  started app (a PID rule can't follow uwsm's scope or Chrome's single
  process). Done when every place has a window here, or after 30 s; then the
  claims are turned off and E3 arranges. Triggers: first visit is
  `workspacev2` (coming into view, not creation), at login (a setting: the
  first shell of a Hyprland instance; otherwise the workspaces in view then
  count as first visits), the layout menu, `omarchy-shell kumiko
  openPattern <name>`. The session's opened list: `kumiko-opened` in the
  instance's runtime folder. "Start another" when an app is already open is
  per pattern (`alreadyOpen`).
- [x] E5 Keep here: named window rules (`kumiko-keep-<ws>-<n>`, `^(class)$`
  escaped, luaQuote), added on assign, re-added on `configreloaded`,
  re-added disabled on unassign/off; follow by default, "quietly" = silent.
  *Done 2026-11-25* as planned (`PatternModel.keepRules`,
  `PatternEngine.applyKeep`, the notifying bar only). The names Kumiko has
  added are kept in `kumiko-rules` (instance folder), so a shell restart can
  still turn off a rule no longer wanted. Keep defaults to off per app; the
  panel offers Off, Yes (follow), Quietly.
- [x] E6 UI: settings panel Patterns section (assign per workspace, per-app
  switches, already-open choice, rename, delete); layout menu "Patterns"
  ("Open … here", "Save this as pattern…"); README lines for keys.
  *Done 2026-11-25:* layout menu: "Open <name> here" per pattern and "Save
  as a pattern…" (an inline name field; refused names say why). Settings
  panel: Patterns section (open at login; a pattern per workspace, stepped
  with left/right; per pattern: already open bring or start another, keep
  each app here off/yes/quietly, delete with a second press). README: the
  two commands for keys. Rename added the same night (a row per pattern,
  edited in place; assignments follow). Found while adding it: (1) the panel
  saves patterns as read, and one without a layout read back as `layout:
  ""`, which the check refused, so "already open", "keep here", rename and
  delete all failed on such a pattern; an empty layout now means "none", and
  a unit test checks that what's read saves back. (2) **A B3 bug:** the
  settings panel never blocked Omarchy's key catcher while a name field had
  focus, so j/k/h/l/x/space typed into a workspace name moved the cursor (or
  armed delete) instead; Cody's names happen to avoid them. Fixed as
  Omarchy's PanelKeyCatcher documents (`blocked` while a field has focus);
  the widget test checks the wiring (offscreen nothing can hold focus).
- [~] E7 Widget tests in the nested Hyprland for each of E2-E5 (stand-in
  apps: foot with app ids), `docs/review-notes.md` updated (classes and
  entries reaching Lua), then show Cody.
  *Tests and notes done 2026-11-25:* widget test section 19 (35 checks): save
  from the menu, open with bring + arrange (a swap puts the late arrival in
  its place) + sizes, a missing app started through a `uwsm-app` stand-in
  that opens a nested window with no rule (only the claim can place it),
  the claim off afterwards, "start another", keep here quietly and after a
  reload and off again, first visit once a session, the panel. The test now
  also pins `XDG_DATA_HOME` to the scratch HOME (Cody's environment sets it
  to his real one). `test_patterns.js` (hostile classes through real Lua;
  three mutants killed). review-notes.md updated. **Left: show Cody**, and
  live use (no pattern exists on his machine yet).

### P. From Cody's first pattern test (2026-11-25)

His words, as items. He also asked why E3 changed overnight (answered:
Hyprland's window swaps work in every layout, keep classes out of Lua, and
leave his own swaps alone; the cost, a visible reshuffle, wasn't put to him,
and should have been). Setting names are his drafts, "not golden tablets".

- [x] P1 **Icon clicks never worked on the real bar** (U6, and a minimized
  icon's restore). Omarchy's bar lays its own press handler over every widget
  and only calls `triggerPress(button)` on it, so handlers inside icons never
  fired; the widget test called the function directly. Now each icon has a
  HoverHandler noting the icon under the pointer (`pointerIcon`) and the
  chip's press acts on it; the test presses the chip the way the bar does.
- [x] P2 **"If an app is open elsewhere" defaults to start another** (being
  moved surprised him). Options: Start another, Move it here, Leave it. The
  exception, his call: a **one-window app** (Signal) can't start another (it
  shows its window, and Omarchy's focus_on_activate takes the user there), so
  it's moved here instead. Kumiko can't tell such apps in advance (almost no
  desktop entry sets `SingleMainWindow`; Signal doesn't), so it learns: no
  new window 6 s after starting an app that has one open elsewhere means
  one-window; the open one is moved here, the user brought back to where
  they were, and its class added to `oneWindowApps` in kumiko.json, so next
  time it's moved without being started. The first time costs a jump there
  and back. (A per-window way to stop the jump doesn't exist in 0.56:
  focus_on_activate is global, suppress_event rules apply at a window's
  opening only.) The same app in two auto-opening patterns will move between
  them: what the user asked for (Cody).
- [x] P3 The layout button shows its icon, the layout's name, or both
  (`layoutButtonShows`).
- [x] P4 **Tiles move around while a pattern opens** (Cody picked A, 2026-11-25) (and Signal was slow
  enough that he thought it broke). Options for Cody: (A, recommended)
  reserved places in Kumiko's layouts: while a pattern opens, Grid/Columns/
  Rows lay out the whole pattern with empty spots, so each app lands in its
  final tile and nothing else moves (Hyprland's own layouts keep the swaps);
  (B) the original sort-in-the-layout design (still moves: the shape changes
  with each arrival); (C) as now. Waiting on his pick.
  *Done (A):* `kumiko.reserve(ws, classes)` / `kumiko.release(ws)` in
  `hypr/kumiko.lua`: while held, the layout lays out a slot per place (empty
  ones too), each window goes to the first free slot of its class
  (`K.slotted`), others after; release swaps Hyprland's own order into slot
  order (nothing moves on screen) and lets go. The engine holds the places
  for Kumiko's layouts (with the module loaded) and releases at the end;
  Hyprland's own layouts keep the geometry swaps. 18 Lua checks, 3 widget.
- [x] P5 **Show that Kumiko is working:** something on screen while a
  pattern opens (which apps are starting, which arrived, how long left).
  *Done:* Omarchy's own on-screen display (`omarchy-shell osd show`, what its
  launcher shows while an app starts; centred near the bottom, never takes
  clicks): "Opening Music · waiting for Signal" with a progress bar of the
  places filled, "Moving Signal here" for a one-window app, then "Music is
  ready" or what didn't open. Only while something has to come, so a visit
  that finds everything there shows nothing.
- [x] P6 **When a pattern opens, per pattern** (his WS1 pattern is about
  capture, WS2/WS3 about preloading): first visit of a session (today's),
  every visit, only by hand ("never": capture without preloading), at login.
  And what it does on a workspace that isn't empty: fill in missing apps
  (today's), only when empty, or skip when other apps' windows are there.
  *Done:* per pattern `opens` (firstVisit, everyVisit, login, manual) and
  `ifNotEmpty` (fill, ownOnly, empty), for automatic openings; by hand
  always fills in. An automatic opening that changed nothing doesn't
  rearrange (Every visit would undo the user's swaps). The old at-login
  switch reads as "login" for patterns that don't say.
- [x] P7 **Settings UI:** a short explanation for every option (he built it
  and didn't know what "quietly" meant); one row per workspace for name and
  pattern (5 workspaces made 10 rows); patterns on their own page (a list
  with edit and delete), each pattern on its own page (its apps, keep here,
  when it opens), and a way from a workspace's row to its pattern's page.
  *Done:* pages (main, workspace, patterns list, pattern), every row
  explained at the bottom of the panel, Esc goes back, Tab (or a click on
  the pattern) from a workspace's row to its pattern, x deletes from the
  list (twice). `omarchy-shell kumiko settingsAt <page>`. Explanations are in
  English only (zh-CN falls back).
- [x] P8 An option to show empty workspaces' names on the bar (default yes):
  to clarify with Cody (today: `slots` shows 1..N empty or not; a hidden
  name, or hidden empty workspaces?).
  *Done (Cody: "in case a user wants to only see workspaces with items on
  them"):* `workspacesShown` In use only | 1 to N (`slots` keeps N; a file
  with slots 0 reads as In use only).
- [x] P9 **A moved Ghostty didn't fill its tile** (a strip of wallpaper at its
  right); started fresh, it did. Looks like Hyprland 0.56.2's
  content-smaller-than-tile bug (D6, fixed for 0.57). With "start another"
  as the default, moves are rarer; look for a nudge that makes the client
  take its new size.
  *Cody: no workaround for a minor bug fixed upstream; a README known issue
  (done).*

- [x] P10 Per pattern "Show in the layout menu" (default on; Cody will hide
  the ones that open by themselves).
- [x] P11 One-window detection under the user's control (Cody): on/off, how
  long to wait, remember or not; and a page per app: Auto | One window |
  Several windows (his Always / Never lists; Auto shows what was learned,
  which can be forgotten).
  *Done:* `oneWindowDetect`, `oneWindowSeconds` (2-60, 6), `oneWindowRemember`,
  `oneWindowAlways`, `oneWindowNever` (+ the learned `oneWindowApps`); a
  "One-window apps" page from the patterns list: the three settings, then
  every app the patterns have: Auto | One window | Several (x forgets what
  was learned). Never wins over always and learned.
- [x] P12 Pill padding: room between a workspace's name/icons and the pill's
  sides, without spreading the bar or losing height (Cody).
  *Done:* `pillPadding` (0-12): the highlight reaches past the workspace's
  sides into the gap (drawn under the neighbours, so it never covers their
  names); nothing moves, no height lost. `chipPadding` stays the room inside
  every workspace.
- [x] P13 (Design, Cody's idea) Super keys for patterns: open this
  workspace's pattern, save the workspace in view to it, open pattern 1-5;
  off by default. Needs his call on how (see the log).
  *Decided (Cody): hooks only, "we don't want to fight Omarchy, we want to
  augment it"; never Kumiko-managed keys.* Commands `openAssigned`,
  `saveAssigned` (no pattern: a new one named after the workspace, assigned),
  beside `openPattern <name>` (a key per pattern replaces "pattern N": names
  don't shift), `savePattern`, `layoutMenu`, `settings`; README "Keys" with
  `o.bind` lines; each pattern's page shows its command. Found on the way:
  two settings saves in a row lost the first (the second re-read the file
  before the first write landed and took it for an outside edit);
  SettingsStore now skips the re-read while a write of its own is pending.

- [x] P14 A shorter settings panel (Cody: "it mixes items likely to be
  edited often with ones likely to be set and forgotten"). Chosen with him:
  subpages, not accordions. Main page: how many workspaces show, one row per
  workspace (name, pattern), Patterns, then one row per set-and-forget group
  with a summary of its values (Bar and layout button, Look, Icons, Size and
  spacing) leading to its page; the file. About 13 rows instead of 35.
  Going to the main page clears the way back (it's the root).

### F. Hardening

- [x] F1 strict-review rounds until clean (land all planned work first).
  Round 1 (2026-11-25, at a4e5f9b): reports `kumiko-review1-safety.md` and
  `-fit.md`, kept outside the repo (S = safety report, F = fit report). Every item below was
  checked against the code (and Hyprland 0.56.2's source) before it was
  written here. Mutations: S 11/11 killed; F 25/32 killed (survivors M18,
  M21, M27, Q2-Q5).
  - [x] R1 **critical** (S C1, F L1) `/` in a name or class reroutes
    `hyprctl` (it matches `/--batch`, `/hyprsunset`... anywhere in the request,
    `main.cpp:524`), so `x/--batch;eval ...` runs any Lua: from a shared
    kumiko.json, or a class an app picks. *Done:* `luaQuote` writes `/` as
    `\047`; every eval/repl/dispatch leaves through `Policy.hyprctl`, which
    refuses a `/`; node checks every builder with slash inputs, the widget
    test applies such a name in the nested Hyprland (nothing ran);
    `test_static.js` fails on hyprctl Lua not built by it.
  - [x] R2 high (S H1, F M1) Reserved places outlive the widget. *Done:* a
    45 s expiry in the module (`K.reservation`), a release at teardown;
    Lua test (expiry) and widget test (unloaded mid-open: let go).
  - [x] R3 high (S H2, F M1/L3, S L4) No teardown. *Done:* the engine's
    `Component.onDestruction`: its claims off, its hold released, the
    notifier's keep rules off and `kumiko-keep` emptied, one detached
    `hyprctl eval` + `truncate`; progress OSDs last until the deadline (+5 s)
    and a "Stopped opening" message ends one cut off. Widget tests.
  - [x] R4 high (S H3, F M3) A save deleted refused entries. *Done:*
    `Settings.merge(raw, changes, settings)` keeps names/patterns/assign
    entries the reader refused, untouched entries as written, and unknown
    pattern fields of an edited pattern; the panel's main page lists the
    refusals. Node tests. (State: `SettingsStore.warnings`, the reader's
    warnings, which existed but weren't kept.)
  - [x] R5 high (S H4) `sessionStart` never cleared. *Done:* the opened
    file appearing (another bar wrote it at login) clears it: one line in
    the watcher (the watch fires for a file created after it started,
    platform.md). Widget test (a bar made the notifier after the file
    appeared opens nothing). A second, blocking read at the moment of acting
    was built first and dropped: the mutation check showed it redundant.
  - [x] R6 high (F H1, S M2, F M4/M5) Kumiko emptied `configerrors`.
    *Done:* the layout from Omarchy's mode files (FileViews) +
    `lastIpcObject.tiledLayout` (`Policy.layoutFrom`): no process or eval per
    switch; the module found in `hyprctl binds -j`; keep rules sent only when
    `kumiko-keep` (the shared record of what Hyprland has) differs, and after
    a reload the module re-adds them from that file itself. Widget tests: an
    error still listed 2 s after a reload, no eval/repl/process over four
    switches. First try kept a per-engine "sent" string, which a notifier
    flip on reload reset (the test caught it): the file carries it instead,
    across bars and restarts.
  - [x] R7 high, release (F H2) Native text inputs. *Done:* `NameField.qml`
    (typed keys only, no clipboard) for names, `Stepper.qml` for numbers
    (Omarchy's NumberField is an editable SpinBox with a TextInput);
    `test_static.js` fails on any native input.
  - [x] R8 medium (F M2, S L1) No 1023 padding. *Done* in `Policy.hyprctl`
    (UTF-8 bytes); node test.
  - [x] R9 medium (S M1) Saving over a pattern reset its choices. *Done:*
    `PatternModel.saveOver` keeps every choice and the name as written. Node.
  - [x] R10 medium (S M3, F Q2) Two bars. *Done:* a claim's line in
    `kumiko-rules` carries when it was added; a claim within its opening's
    time (45 s) is its owner's, anything older is turned off; an engine
    doesn't open a workspace another bar has live claims on. Widget test.
    (State: `ruleTimes`: the shared file had names only, and age is what
    tells a live claim from a stale one.)
  - [x] R11 medium (S M4) The probe took the user back after they moved on.
    *Done:* only if they're now where the moved window was. Widget test.
    **For Cody:** the reviewer also suggests learning an app as one-window
    only with positive evidence (its old window was focused after the
    start), so a slow app isn't learned wrongly. That changes P2's agreed
    rule: not built; his call.
  - [x] R12 medium (S M5) *Done:* an automatic opening that changes nothing
    sets no layout (widget test). The other half, "an opening swaps the
    user's own windows", is the agreed design (PATTERNS.md: they give way, on
    the workspace); the docs said "never touches" and now say that.
  - [x] R13 medium (F M4) *Done:* icons by count (made again only when their
    number changes), app lookups cached per window identity, the focus order
    read only for a setting that uses it. Widget test (eight focus changes,
    no icon made). (State: the resolver's cache.) A first cache wrote a
    property inside a binding: 972 binding loops in the test log; now caught
    by the widget test's QML-error check.
  - [x] R14 medium (F M6, S claims) Docs overclaims. *Done:* review-notes
    (one way out, no shell, install.sh's writes, kumiko-keep, the teardown),
    CLAUDE.md rules 5-7 and a rule 11 (an eval only to do something), "How it
    works", the cost line, platform facts; PATTERNS.md; README (keys, own
    windows, turning it off). The two `sh -c` uses are gone (a two-step
    `runCommand`), so "never a shell" is now true.
  - [x] R15 low *Done:* install/uninstall skip their reload while Omarchy's
    guard says paused; `tests/install.sh` (3 checks).
  - [x] R16 low Names stay after Kumiko is off: *documented* (README,
    "Turning it off"); restoring them would flicker on every shell restart.
  - [x] R17 low *Done:* the cycle click uses Hyprland's own focused monitor.
  - [x] R18 low *Done:* the wheel moves along the row (Omarchy's
    `wheelSteps`). Widget test.
  - [x] R19 low *Done:* numbers (keys and the stepper) save once they settle
    and on closing (`pendingNumbers`, which replaces each row's own pending
    value and timer).
  - [x] R20 low *Done:* manifest text, CHANGELOG (Kumiko's section, then
    Konospaces'), shaders/README, the module's weights comment, 15 dead i18n
    keys. *Left for go-public:* `preview.png` (Konospaces' screenshot);
    TESTING.md stays as Konospaces' labelled log; zh-CN has no `help.*`
    (explanations are English only, P7's decision).
  - [x] R21 low *Done:* `tests/nested.sh` takes the instance started with its
    own config.
  - [ ] R22 tests (F) *Killed now (each mutation run):* M18, M21 (Lua), M27
    (`kumiko-layout`'s whitelist, stand-ins), Q2 (R10's test), Q4 (the same
    app in two places, a stand-in whose second start is late), Q5 (two saves
    in a row). *Still untested:* Q3 (the icon HoverHandler: offscreen can't
    hover; the harness still sets `pointerIcon`) and a real second widget
    instance (R5 and R10 are tested through one instance made to act as the
    second bar).
  - [x] R23 privacy Cody's names list, `~/Work` paths and a review path
    scrubbed from tracked docs and a test; history is go-public's call.
  - Round 1's weight: code +764 -191 lines (NameField and Stepper are 169 of
    them, replacing Omarchy's inputs; the layout reader went from a process
    chain to pure code), properties +21 -9 plus five FileViews; tests +372.
    Mutations (`tests/mutations.md`): 18 node/Lua, all killed; 11 in the
    widget test (288 checks), all killed (one survivor at first was
    redundant code, now removed).
  Round 2 (2026-11-26, at 3e2c155): reports `kumiko-review2-safety.md` and
  `-fit.md`, outside the repo (S2 = safety, F2 = fit). Verdicts: Lua safety
  now the best of the 44 (checked against hyprctl's routing); failures in the
  lifecycle around it. Mutations: S2 25/25 killed (node/Lua); F2 18/25
  (survivors below). Areas found in both rounds (watch for a third: then
  redesign, not patch): claims' lifecycle, settings-save integrity,
  automatic evals.
  - [x] R24 **critical** (S2-1) The bar-entry migration overwrites an
    existing kumiko.json: it runs before the file's first load
    (`fileExists` still false) and `save` merges into `{}`. Plausible (a
    Kumiko key in the bar entry), not on Cody's bar. Fix: remove the
    migration (Kumiko's own entry never held Konospaces' settings; dead
    since the new id), and `refreshFromDisk` marks the file as existing.
  - [x] R25 medium, common (F2-M1) Every visit to an empty named workspace
    sends a rename (an eval: configerrors emptied) and flashes the number.
    Fix: names as `default_name` workspace rules (verify they merge with
    Omarchy's own rules first), re-added by the Lua module from a runtime
    file like kumiko-keep; renames only for workspaces that exist.
  - [x] R26 medium (F2-M2) Stepper's wheel eats the panel's scrolling, and a
    touchpad swipe runs it to an end. Fix: drop the wheel (buttons and arrow
    keys remain).
  - [x] R27 medium, plausible (S2-2) An opening's claims take the user's own
    new windows of an app already arrived. Fix: a place's claim goes off when
    the place fills.
  - [x] R28 medium, rare (S2-3) Claims have no end of their own: a failed
    off-eval, a crash, a wedged queue. Fix: names stay recorded until the
    off-eval answers ok; the notifier sweeps stale claims when they lapse;
    a watchdog on the command queue.
  - [x] R29 medium, plausible (S2-4) Patterns and keep rules ignore guests
    after an unplug. Fix: no automatic opening on a number a guest holds;
    keep rules dropped there, and a home id away follows its guest number.
  - [x] R30 medium (S2-5) `saveAssigned` overwrites another workspace's
    pattern of the derived name. Fix: a unique derived name.
  - [x] R31 medium, plausible (S2-6) Title changes anywhere starve the
    opening's check (30 s openings). Fix: a throttle, not a restart.
  - [x] R32 medium (S2-7 = R11's question) One-window learning without
    evidence. **Cody agreed (2026-11-26)** to the stricter rule: an app is
    learned (and its window moved) only if starting it again raised the
    window it has (focused, or marked urgent: `raised()` from
    activewindowv2/urgent after the launches); a slow app is neither moved
    nor learned, and its window still comes. Widget test (a stand-in app
    whose second window comes 4 s late and raises nothing).
  - [x] R33 tests (F2-T1) R6's config error can hang the nested Hyprland
    (its error overlay); the harness has no timeouts and `waitidle` failures
    are ignored. Fix: errors without the overlay (`suppress_errors`),
    timeouts, `waitidle` as a check.
  - [x] R34 low (S2-8, F2-L2) A failed `clients -j` reads as "no windows":
    duplicate launches, an empty pattern saved. Fix: fail closed.
  - [x] R35 low (S2-10, marketplace class) A pattern named `__proto__`.
    Fix: refused by the allow-list; maps without a prototype.
  - [x] R36 low (S2-11) `next` passes the allow-list.
  - [x] R37 low (S2-12) A file briefly missing (an editor's rename-save)
    resets everything to defaults. Fix: re-check before resetting.
  - [x] R38 low (F2-L0) An every-visit opening in Kumiko's layouts holds and
    releases places when nothing changes (2 evals). The R12 rule, one door.
  - [x] R39 low (F2-L1) A failed pattern save says nothing. Fix: say so.
  - [x] R40 low (F2-L5) A Kumiko-layout pattern without the module writes
    `lua:` into Omarchy's mode file. Fix: skip the layout then.
  - [x] R41 low (F2-L10) A failed module probe reads as "gone". Fix: keep
    the last answer, retry once.
  - [x] R42 docs (F2-L6, L9, nits) Floating patterns restore apps not
    positions; turning it off leaves the module loaded until uninstall;
    review-notes (one Lua chunk in Workspaces.qml); SettingsPanel comment;
    PATTERNS.md's design half vs As built; CLAUDE.md counts; warnings logged
    once.
  - [x] R43 tests (F2 survivors) N1 guest labels, N9 capture rows, B1/B2
    kumiko-layout's refusal and float paths, Q1 an opening's deadline, Q2
    the focus step before a cycle from another bar, Q3 an unreadable file.
  - **Done (2026-11-26):** R24-R31, R33-R42, each with a test (widget 316
    checks, Lua 138, node suites; `tests/mutations.md`). R25 verified first
    in the nested Hyprland: `default_name` rules merge with Omarchy's own.
    R28's first test passed for the wrong reason (the ghost app got learned
    as one-window); it uses an app with no window anywhere now. For Q3 I
    added a pre-save guard against an unreadable file before running the
    test; the mutation check showed the file watcher already catches a
    permission change (it pauses saving), so the guard was redundant and is
    gone. R31's test first passed for the wrong reason too (its app was
    already on the workspace). R43: N1, N9, B1, B2, Q1, Q3 tested
    (each mutation killed); Q2 can't be tested offscreen (the widget has no
    window, so its monitor is the focused one), with R22's second-instance
    gap. R32 built with Cody's agreement. Round 2's weight: see the commit.
  - Accepted (rare or design, with reasons): S2-9 kumiko-keep has no owner
    check (a crash, or a plugin disabled while the shell was down, then a
    reload: keep rules come back until logout); F2-L3 Kumiko mirrors
    Omarchy's toggle steps (until upstream PR #19671); F2-L4 a plugin reload
    is treated as off (two evals per plugin update; a teardown can't wait);
    F2-L7 nested.sh starts its compositor with one dispatch to the desktop
    (to keep it hidden; say so in the harness); F2-L8 IME input in
    NameField and English refusal texts (zh-CN names by hand); plan IDs in
    older comments (strip at release prep).
  Round 3 (2026-11-27, at c01dc10): `kumiko-review3-safety.md`, `-fit.md`
  (outside the repo). Verdicts: injection safety holds (checked against
  hyprctl, RE2 and Hyprland's selectors); fit with Omarchy holds; idle cost
  zero. **The three watched areas came back a third time** (both
  reviewers say redesign, not patch): Hyprland state Kumiko adds (keep
  rules, claims, names, teardown and resend), settings saves, and the
  pattern engine's window judgments. Mutations: S3 24/25, F3 23/24 node/Lua,
  F3 0/3 QML.
  - Area A, Hyprland state: S3-F2 a keep rule whose turning off fails is
    dropped from the record anyway; F3-F3 every widget restart (any plugin
    change, any shell restart) sends evals (off, then on again), and without
    the module every reload re-sends names and keep rules; S3 held places
    lapse only at the next layout; F3-F6 the module keeps re-adding after
    Kumiko is off; untested: claims re-added after a reload mid-opening,
    names re-sent without the module, names reset on turn-off.
  - Area B, the engine's judgments: S3-F1 one-window learning takes the
    user's own focus for the app raising its window (moves it, learns it,
    pulls them back); S3-F5 a failed window read at the deadline leaves an
    opening running; a place with no app is moved under "start another";
    F3 design: "which window fills which place" is decided in four places
    (plan, check, probe, arrange); one opening runs on three clocks.
  - Area C, settings saves: S3-F4 = F3-F1 a save retried after a failed
    write never lands and a later save hides it; S3-F6 editing a pattern
    drops place fields Kumiko doesn't know; S3 two bars write the shared
    files from their own copies.
  - Patches (not in the areas): F3-F2 holding Enter or x deletes a pattern
    past "press twice" (key repeat); F3-C1 every window event remakes every
    chip and icon (923 icons in 84 min on Cody's bar); F3-F4 the layout menu
    can't scroll; S3-F3 a workspace scrolled past counts as a first visit;
    an automatic floating opening can reload past Omarchy's guard (the
    title-bar step); the Lua names parser takes control characters
    (untested); docs: stale migration text, right-click, PATTERNS.md's
    one-window text and Safety section, `preview.png`; ~70 comments citing
    plan IDs.
  - **Redesign proposal (for Cody's go, 2026-11-27):**
    - A. *Rule:* Kumiko's Hyprland state is one set the Lua module owns:
      the widget writes it to one runtime file (names, keep rules, an
      opening's claims and held places, each claim and hold with its expiry)
      and says "sync"; the module reconciles (adds, changes, turns off by
      diff) and ends what lapses on its own `hl.timer`. Without the module,
      the widget loads the same state code into Hyprland (one eval per
      Hyprland start or reload, the only eval that setup can't avoid), so
      both setups run one path. A restart costs one "I'm leaving" eval: the
      module waits a few seconds and turns everything off only if no new
      widget took the file over. *Removes:* kumiko-keep/-names/-rules and
      their three record-keeping schemes, applyKeep's diff, the claim
      confirmations, ruleTimes and the sweep, `reloaded()`/`namesLost`/
      `force`, the truncates, the three clocks (one expiry in the data).
    - B. *Rule:* one pure function decides which window fills which place
      (`PatternModel.assign`), used by plan, check, probe and arrange; one
      deadline per opening. One-window detection can't tell an app raising
      its window from the user focusing it (Hyprland has no signal for
      who): *option 1* only learn when the raise comes within ~1.5 s of the
      start (narrows, doesn't close); *option 2* never move or learn by
      itself: say "Signal didn't open a new window: mark it one-window in
      Kumiko's settings" (closes it; Signal is already marked on Cody's
      machine).
    - C. *Rule:* a save changes the one thing the user changed, in the file
      as it is on disk, and nothing else: path edits (set, remove, rename a
      key) applied to the raw JSON read just before writing, each validated
      on its own. *Removes:* `keepAsWritten`, merge's settings argument,
      every whole-map rebuild in Workspaces.qml and the engine, the
      unknown-fields and refused-entries classes; a failed write re-points
      the watcher.
    - **Decided (Cody, 2026-11-27): all three, in the order C, B, A, then a
      fresh review round. One-window detection stays as it is** (any raise
      of the open window after the start counts; S3-F1 accepted: Kumiko
      can't tell an app's raise from the user's focus, and Cody prefers the
      automatic learning). B's one-window part is therefore only moving
      the decision into the shared assign function, not changing it.
    - **A revised (Cody, 2026-11-27):** Kumiko's code goes inside Hyprland
      only with the module the user installs (the Nov 24 opt-in decision
      stands). With the module: the module owns the state and its timers as
      proposed. Without it: no code is loaded; the widget keeps sending the
      small quoted rule calls it sends today (names, keep rules, claims),
      including after each reload, and the README says so.
    - [x] C built (2026-11-27: `Settings.applyEdits`; +177 -127 lines; widget 324)  - [x] B built (2026-11-27: `PatternModel.fill`, one clock; +64 -40 lines)  - [x] A built (2026-11-27, as revised: confirmed keep-rule offs with a retry, the module's `kumiko.leaving` + `kumiko-alive`; widget 327)  - [x] round-3 patches (2026-11-27: held-key delete, ScriptModel chips and icons, menu scroll, visits need 400 ms in view, title-bar reload behind the guard, docs; widget 330)  - [x] round 4 (fresh reviewers), below
  Round 4 (2026-11-27, at 0032346): `kumiko-review4-safety.md`, `-fit.md`
  (outside the repo; S4 = safety, F4 = fit). Verdicts: injection, config
  writes, layout state, keys, settings integrity good (best of the 44); B
  and C simplified; **A did not**: revised A kept the no-module machinery
  (Cody's revision: nothing loaded into Hyprland without the module), so
  its "removes" list never happened, and A added `leaving`/`off`/
  `kumiko-alive`/`keepRetry` beside it. Teardown is decided in three places
  (PatternEngine, Workspaces, the module), and **area A failed a fourth
  time** in those seams (both reviewers, independently, reproduced it).
  Mutations: S4 27/33 node/Lua (2 real survivors); F4 33/38 node/Lua
  (survivors L1 same-second leave, B2 dock refresh, S4 33rd pattern, P9
  stale sizes, L7 class cap), **QML 0/3** (Q1 failed keep-off, Q2 Enter on
  Delete, Q4 no-module reload). All items below checked against the code.
  - [x] R44 medium, plausible (S4-M1 = F4-F1) One bar leaving turns Kumiko
    off while another bar runs it: the notifier's teardown sends
    `kumiko.leaving` (`PatternEngine.qml:728`) without asking whether another
    Kumiko widget lives, and `kumiko-alive` is written only at a widget's
    start (`:745`), so the module's `K.off` (6 s later) disables keep rules,
    resets names and empties both records. Two monitors, DP-*/HDMI sort
    before eDP-1, so the external bar is the notifier. Without the module the
    same teardown truncates both records under the surviving bar.
  - [x] R45 medium (S4-M2, in F4-F1) The records can't be restored once
    someone else empties them: `keepFile`/`namesRecord` don't watch their
    files and Quickshell skips a `setText` equal to its cache, so the
    survivor sends an eval on every new workspace, save and reload (each
    empties `configerrors`) for the rest of the session.
  - [x] R46 medium, rare (S4-M3) A config reload inside the module's 6 s wait
    kills its `hl.timer`: the records are never emptied and every later
    reload re-adds keep rules and names with Kumiko off, until logout.
  - [x] R47 low (F4-F4) Names are sent without waiting for Hyprland's answer
    (keep offs wait and retry; names don't).
  - [x] R48 low (S4-L2) Without the module, turning Kumiko off leaves its
    `default_name` rules until the next reload (the README says otherwise).
  - **Rule for area A, fourth time (proposal for Cody):** *Kumiko's shared
    Hyprland state (keep rules and names) is sent by one function, recorded
    through the view that read the record, and taken back only by the last
    Kumiko widget to leave; the module's leave decision survives a reload.*
    One `syncState` replaces `applyKeep` + `syncNameRules` (one compare per
    record, one eval, one confirmation and retry: R45, R47); one teardown in
    PatternEngine replaces the three (R48; Workspaces' goes); the last
    widget is known from a count every bar's widget shares in this shell (a
    `.pragma library` script: no file, no race at a mass teardown); the
    leave notice carries the leaving widget's start token instead of a time
    (a newer widget overwrote it = someone started: the same-second boundary
    goes, and a new widget started before the old one left is safe), and is
    kept in `kumiko-leaving` so a reload re-arms it (R46). Removes: two
    FileViews, `namesLost`, `namesTimer`'s separate path, Workspaces'
    teardown, the time compare. Adds: the count, the token, the leave file.
    **Decided (Cody, 2026-11-27): consolidate, as above.** *Built:*
    `PatternEngine.syncState` (keep rules and names, one eval, records read
    and written through the same view, cleared on a failure and retried);
    one teardown in PatternEngine (each widget its own opening; the last
    widget, from `Live.js`, the shared state: leaving with the run's token
    with the module, keep offs + names given back + both records truncated
    without); the module compares tokens, keeps the notice in
    `kumiko-leaving`, and decides or re-arms it at load before re-adding
    anything. Workspaces' names sync, `namesLost`, two FileViews and its
    teardown are gone. Tests: node (Live.js, the token call), Lua (token
    compare, an earlier timer, the notice across a reload, a fresh load
    deciding it), widget (a second widget instance: one bar going sends
    nothing and the rules hold; records emptied elsewhere written again and
    no eval for new workspaces; no-module reload; a failed keep-rule off
    sent again; no-module turn-off).
  - [x] R49 medium, plausible (F4-F2) Holding x, Delete or Enter deletes a
    pattern: the fresh-press window is 250 ms, Omarchy's repeat delay is
    250 ms (`input.lua:76`). Fix: a press counts only after a real key
    release (`Keys.onReleased`, not auto-repeat); clicks unaffected.
  - [x] R50 medium, plausible (S4-M4) A place with no app (no desktop entry
    at capture: a game, an AppImage, a terminal-started window) open
    elsewhere is moved under the default "start another"
    (`PatternModel.js:94`). P2's agreed rule: only one-window apps are moved.
    Fix: it's left where it is ("elsewhere").
  - [x] R51 low (S4-L1) Renaming a pattern onto the exact name of an entry
    the reader refused deletes that entry (the rename rebuild collapses the
    keys before the clash check). Fix: `applyEdits` refuses a rename onto an
    existing key.
  - [x] R52 tests (S4-T1..T4, F4 survivors) Two widget instances in the
    harness (S4's probe shows a second Loader works; also R22's gap); the
    no-module path (Q4); a failed keep-rule off (Q1); Enter on Delete (Q2)
    and a held key with a release gap; the leave across a reload (Lua); the
    exact-name rename clash; the no-app place; B2 the dock refresh, S4 the
    pattern cap, P9 sizes on a re-save, L7 the class cap.
  - [x] R53 cleanup (F4-F8) Dead: `cycleSetting`/`nextValue` (tests go
    through the panel), `merge`, `parseRuleNames`, `pressForget`/
    `confirmForget` and the "oneWindow" row; the stale doc comment in
    PatternModel; plan IDs and Cody's name in shipped comments.
  - [x] R54 docs (both) "A restart undoes nothing" (true for one bar, now
    for two); held places end at the next layout after their time (S4-L3);
    icons keyed by window, two `refreshMonitors` per switch; the panel's
    toggles; review-notes' static-check wording; README's "what lingers" and
    "a fresh window"; `install.sh`'s "never clobber" comment (S4-L6);
    CLAUDE.md status, counts and the `~/Work` paths (R23 missed two).
  - Round 4's weight: code +265 -217 lines (about 90 of each side are the
    plan IDs taken out of comments); QML properties +1 -4, FileViews +1 -3;
    one new script, `Live.js` (two shared variables: the count and the
    token, which nothing existing could carry: each widget only knows
    itself); the module +40 lines (the notice file, its resume at load).
    Tests +244 -69. Mutations of the round (`tests/mutations.md`): node/Lua
    14/14 killed, widget 7/7 killed (four runs, two each; baseline 345/345).
  - Accepted (with reasons): S4-L3 held places after a crash end at the next
    layout (a crash mid-opening, then no window event there); S4-L4 an
    unplug mid-opening (rare; the opening ends at its deadline); S4-L5 a
    window class over 256 characters or with control characters blocks a
    capture (no real app); S4-L6 uninstall's in-place rewrite (keeps the
    file's identity; a full disk mid-write); F4-F5 per-event identity pass
    (~1 ms here) and `binds -j` per reload; F4-F6 the panel's rows remade on
    a save (a half-typed name lost only if a save lands mid-typing); F4-F7
    zh-CN help (P7's decision) and English refusal texts (F2-L8).
  - For Cody: S4-D1 apps like VS Code focus their window on a bare launch, so
    any-raise learning moves the working window and learns the app as
    one-window (his rule, decided round 3; the reviewer suggests learning
    without moving the first time). **Cody (2026-11-27): keep as decided.** F4-F9 release: `preview.png`, his email
    as the author of every commit (history rewrite before go-public), README
    install and overview, TESTING.md.
  Round 5 (2026-11-27, at a8648df, deployed): `kumiko-review5-safety.md`,
  `-fit.md` (outside the repo; S5 = safety, F5 = fit). Verdicts: injection,
  config writes, layout state, keys, polling, theming, inputs all good, best
  of the 44; round 4's teardown (count, token, notice across a reload)
  works as written; live bar: 5 icons made in 30 minutes, log clean. No
  critical or high. Mutations: F5 node/Lua 40/42 (two survivors impossible
  with real data); QML 0/4 (W1 a reload never reaching `reloaded()`, W5 the
  key-release wiring, W2 the 400 ms visit filter, W4 the focus-order gate).
  - [x] R55 medium, plausible (S5-F1) A kumiko.json that can't be read at
    start (a typo, then a restart or login): Kumiko runs on defaults and
    `syncState` acts on them (keep rules off, names reset, records
    rewritten). Fix: no sync until the user's settings were read (a missing
    file counts as read).
  - [x] R56 medium, rare but can't be undone (S5-F2) `uninstall.sh` with the
    block's end line edited away deletes the rest of hyprland.lua. Fix:
    refuse, change nothing, say so.
  - [x] R57 low (S5-F4) Openings that can't start an app say nothing: an app
    whose desktop entry is gone is "missing", left out of the end message
    ("ready" with a place empty), and an opening of only such places shows
    nothing; at login DesktopEntries is empty for a moment, so a login or
    first-visit opening can find every app missing (and is marked opened).
    Fix: openings wait until the desktop entries are read; the end message
    names missing places; one opened by hand says so even when nothing came.
  - [x] R58 low (S5-N1) A double-click on Delete pattern deletes it. Fix: the
    confirm counts only once the arm is 400 ms old.
  - [x] R59 low (F5-F5) The settings panel's command hint doesn't quote the
    pattern name ("Workspace 3" breaks it). Fix: quoted.
  - [x] R60 low (S5-N7) The module's 6 s wait is shorter than a shell
    restart on a large bar (Omarchy's own script: "well past ten seconds"):
    rules off for a moment and re-sent. Fix: 20 s.
  - [x] R61 tests (F5-F2, S5-T, F5 W1/W2, S5-N5/N6) The real reload chain
    (`configreloaded` -> probe -> `reloaded()`) with an opening under way
    (its claim re-sent); the 400 ms visit filter; `origin()`'s guard;
    `test_static` catching any shell with `-c`.
  - [x] R62 docs PATTERNS.md "never takes" (a claim takes a window of the
    app the user opens during an opening, R27's residual); review-notes'
    static-check wording; renames of existing workspaces aren't taken back
    (names stay until the workspace closes, as the README says); the
    teardown's guess while the module probe hasn't answered.
  - Round 5's weight: code +35 -10, tests +112 -10. New properties: two
    bindings (`settingsRead` from the store, `appsKnown` from
    DesktopEntries, no state of their own) and `armedAt` (when the delete
    was armed: `confirmDelete` says which pattern, not when). Widget 357.
    Mutations of the round: 13/13 killed (node/Lua/static 5, uninstall 1,
    widget 7 in four runs).
  - **F1 done (2026-11-27):** rounds 4 and 5 found no critical or high, and
    every planted mutation of rounds 4-5 is killed (the skill's stop rule).
  - Accepted (with reasons): S5-F3 the teardown's eval isn't confirmed (the
    widget is going; a lost eval with the module leaves rules until logout,
    needs Hyprland to fail that one call); S5-F5 wall-clock deadlines (a
    clock jump mid-opening); S5-F6 a stale claim blocks reopening its
    workspace's pattern for up to 45 s; S5-N2 a refused edit on most rows
    snaps back without a message (only a file with two keys differing in
    case); S5-N3 class caps in characters vs bytes (no real app); S5-N4 =
    F5-F4 a held arrow on a choice row saves per step (cost, not safety);
    F5-F1 a keep rule created after a claim of the same app wins over it
    until the next reload (needs a pattern opened before its app got a keep
    rule, in one session; any reload puts claims last); F5-F3 a widget
    removed before its module probe answers takes the no-module path
    (right for a turn-off; a restart then costs one more eval); F5-F6 zh-CN
    help (P7) and IME (F2-L8); F5-F7 two bars' writes of `kumiko-rules`
    (the owner still turns its claims off); W4 the focus-order gate (cost
    only, no behaviour to observe); W5 real key events (offscreen nothing
    takes keyboard focus: the release is tested through the panel's
    function).
- [ ] F2 Measure idle and per-event cost; dGPU stays asleep.

### Release prep (go-public)

- [ ] CLAUDE.md current: status, rules, platform facts, Credits
- [ ] `docs/review-notes.md` current, ready to paste for the marketplace
  reviewer (what reaches Hyprland's Lua and why it's safe)
- [ ] Then run the `go-public` skill

## Testing

- Unit tests: Konospaces' JS and Python tests now; the pure JS ones stay
  after A2.
- The widget offscreen (A7), never on Cody's live bar without asking.
- Hyprland behavior in a hidden nested Hyprland (Latch's `tests/nested.sh`
  approach: headless outputs, its own D-Bus, nothing on the real desktop
  moves). Copy the harness into `tests/` in phase A.
- Live checks on the bar: record `~/.config/omarchy/shell.json` first,
  restore after, then `chezmoi status` in the maintainer's dotfiles.
- Keybinds: Cody presses real keys; simulated keys don't trigger binds.

## Log

- 2026-11-24: Workspace plugin review (44 repos) picked Konospaces as the
  base; native spike verified names, Lua layouts and the Super keys
  (`docs/research/`). Named Kumiko (Shoji mark, Matcha palette). Repo created
  private with Konospaces' full history; rename sweep done. Next: A1.
- 2026-11-24: A1 done (see A1's note). Next: A2.
- 2026-11-27: Strict review round 5 (on the deployed round-4 build): no critical or high; R55-R62 fixed (no sync before the settings are read, uninstall refuses a block with no end line, openings wait for desktop entries, double-click delete, 20 s leave wait); mutations 13/13, widget 357. F1 done. Round 5 fixes pushed, not deployed. Next: deploy, F2, release prep.
- 2026-11-27: Strict review round 4: no critical or high; area A (Kumiko's Hyprland state) failed a fourth time, consolidated with Cody's go (`syncState`, the last widget's teardown via `Live.js`, token + `kumiko-leaving`); R44-R54 done, mutations 21/21 killed, widget 345. Not deployed. Next: deploy (shell restart + hyprctl reload), round 5 on the consolidation, F2.
- 2026-11-27: Rounds 2-3 and redesigns C, B, A (revised) done (see F1).
- 2026-11-26: Strict review round 1: R1-R23 fixed or documented (R22 partly; R11's stricter learning is a question for Cody). All suites pass (widget 290+). Next: round 2 with fresh reviewers.
- 2026-11-25: P14 done (a shorter settings panel: set-and-forget groups behind summary rows; cd018d3, deployed). Phase P complete. Next: F.
- 2026-11-25: Cody's manual tests of phase P all passed ("This thing is working so great"). Next: F.
- 2026-11-25: P13 done (key hooks, Cody: augment Omarchy, never fight it); a SettingsStore race fixed. Phase P complete. Next: F (strict review).
- 2026-11-25: P4 (reserved places), P8, P10, P11, P12 done; P9 a README known issue. Left: P13 (keys, a design question for Cody), then F.
- 2026-11-25: P5, P6, P7 done (OSD progress; when a pattern opens; settings in pages). Left: P4 (his pick), P8 (clarify), P9 (Ghostty).
- 2026-11-25: Cody's first pattern test: phase P. P1-P3 done (icon clicks fixed, start another + one-window exception, layout button text). Next: P6, P7 (UI), P5; P4 waits on his pick.
- 2026-11-25: Overnight run done (Cody's /goal): U7, D5, D3, C3, E1-E6, E7 tests; all deployed. Next: show Cody patterns (none saved on his machine yet), confirm U7 interpretations, then F.
- 2026-11-25: Phase E built (E1-E6, E7's tests and notes): patterns save, open, arrange, keep, first visit. E3 done by geometry swaps instead of sorting in the Lua layouts. Left for Cody: try it, rename (not built), gaps (left out).
- 2026-11-25: C3 done (direct layout reader). Next: E1.
- 2026-11-25: D3 done (tests/layouts.nested.sh). Next: C3, then E1.
- 2026-11-25: D5 done (sizes in the instance's runtime folder). Next: D3 leftovers, C3, then E1.
- 2026-11-25: U7 done overnight (Cody's YASB tweak list, every item; deployed, his settings set to the YASB look). Next: D5.
- 2026-11-25: D5 added (sizes survive reloads for the session; from a side agent's note, scoped with Cody). Do it before E1.
- 2026-11-25: Cody agreed the pattern defaults (first visit; keep-here follows, "quietly" optional). Handoff to a new session; next E1.
- 2026-11-24: Patterns designed with Cody (`docs/PATTERNS.md`): capture, assign, open on first visit, keep-here per app (verified: a named runtime window rule opens new windows on their home workspace; same name replaces). Phase E rewritten as E1-E7.
- 2026-11-24: D installed on Cody's machine (dotfiles 0949d30); D2 confirmed with real keys after fixing the one-row grid (b97267d). Cody: "it worked GREAT". Next: D3's leftovers, E (scenes, needs Cody), U7 (his tweak list), F.
- 2026-11-24: D1, D4 done, D2 built (needs Cody's real keys), D3 partly (2x2 and 3-window grid in tests; 5/6 windows and window order after reload untested). Next: install the layouts on Cody's machine (his go), the key test.
- 2026-11-24: B5 done (Latch shows names). Phase B complete. Next: C4-C5, then D (Lua layouts).
- 2026-11-24: B4 done (unplug/replug keeps names; visitors keep their home name). Next: B5 (Latch).
- 2026-11-24: B3 done (rename in the settings panel). Next: B4 (two monitors), B5 (Latch), then C4-C5, D.
- 2026-11-24: Cody's YASB names set (in his dotfiles).
- 2026-11-24: B1, B2 done (names; 96 widget checks). Next: B3 (rename from the widget), B4, B5.
- 2026-11-24: U2, U4, U5, U6, U8 done (the settings panel). Next: B (names), then
  C3-C5, D, E. U7 waits for Cody's list.
- 2026-11-24: Cody decided U3 (left-click = layout menu by default) and U8
  (right-click = settings panel). Build order: the layout menu (U3 + C1/C2,
  writing Omarchy's mode file), then the panel (U8), then U2, U4, U5, U6 as
  its settings.
- 2026-11-24: A8 and A4 done: Kumiko is on Cody's bar (dotfiles b4413c6).
  His first-use feedback is phase U. Next: U1 (empty workspaces).
- 2026-11-24: A5 and A6 done (see their notes). Next: A8 with Cody (the
  first deploy replaces his stock workspace widget).
- 2026-11-24: A2 and A3 done, A4 half (see their notes). Planned with the
  marketplace in mind: one quoting function, an allow-list for typed names,
  `docs/review-notes.md` (the reviewer blocks untrusted text in Hyprland's
  Lua). Next: A5 (settings file), A6, then A8 (first deploy, with Cody).
- 2026-11-24: A7 done first (see its note). Found: a bare workspace name
  works in a dispatcher while that workspace exists (the click on "Media"
  passed); it fails only for one that doesn't exist yet. Rule 2 reworded;
  still dispatch by id. Rename facts in CLAUDE.md. Next: A2.
