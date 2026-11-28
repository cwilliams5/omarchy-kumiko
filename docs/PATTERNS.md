# Patterns: design

> The sections up to "As built" are the design as first drawn (2026-11-24),
> kept for the reasons behind it. Where they differ, **"As built" is what
> Kumiko does**: an app open elsewhere is started again by default (not
> brought), patterns are saved from the layout menu, gaps were left out, and
> one-window apps are learned (not a fixed list).

Decided with Cody, 2026-11-24 (phase E of `docs/PLAN.md`). A **pattern** is a
workspace's arrangement saved for reuse: its layout and spacing, and the app
in each place. Kumiko craftsmen give their patterns names (asanoha, goma); so
does Kumiko ("Music", "Code").

## What a pattern holds

- **Layout:** one of Kumiko's (`lua:kumiko-grid`, `-columns`, `-rows`) or
  Hyprland's (dwindle, master, monocle, scrolling), with Kumiko's sizes
  (the weights its layouts keep) and the workspace's gaps.
- **Places,** in order: each one **an app** (its desktop entry, which says how
  to start it, and the window class captured with it, which says which window
  is it) and two choices:
  - **Keep here** (off by default): new windows of this app always open on
    this workspace, whatever workspace they were started from. Cody's
    example: the browser lives on workspace 1, so a Chrome window opened from
    workspace 3 opens on 1. A Hyprland window rule by class does it, so the
    window *opens* there, nothing moves after the fact (verified in the
    nested spike, `docs/research/native-spike.md`). It takes you there,
    since you asked for the window; a "quietly" variant stays put.
- **If an app is already open elsewhere** (per pattern; default **bring it
  here**): move that window into its place instead of starting another.
  Single-window apps (Chrome web apps, Spotify) are always brought, since a
  second launch only focuses the first.

## Making one: capture

Arrange a workspace by hand (any layout, sizes, swaps), then right-click
Kumiko → **Save as pattern…** and name it. Kumiko records the layout, the
sizes and gaps, and each window's app and class, in slot order. Nothing is
drawn. A small editor in the settings panel changes what capture can't see:
the per-app switches, the "already open" choice, removing a place, renaming
or deleting a pattern.

## Using one

- **Assign** a pattern to a workspace: in the settings panel, beside the
  workspace's name (Media → Music). A workspace has at most one.
- **Open** it, by any of these (Cody wants all four):
  - **On first visit** (the default for an assigned pattern): the first time
    you go to that workspace in a session, its apps open and fall into place.
    Login stays fast.
  - **At login** (a setting): every assigned pattern opens when the session
    starts.
  - **Right-click or the layout menu:** "Open Music here" on any workspace,
    assigned or not.
  - **Commands** for keys of your own: `omarchy-shell kumiko openPattern
    <name>`, `savePattern <name>`. Kumiko binds no keys itself (CLAUDE.md,
    rule 4); the README gives lines to paste into `bindings.lua`.
- Opening never closes anything, and never takes a window from another
  workspace unless it's one of the pattern's apps (what to do with those is
  the pattern's choice). While it waits for an app, a window of that app you
  open yourself goes to its place too (a rule by class can't tell them
  apart). Apps already in their place stay; missing ones
  start; a window of the user's in one of the places gives way to the
  pattern's app, on the same workspace.

## How it works

1. **Placement without races** (i3's "placeholders"): a pattern's workspace
   uses a Kumiko layout that sorts windows into places by app (matching the
   captured class), so apps land in their place whenever they appear, in any
   order, however slowly. Windows that aren't the pattern's take the
   remaining space after the places. For Hyprland's own layouts, places
   follow the order apps open in, so they're started one at a time. (As
   built: apps start together, and a few swaps by geometry put each in its
   place at the end, in any layout; in Kumiko's own layouts the places are
   held while it opens, P4. See "As built".)
2. **Starting apps:** by desktop entry, as argv, the way Omarchy starts apps
   (`uwsm-app -- <entry>.desktop`), onto the workspace (a `workspace` rule on
   the launch). Never a command string from the settings file.
3. **Claims** for apps that open into a process that's already running
   (Chrome and its web apps): "the next window of this class, within 30 s,
   goes to workspace N" (omaplace's tickets).
4. **Keep here:** one named window rule per kept app
   (`kumiko-keep-<workspace>-<n>`), added when a pattern is assigned,
   re-added after every config reload, and re-added disabled when it's
   unassigned or switched off.
5. **First visit:** Kumiko already sees Hyprland create a workspace
   (as built: `workspacev2`, a workspace coming into view); an assigned
   pattern that hasn't opened this session
   opens then. "This session" is a marker in `$XDG_RUNTIME_DIR`, so a shell
   restart doesn't open everything again.

## Safety (CLAUDE.md, rule 6; `docs/review-notes.md`)

- Pattern names pass the same allow-list as workspace names.
- Apps are desktop entry ids from the user's own installed apps, checked
  against `DesktopEntries` before use; launched as argv.
- Window classes reach Hyprland inside a rule's `match` (regex characters
  escaped, through `luaQuote`: matched exactly), or as plain quoted strings
  the Lua module compares with `==` (held places); no `/` ever reaches
  `hyprctl` (`docs/review-notes.md`).
- Nothing from a window's title reaches Lua.

## Not in the first version

- Drawing a pattern from scratch (capture covers it; an editor could come).
- Files or URLs per place (Apptorium's Workspaces does this; later, maybe).
- Patterns across monitors (one pattern, one workspace).

## As built (2026-11-25)

The design above, with these changes found while building (`docs/PLAN.md`
E1-E7 has the details):

- **Placement.** In Kumiko's own layouts (Grid, Columns, Rows) the places
  are held open while a pattern opens: a slot per place, empty ones too, and
  each app lands straight in its own, so nothing moves as they arrive (Cody's
  pick after his first test). At the end Kumiko lines Hyprland's window
  order up with the slots and lets go, so the user's own swaps work. In
  Hyprland's layouts, once the windows have arrived, a few swaps worked out
  from each place's captured position put them in order.
- **One choice per app for "keep here":** off, yes (follow), quietly.
- **An app open elsewhere: start another, by default** (Cody, after his first
  test: being moved surprised him), or move it here, or leave it. **The
  exception: a one-window app** (Signal) can't start another, so it's moved
  here instead. Kumiko learns which apps those are the first time (started
  again, the app raised the window it has and no new one came; it moves the
  open one and brings you back if it pulled you away) and remembers them
  (`oneWindowApps`). An app that's only slow to open a second window raised
  nothing, so it's neither moved nor learned (Cody, 2026-11-26). A place
  with nothing to start (no desktop entry at capture: a game, an AppImage, a
  terminal-started window) whose window is open elsewhere is left there.
- **Claims for every app a pattern starts**, not only single-process ones.
  Omarchy starts apps in a uwsm scope, so a rule tied to the launch's process
  can't follow them; a short-lived rule by class does.
- **Gaps left out.** Omarchy sets gaps for every workspace, so a capture has
  none of its own to record.
- **Rename** is a row per pattern in the settings panel; its workspace
  assignments follow it.
- **After Cody's first test (plan phase P, 2026-11-25):** each pattern says
  when it opens by itself (first visit, every visit, at login, by hand: for
  patterns kept only to save), what an automatic opening does on a workspace
  that has windows (fill in, only its own apps, only if empty), and whether
  the layout menu lists it. One-window detection is the user's to control
  (on or off, how long to wait, remember or not; per app Auto, One window,
  Several). Omarchy's on-screen display shows the progress. Keys are the
  user's: Kumiko gives commands to bind (`openAssigned`, `saveAssigned`,
  `openPattern <name>`), never keys of its own.
- **"Save as a pattern…" is in the layout menu**, since right-click opens
  the settings panel.

## Prior art (what we learned from)

- Omarchy plugins reviewed 2026-11-24 (a review of 44 workspace plugins,
  kept outside this repo):
  imryiuk's Workspace Profiles (drawn trees, rebuilt by preselect; fiddly),
  ReidenXerx's Tile Blueprints (apps land in their tile whenever they open:
  no race), bjarneo's Workspace Layout (learns a web app's real class),
  felipecpaiva's omaplace (argv launches, claims, single-instance apps
  brought over), novuon's Tableau (closed every window first: never), and
  Omarchy's own unmerged PR #18858, "Scenes".
- Elsewhere: PowerToys Workspaces (capture, then one click), Moom and
  Rectangle Pro (saved layouts), Apptorium's Workspaces (project app sets),
  i3/sway `append_layout` (placeholders that windows fill as they appear).
