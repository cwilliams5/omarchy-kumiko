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
- [ ] **Release prep**, then the `go-public` skill:
  - README: a showcase (its own session with Cody): an overview of names,
    icons and the layout button, screenshots; `preview.png` is still
    Konospaces' bar.
  - `docs/review-notes.md` current, ready to paste for the marketplace
    reviewer (what reaches Hyprland's Lua and why it's safe).
  - `TESTING.md` is Konospaces' pre-fork log (labelled): keep or drop.
  - CLAUDE.md current (status, rules, platform facts, Credits).

Release review (go-public stage 3, 2026-11-27): a correctness review of the
changes since round 5 and the README's claims, and a prediction of the
marketplace reviewer (`kumiko-release-*.md`, outside the repo). No critical
or high. Fixed, each with a test: a pattern save with unread sizes refused
(it replaced them with none); helpers die with the plugin (`Policy.bounded`,
`setpriv --pdeathsig`); shader provenance (`shaders/README.md`, a rebuild
test); nothing synced before the settings' first read; the sweep waits while
they're unread; a reload without the module while unread empties the
records; an app learned only once its move worked; the command hint in
single quotes; tooltips without visible entities; `install.sh` and
`uninstall.sh` touch only Kumiko's own link, install stops only on its own
config errors and takes its changes back on failure, uninstall cleans up its
temporary copy; the manifest's default bar section is "left" (the install
question's Enter kept Kumiko off its slot); the README corrected (14 claims).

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
- Kumiko mirrors Omarchy's layout toggle steps in `bin/kumiko-layout` (until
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
Cody (simulated keys don't trigger binds).
