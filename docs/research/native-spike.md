# Native spike, 2026-11-24 (nested Hyprland 0.56.2, the nested harness from Latch's tests/nested.sh)

Hidden nested Hyprland, two headless 1920x1080 outputs. Nothing on the real
desktop was touched. Config extra: `docs/research/native.lua`.

| Test | Result |
|---|---|
| `hl.workspace_rule({ workspace = "3", default_name = "Media" })` | ws keeps **id 3**, `hyprctl workspaces -j` name = **"Media"**; Lua `hl.get_workspace("3").name` = "Media" |
| + `persistent = true` in the config | ws 3 "Media" exists from login, empty |
| `hl.dsp.focus({ workspace = "Media" })` (bare name) | **error "Bad workspace"** here, because ws 3 was empty and had been destroyed. Later (widget test): a bare name works while the named workspace exists. Dispatch by id. |
| `hl.dsp.focus({ workspace = "name:Media" })` | creates a **different** workspace (id -1337) named Media: never address a default-named ws by `name:` |
| `monitor:set_workspace({ workspace = "Media" })` (Omarchy monitor-workspaces.lua:330 path) | **works**: finds ws 3 by name and moves it |
| `hl.layout.register("grid", ...)` + rule `layout = "grid"` | silently ignored (falls back to dwindle) |
| same + rule `layout = "lua:grid"` | **works**, live: 5 windows re-tile into 3x2 cells (620x513 each) |
| `lua:columns` (ctx:column) / `lua:rows` (ctx:row) | **work**: 3 full-height columns / 2 full-width rows |
| rule naming `lua:rows` **before** `hl.layout.register("rows")` | works once registered: load order not an issue |
| `hyprctl workspaces -j` `.tiledLayout` for a Lua layout | **misreports** (showed `lua:grid` for a `lua:columns` and a `lua:rows` ws); Lua `hl.get_workspace(id).tiled_layout` is correct |
| `on_created_empty = "foot ..."` rule on ws 5, then focus ws 5 | app launched onto ws 5 when the ws was first created |
| Omarchy `-current` sed `mode = "\([a-z]*\)"` on `mode = "lua:grid"` | **no match** (colon) → falls back to hyprctl tiledLayout (which misreports). Upstream PR #15599 "Read Lua layout names back from the saved mode files" |
| runtime rule `layout = "master"` on a fresh ws | works (`tiledLayout` = master) |

Implications:
- Names: `default_name` + `persistent` in a Lua file = real Hyprland names
  that Transom/Latch/hyprctl see, ids unchanged so Super+N, Omarchy's
  per-monitor blocks and the layout state files (keyed by id) are unaffected.
  Caveat: per-monitor blocks mean monitor 2's "3" is id 13 (needs its own rule).
- Layouts: Grid/Columns/Rows are ~5 lines of Lua each; select with
  `layout = "lua:<name>"`. Omarchy's `o.workspace_mode({ workspace = "3",
  mode = "lua:grid" })` passes the mode straight to `hl.workspace_rule`, so
  writing that into `~/.local/state/omarchy/workspace-layouts/3.lua` would be
  restored at login by Omarchy itself; Super+L from it goes to dwindle; the
  built-in bar shows the tiling glyph; `-current` can't read it back until
  #15599 (a widget can read Lua's `tiled_layout` instead).

## Paint + resize check (same day)
- Screenshot `docs/research/grid5.png` (TEST-A, 5 foot windows, `lua:grid`): every
  window's content fills its tile, borders and gaps correct, focus border
  follows; no paint glitch seen (cf. Hyprland #16113/#16669). The naive grid
  leaves the 6th cell empty with 5 windows (a better provider stretches the
  last row; Tableau's Mosaic does).
- `hl.dsp.window.resize({ x = -200, relative = true })` on a `lua:grid`
  window: **no effect** (geometry unchanged). A Lua layout must implement
  resizing itself (the provider gets `layout_msg`); dwindle/master keep
  Omarchy's Super+-/= resize.

## Omarchy's Super keys on a custom Lua grid (2026-11-24, `docs/research/keys.lua`)
2x2 `lua:grid`, 4 windows, each command as Omarchy's binds dispatch it (`bindings/tiling.lua`):
| Key (Omarchy) | Dispatcher | Result on `lua:grid` |
|---|---|---|
| Super+arrows | `hl.dsp.focus({ direction })` | **works**, by geometry (r, d, l all landed right) |
| Super+Shift+arrows | `hl.dsp.window.swap({ direction })` | **works** in a 2x2 (swap r, then d, both correct) |
| Super+-/= | `hl.dsp.window.resize({ relative })` | **no effect** |
| (new) | `hl.dsp.layout("grow 0.15")` → provider `layout_msg` | **works**: left column 50% → 65%, live |
So resize is the only gap, and a layout message closes it: a Kumiko bind on the
same keys (Hyprland runs every bind on a combo, per its docs; not key-tested here)
that only acts on Kumiko-layout workspaces, alongside Omarchy's untouched binds.
Not tested: Super+mouse drag (move likely via the algorithm's movedTarget; mouse
resize won't reach a Lua layout), larger grids' swap order, order after reload.

## Renaming (2026-11-24, during the widget harness)
- `hl.dsp.workspace.rename({ workspace = "2", name = "Media" })` works; `{ id = 2, ... }` and positional forms are errors.
- `rename({ workspace = "2" })` and `name = ""` both leave an **empty** name (not "2").

## Window rules at runtime ("keep here", 2026-11-24, nested)
- `hl.window_rule({ name = "kumiko-keep-x", match = { class = "^(test-chrome)$" }, workspace = "1 silent" })`
  added with `hyprctl eval`: a new window of that class, launched while
  workspace 3 is focused, **opens directly on workspace 1** (no move after
  opening); focus stays on 3 with `silent`.
- Re-adding a rule with the **same name replaces it** (disabling the latest
  handle left no older copy active), and re-adding it with `enabled = false`
  turns it off. So Kumiko manages "keep here" rules by name, no handles kept.
- Rules added at runtime last until a config reload: re-apply on
  `configreloaded` (as names are).
