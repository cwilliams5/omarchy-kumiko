# Notes for the marketplace review

Kept current during development, so the explanation is ready when Kumiko is
submitted. The Omarchy plugin marketplace's reviewer blocks untrusted text
from reaching Hyprland's Lua (`hyprctl dispatch` and `hyprctl eval` run Lua
in Omarchy 4.5). This is what Kumiko sends there, and why each piece is safe.

## What reaches Hyprland's Lua

Every command is built in one file, `WorkspaceModel.js`, and run as an argument
list (`hyprctl dispatch <expression>`), never through a shell.

| Value | Where it comes from | How it's made safe |
|---|---|---|
| Workspace ids, slots | Hyprland (numbers) | `Number()`; slots are 1-10 |
| Window addresses | Hyprland | must match `^(0x)?[0-9a-f]{1,16}$` or nothing is sent (`isAddress`) |
| Monitor names, special and `name:` workspace names | Hyprland | `luaQuote` |
| Workspace names | the user's own `~/.config/omarchy/kumiko.json` | `Settings.readNames`, an allow-list, first: 1-32 characters, no control characters, no `"` or `\`, nothing Hyprland could read as a selector (a leading digit, `+`, `-`, `~`, `special`, `name:`, `empty`, `prev`, `e+1`-style); refused names are dropped with a warning, never repaired. Then `luaQuote` (`renameDispatch`) |
| Scene commands (phase E) | the user's own `kumiko.json` | launched as argv through `uwsm-app`, not built into Lua; only the workspace id goes into a rule |

Window titles and app classes never reach Lua: they're only shown, as plain
text.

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
