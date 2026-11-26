# Notes for the marketplace review

Kept current during development, so the explanation is ready when Kumiko is
submitted. The Omarchy plugin marketplace's reviewer blocks untrusted text
from reaching Hyprland's Lua (`hyprctl dispatch` and `hyprctl eval` run Lua
in Omarchy 4.5). This is what Kumiko sends there, and why each piece is safe.

## What reaches Hyprland's Lua

Every command is built in one file, `WorkspaceModel.js`, and run as an argument
list (`hyprctl dispatch <expression>`, `hyprctl eval <lua>`), never through a
shell.

| Value | Where it comes from | How it's made safe |
|---|---|---|
| Workspace ids, slots | Hyprland (numbers) | `Number()`; slots are 1-10 |
| Window addresses | Hyprland | must match `^(0x)?[0-9a-f]{1,16}$` or nothing is sent (`isAddress`) |
| Monitor names, special and `name:` workspace names | Hyprland | `luaQuote` |
| Workspace names | the user's own `~/.config/omarchy/kumiko.json` | `Settings.readNames`, an allow-list, first: 1-32 characters, no control characters, no `"` or `\`, nothing Hyprland could read as a selector (a leading digit, `+`, `-`, `~`, `special`, `name:`, `empty`, `prev`, `e+1`-style); refused names are dropped with a warning, never repaired. Then `luaQuote` (`renameDispatch`) |
| Pattern names | the user's own `kumiko.json` | the same allow-list as workspace names (`Settings.readPatterns`); they never reach Lua at all, only the settings file |
| Window classes in patterns ("keep here" and the short-lived claims when a pattern starts an app) | captured from Hyprland, stored in the user's own `kumiko.json` | `Settings.readPatterns` first (1-256 characters, no control characters); then only inside a window rule's `match`, as an exact regex: every regex metacharacter escaped (`escapeRegex`), then `luaQuote` (`windowRule`). Rule names are Kumiko's own (`kumiko-keep-<n>-<n>`, `kumiko-claim-<n>-<n>`, checked by pattern) |
| Window classes while a pattern opens in Kumiko's layouts (reserved places) | the pattern in the user's own `kumiko.json` | the same check as above, then `luaQuote` as plain Lua strings (`reserveCall`), which `hypr/kumiko.lua` only compares with `==` against a window's class; at most 16, each 1-256 characters |
| Layout sizes in patterns | the user's own `kumiko.json` | numbers only: each must be a positive finite JSON number before it's written as a Lua number (`setWeights`); the Lua side checks again (`kumiko.set_weights`) |
| Swaps and moves when a pattern opens | Hyprland (addresses, workspace ids) | `isAddress`, `Number()` (`swapWindows`, `moveWindow`) |

Window titles never reach Lua: they're only shown, as plain text. App
classes reach it only as described above.

## What a pattern starts (not Lua)

A pattern stores each app as a desktop entry id. Opening one starts a missing
app the way Omarchy's own launcher does (`services/AppLibrary.qml`):
`uwsm-app -- gtk-launch <id>.desktop`, or `omarchy-launch-tui <the entry's
command>` for a terminal app, as an argument list (`Quickshell.execDetached`),
never through a shell, and only for an id that is installed
(`DesktopEntries.byId`). The id passes `Settings.appProblem` first: no path
separators, quotes, `$`, backticks, control characters, and no leading `-`
(it can't be taken for an option).

## The one quoting function

`luaQuote` (`WorkspaceModel.js`) escapes `"` and `\`, and writes every
control byte as a fixed-width decimal escape (`\010`), so a value can't end the
string literal or start a new statement.

`test_dispatch.js` proves it two ways:
- **Round trips:** hostile strings go through a real Lua interpreter, among
  them `"); error("not code") --`, every control byte, and `" .. os.execute("x") .. "`.
- **A recording stand-in:** every dispatch Kumiko builds runs against a
  stand-in Hyprland API that only records calls. Hostile monitor and
  workspace names arrive as data, and nothing else runs, renames included
  (even a name that skipped the allow-list stays data).

Mutation checks (2026-11-24) confirm the test fails if the quote or control
escaping, the address check, or dispatch-by-id is removed.

`test_patterns.js` runs hostile window classes (`"); os.exit(1) --`, long
brackets, backslashes, newlines, regex syntax, a NUL) through a real Lua
parser inside a rule: each arrives as exactly its escaped regex, and nothing
runs. The widget test (`tests/widget.test.sh`, section 19) opens patterns in
a hidden nested Hyprland: apps started through a `uwsm-app` stand-in that
opens test windows there, never on the desktop.

## Files Kumiko writes outside its settings file

- `~/.local/state/omarchy/workspace-layouts/<id>.lua`, only through
  `bin/kumiko-layout`, as Omarchy's own toggle writes it (a layout, from a
  fixed list).
- In this Hyprland instance's runtime folder
  (`$XDG_RUNTIME_DIR/hypr/<instance>/`), gone at logout: `kumiko-weights`
  (Grid/Columns/Rows sizes, written by `hypr/kumiko.lua`, parsed with
  patterns, never run), `kumiko-rules` (the names of the rules Kumiko added,
  to turn off ones no longer wanted), `kumiko-opened` (workspaces whose
  pattern opened this session).
