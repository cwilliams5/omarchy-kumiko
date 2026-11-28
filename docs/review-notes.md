# Notes for the marketplace review

Kept current during development, so the explanation is ready when Kumiko is
submitted. The Omarchy plugin marketplace's reviewer blocks untrusted text
from reaching Hyprland's Lua (`hyprctl dispatch` and `hyprctl eval` run Lua
in Omarchy 4.5). This is what Kumiko sends there, and why each piece is safe.

## What reaches Hyprland's Lua

Every piece of Lua the widget sends is built in one file, `WorkspaceModel.js`,
and leaves through one function there, `hyprctl(verb, lua)`, as an argument
list (`hyprctl dispatch|eval|repl <lua>`). Nothing runs through a shell
(`test_static.js`, a pattern check of the QML, fails on a shell started
with `-c` and on a literal `hyprctl` eval, repl or dispatch argument list
built anywhere else; the behaviour tests in `test_dispatch.js` and the
widget test carry the real weight). The one other place that writes Lua is
`src/bin/kumiko-layout`, Omarchy's own layout step: `o.workspace_mode({ workspace
= "<id>", mode = "<mode>" })` from a numeric id and a mode from a fixed list,
refused otherwise before anything runs (tested with hostile modes in
`test_dispatch.js`).

| Value | Where it comes from | How it's made safe |
|---|---|---|
| Workspace ids, slots | Hyprland (numbers) | `Number()`; slots are 1-10 |
| Window addresses | Hyprland | must match `^(0x)?[0-9a-f]{1,16}$` or nothing is sent (`isAddress`) |
| Monitor names, special and `name:` workspace names | Hyprland | `luaQuote` |
| Workspace names | the user's own `~/.config/omarchy/kumiko.json` | `Settings.readNames`, an allow-list, first: 1-32 characters, no control characters, no `"` or `\`, nothing Hyprland could read as a selector (a leading digit, `+`, `-`, `~`, `special`, `name:`, `empty`, `prev`, `next`, `e+1`-style; nor `__proto__`, `constructor` or `prototype`, which would be an object's own machinery as a pattern name); refused names are kept in the file but never used, with a warning on the settings panel. Then `luaQuote` (`renameDispatch`, and `nameRules`: `default_name` workspace rules) |
| Pattern names | the user's own `kumiko.json` | the same allow-list as workspace names (`Settings.readPatterns`); they never reach Lua at all, only the settings file |
| Window classes in patterns ("keep here" and the short-lived claims when a pattern starts an app) | captured from Hyprland, stored in the user's own `kumiko.json` | `Settings.readPatterns` first (1-256 characters, no control characters); then only inside a window rule's `match`, as an exact regex: every regex metacharacter escaped (`escapeRegex`), then `luaQuote` (`windowRule`). Rule names are Kumiko's own (`kumiko-keep-<n>-<n>`, `kumiko-claim-<n>-<n>`, checked by pattern) |
| Window classes while a pattern opens in Kumiko's layouts (reserved places) | the pattern in the user's own `kumiko.json` | the same check as above, then `luaQuote` as plain Lua strings (`reserveCall`), which `hypr/kumiko.lua` only compares with `==` against a window's class; at most 16, each 1-256 characters |
| Layout sizes in patterns | the user's own `kumiko.json` | numbers only: each must be a positive finite JSON number before it's written as a Lua number (`setWeights`); the Lua side checks again (`kumiko.set_weights`) |
| Swaps and moves when a pattern opens | Hyprland (addresses, workspace ids) | `isAddress`, `Number()` (`swapWindows`, `moveWindow`) |
| Any of the above, on its way to `hyprctl` | | `hyprctl` routes a request by searching all of its text for `/--batch`, `/hyprsunset`, `/plugin` and the like, before `/eval` (hyprctl's `main.cpp`), so a `/` inside a quoted name would split it into commands of its own. `luaQuote` writes `/` as `\047`, and `hyprctl()` refuses any chunk that still has one. It also pads a request that would be exactly k × 1023 bytes, which would stall Hyprland's IPC for 5 s |

Window titles never reach Lua: they're only shown, as plain text. App
classes reach it only as described above. Names are typed into Kumiko's own
field (`NameField.qml`), and numbers set with `Stepper.qml`: no native text
input anywhere, so nothing reads the clipboard by itself.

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
control byte and `/` as a fixed-width decimal escape (`\010`, `\047`), so a
value can't end the string literal, start a new statement, or reroute the
request inside `hyprctl` (above).

`test_dispatch.js` proves it two ways:
- **Round trips:** hostile strings go through a real Lua interpreter, among
  them `"); error("not code") --`, every control byte, and `" .. os.execute("x") .. "`.
- **A recording stand-in:** every dispatch Kumiko builds runs against a
  stand-in Hyprland API that only records calls. Hostile monitor and
  workspace names arrive as data, and nothing else runs, renames included
  (even a name that skipped the allow-list stays data).

Every builder is also fed `x/--batch;eval kumikoPWN=1;` and similar, and no
output may contain a `/`; the widget test applies such a name in the nested
Hyprland and checks nothing ran.

Mutation checks (2026-11-24, again 2026-11-25) confirm the tests fail if the
quote, control or `/` escaping, the padding, the address check,
dispatch-by-id or `kumiko-layout`'s whitelist is removed.

`test_patterns.js` runs hostile window classes (`"); os.exit(1) --`, long
brackets, backslashes, newlines, regex syntax, a NUL) through a real Lua
parser inside a rule: each arrives as exactly its escaped regex, and nothing
runs. The widget test (`tests/widget.test.sh`, section 19) opens patterns in
a hidden nested Hyprland: apps started through a `uwsm-app` stand-in that
opens test windows there, never on the desktop.

## Files Kumiko writes outside its settings file

The widget never writes `hyprland.lua` or `shell.json`. The optional
`install.sh`, run by the user, links `~/.config/hypr/kumiko.lua` to the
plugin's `hypr/kumiko.lua` and appends one marked block to
`~/.config/hypr/hyprland.lua` (a guarded `require_optional` line that does
nothing once the plugin is gone); `uninstall.sh` takes both out again, byte
for byte (`tests/install.sh`). Both skip their `hyprctl reload` while Omarchy
has reloads paused.

- `~/.local/state/omarchy/workspace-layouts/<id>.lua`, only through
  `src/bin/kumiko-layout`, as Omarchy's own toggle writes it (a layout, from a
  fixed list).
- In this Hyprland instance's runtime folder
  (`$XDG_RUNTIME_DIR/hypr/<instance>/`), gone at logout: `kumiko-weights`
  (Grid/Columns/Rows sizes, written by `hypr/kumiko.lua`, parsed with
  patterns, never run), `kumiko-rules` (the names of the rules Kumiko added,
  to turn off ones no longer wanted; a claim's line has when it was added),
  `kumiko-opened` (workspaces whose pattern opened this session),
  `kumiko-names` (the workspace names, `<id><TAB><name>`, which
  `hypr/kumiko.lua` adds as `default_name` workspace rules at each config
  load: data, never run; emptied when Kumiko is turned off),
  `kumiko-keep` (the keep-here rules, `name<TAB>workspace<TAB>0|1<TAB>class`,
  which `hypr/kumiko.lua` re-adds at each config reload: the classes are
  parsed as data and escaped for the rule's regex, never run; emptied when
  Kumiko is turned off).

When the widget goes away (turned off, removed, the shell restarting, a
monitor's bar removed), it turns off its opening's claims and lets go of any
places it held, with one detached `hyprctl eval` (nothing from the plugin
folder, which `omarchy plugin remove` deletes at once). Keep rules and names
are taken back only by the last Kumiko widget in the shell (a count every
bar's widget shares, `Live.js`), so one monitor's bar going leaves them to the
other: without the Lua module they go off in the same eval and their records
are emptied (`truncate`); with the module the eval only tells it Kumiko left
(`kumiko.leaving(20, "<token>")`, the token digits only, quoted), and the
module turns them off and empties the records itself after 20 seconds, only if
`kumiko-alive` still holds that token (a widget starting writes its run's
token there), so a shell restart or a plugin reload undoes nothing. The
notice is kept in `kumiko-leaving` (`token<TAB>time`, read as data), so a
config reload during the wait takes it up again.

## Helpers and their lifetime

Every helper process (each `hyprctl` call, the `find` over `/proc/<pid>/exe`
for app icons, `xdg-terminal-exec --print-id`, `src/bin/kumiko-layout`) runs
through one function, `Policy.bounded(seconds, argv)`:
`timeout <s> setpriv --pdeathsig KILL <argv>`. The deadline ends a call
that hangs; the death signal ends the command if its `timeout` is killed
(Omarchy unloading the plugin kills a process's direct child only).
`test_patterns.js` checks that the command really dies with
it, and `test_static.js` fails on a helper started any other way. The
commands inside `src/bin/kumiko-layout` have deadlines of their own. Nothing
stays running: no resident process, no polling, no timer at idle.

## Text on screen

Everything Kumiko draws from outside text (window titles, app names,
workspace and pattern names) is `Text.PlainText`. Tooltips are drawn by
Omarchy's bar (plain text too); Kumiko still never hands it a `<`
(`safeTooltip` shows it as `‹`), so no host could read markup in a title.
No native text input exists (`NameField`, `Stepper`; `test_static.js` fails
on one), so Qt never reads the clipboard into a field.

## The shaders

`shaders/*.frag.qsb` are the compiled form of the `.frag` sources beside
them, built with `qsb` from qt6-shadertools 6.12.0; rebuilding them gives
the same bytes (command and SHA-256 in `shaders/README.md`, and
`test_static.js` rebuilds and compares them).

## install.sh and uninstall.sh

Optional, run by the user, only for the Grid/Columns/Rows layouts. They
touch two things: one marked block at the end of `~/.config/hypr/hyprland.lua`
(a `require_optional` line, which does nothing once the plugin is gone) and
the link `~/.config/hypr/kumiko.lua`. Only Kumiko's own link is ever
re-pointed or removed (one to a Kumiko folder's `hypr/kumiko.lua`); any
other file or link there is left alone. `uninstall.sh` refuses a block whose
end line was edited away (removing it would take what follows), rewrites the
file in place (same inode and mode) and cleans up its temporary copy.
`install.sh` stops only on config errors that are Kumiko's, and a failed
install takes back what it added. Neither reloads Hyprland while Omarchy's
reload guard is paused. `tests/install.sh` runs each of these.
