# Kumiko: what's left

What's still open, the decisions not to reopen, and the review findings
already weighed and accepted. Everything built is described in `CLAUDE.md`
("How it works") and `docs/PATTERNS.md`; how it got there is in the git
history (each review round's commit says what it found and fixed). The
review reports themselves are kept outside the repo.

## Status (2026-11-27)

Built and in daily use on Cody's bar: names, icons, the layout button and
menu, Grid/Columns/Rows (optional Lua module), patterns, the settings panel.
Cody's manual tests passed (2026-11-25). Strict review (F1) done in five
rounds: rounds 4 and 5 found no critical or high, and every planted
mutation is killed (`tests/mutations.md`). Cost measured (F2): idle, no
process and no dGPU wake.

## Open

- [x] **F2: cost** (2026-11-27, the deployed build, 2 minutes of Cody's
  normal use): the dGPU stayed suspended (0 ms active; the shell holds no
  NVIDIA device), Kumiko started no process (the shell's only `hyprctl`
  calls were Omarchy's keyboard-layout widget's `devices`) and made no icon;
  the whole shell, every plugin, used 1.2% of one core (an upper bound).
  Per event: a workspace switch starts no process and sends no eval, and
  focus changes make no icon (widget tests); the PID fallback pass is about
  1 ms per window event (node, 5 windows by 141 entries).
- [x] **Release prep and go-public stages 1-4** (2026-11-27): README and
  media (made offscreen, `media/make/`), the release review (see below),
  1.0.0 public with its GitHub release.
- [ ] **Marketplace** (go-public stage 5): the submission (Konospaces is
  listed: say it's a hard fork), then the reviewer's rounds.
- [x] Konospaces' pre-fork test log kept, as `docs/konospaces-testing.md`.

## Decisions (don't reopen)

- **Hard fork of Konospaces** (MIT, `ef08005`), named Kumiko, id
  `io.github.cwilliams5.kumiko`, version 0.1.0, `clonedFrom:
  "omarchy.workspaces"`. Branding locked: Shoji mark, Matcha palette.
- **Distribution:** the marketplace; Grid/Columns/Rows as an optional Lua
  module loaded by one documented `require` line (`install.sh`). **Nothing
  of Kumiko's runs inside Hyprland without it**: the widget then sends
  quoted rule calls only, and again after each reload (2026-11-27).
- **Names:** in `kumiko.json`, given to Hyprland as its own workspace names
  (`default_name` rules); ids stay numbers; unique; never selector-like.
  Each monitor's block has its own names (names belong to the screen).
- **Layouts:** Hyprland's dwindle, master, scrolling, monocle, Omarchy's
  floating, Kumiko's Grid, Columns, Rows. Not a tiling window manager.
  Layout state only in Omarchy's mode files, never re-asserted. Sizes
  survive a config reload for the session only.
- **Keys:** the extras answer Omarchy's Super keys (focus and swap natively,
  resize binds beside Omarchy's that act only on Kumiko layouts). No key is
  taken; no default binds; patterns offer commands for keys of the user's
  own ("augment Omarchy, never fight it"). Dragging a window edge doesn't
  resize a Kumiko layout.
- **Clicks:** left-click on the layout button opens the layout menu (cycling
  like Super+L is a setting); right-click anywhere opens the settings panel,
  in pages, with set-and-forget groups behind summary rows. Workspaces shown:
  in use only, or 1 to N.
- **Patterns** (`docs/PATTERNS.md`): open on first visit by default; keep
  here follows you (quietly is optional); an app open elsewhere gets a fresh
  window by default (being moved surprised Cody); a one-window app is moved
  instead, learned when starting it again raised the window it has (any
  raise counts, the user's own focus included: Cody prefers the automatic
  learning; apps like VS Code that focus on a bare launch get learned too);
  a place with nothing to start is left where it is; in Kumiko's layouts the
  places are held open while it opens; the on-screen display shows progress.
- **Hyprland 0.56.2's tile bug** (a moved window not filling its tile): a
  README known issue, no workaround.
- **Shared state** (keep rules, names) is taken back only by the last Kumiko
  widget in the shell; with the module, 20 s after it left, unless Kumiko
  started again.

## Accepted findings (weighed, not fixed)

Rare or by design; a review that finds one again needs a new reason.

- A crash (no teardown), or the plugin disabled while the shell was down,
  then a reload: with the module, keep rules and names come back until
  logout (nothing tells the module Kumiko is gone).
- The teardown's one eval isn't confirmed (the widget is going); a lost one
  with the module leaves the rules until logout.
- A widget removed before its module probe answered takes the no-module
  path: right for a turn-off; a restart then costs one more eval.
- Without the module, a plugin reload is treated as off (keep rules off and
  back on: two evals per plugin update).
- Kumiko mirrors Omarchy's layout toggle steps in `src/bin/kumiko-layout` (until
  upstream PR #19671).
- A keep rule created after a claim of the same app wins over it until the
  next reload (a pattern opened before its app got a keep rule).
- A claim takes a window of its app the user opens during the opening.
- A stale claim (its off failed) blocks reopening that workspace's pattern
  for up to 45 s.
- Held places after a crash end at the workspace's next layout.
- An unplug mid-opening: late apps can land on the renumbered workspace.
- Deadlines and claim lifetimes use the wall clock (a clock jump mid-opening).
- Two bars' writes of `kumiko-rules` can drop the other's claim name (its
  owner still turns it off).
- A window class over 256 characters or with control characters blocks a
  capture; caps count characters in the widget, bytes in the module (no
  real app).
- `uninstall.sh` rewrites `hyprland.lua` in place (keeps the file's
  identity; a full disk mid-write).
- Per window event, the PID fallback pass over unmatched windows (~1 ms);
  per reload, `hyprctl binds -j` (the module probe).
- The settings panel remakes its rows on a save (a half-typed name is lost
  only if a save lands mid-typing); a held arrow on a choice row saves per
  step; a refused edit on most rows snaps back without a message.
- zh-CN: the panel's explanations and refusal texts are English; names in
  `NameField` take typed keys, not an input method.
- `tests/nested.sh` starts its hidden compositor with one dispatch to the
  desktop.
- Not testable offscreen: the icon hover, real key events (the key release
  goes through the panel's function), two bars as distinct notifiers.
- `kumiko.json` is created readable by other users (0644), like Omarchy's
  own config files.
- Without the module, Kumiko's eval after a reload empties Hyprland's
  config-error list (documented in the README; the module avoids it).

## Testing

Commands in `CLAUDE.md` ("Working on it"). `tests/mutations.md` is re-run
after each review round. The widget offscreen against a hidden nested
Hyprland; never on Cody's live bar without asking; keybinds are pressed by
Cody (simulated keys don't trigger binds). The nested desktop is sealed
(private bus that starts nothing, scratch HOME, outside launches on its bus;
CLAUDE.md "Working on it"): a test that needs a portal or dconf starts it on
the private bus itself, never by widening `tests/nested-bus.conf`. The rig
audit (2026-12-03) found the shell inside the media rig killing the real
clipboard watchers (its `pkill -f`): fixed with `pkill`/`killall`
stand-ins that reach only the rig's processes (`tests/test_rig.js`).
