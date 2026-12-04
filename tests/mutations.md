# Mutation checks

One-line regressions planted in a scratch copy of the repo, one at a time,
then the suites run: each must make a test fail. A mutation that passes means
that behaviour isn't really tested. Re-run the list after each review round,
and add one for every fix. Never mutate the working copy.

The node and Lua suites run in seconds; the widget test takes about five
minutes a mutation (one at a time: the nested Hyprland has one state folder;
two mutations whose catching checks are far apart can share a run).

## Node and Lua (`for t in tests/test_*.js; do node "$t"; done`, `lua tests/layouts.test.lua`)

Files under "Where" are in `src/` unless a folder is given.

| What's undone | Where | Caught by |
|---|---|---|
| `luaQuote` no longer escapes `/` | WorkspaceModel.js `luaQuote` | test_dispatch.js |
| No padding at k × 1023 bytes | WorkspaceModel.js `hyprctl` | test_dispatch.js |
| `kumiko-layout` takes any mode | bin/kumiko-layout `case $mode` | test_dispatch.js (stand-ins) |
| The module's class regex escaping off | hypr/kumiko.lua `escape_regex` | layouts.test.lua |
| A save ignores what was read (refused entries dropped) | Settings.js `applyEdits` | test_settings.js |
| Refused entries not carried | Settings.js `applyEdits` | test_settings.js |
| Unknown pattern fields lost on an edit | Settings.js `applyEdits` | test_settings.js |
| Saving over a pattern resets its choices | PatternModel.js `saveOver` | test_patterns.js |
| Saving with other letter case renames it | PatternModel.js `saveOver` | test_patterns.js |
| Claim times dropped | PatternModel.js `parseRules` | test_patterns.js |
| Keep file takes control characters | PatternModel.js `keepFile` | test_patterns.js |
| Floating no longer read from the mode file | WorkspaceModel.js `layoutFrom` | test_patterns.js |
| Which Lua layout no longer read from the file | WorkspaceModel.js `layoutFrom` | test_patterns.js |
| The module seen from any bind | WorkspaceModel.js `moduleLoaded` | test_patterns.js |
| A held place never lapses | hypr/kumiko.lua `K.reservation` | layouts.test.lua |
| The module doesn't re-add keep rules at load | hypr/kumiko.lua (`K.load_keep` call) | layouts.test.lua |
| `set_weights` takes infinity | hypr/kumiko.lua `K.set_weights` | layouts.test.lua |
| `reserve` takes more than 16 classes | hypr/kumiko.lua `K.reserve` | layouts.test.lua |

## Widget (`tests/widget.test.sh`)

| What's undone | Where | Caught by |
|---|---|---|
| The teardown sends nothing | PatternEngine.qml `Component.onDestruction` | "the widget gone mid-open" checks |
| Keep rules sent on every sync | PatternEngine.qml `syncState` (`sendKeep`) | "config error still listed" |
| The session flag set at startup trusted | PatternEngine.qml `openedFile.onLoaded` | "nothing opened at login again" |
| No claim counts as live | PatternEngine.qml `liveClaim` | "another bar's live claim" |
| Icons by array, focus order always read | WorkspaceChip.qml model, Workspaces.qml `chipEntries` | "eight focus changes remade no icons" |
| No wheel | Workspaces.qml `scrollWorkspaces` | "a wheel notch down" |
| The user always brought back | PatternEngine.qml `probe` | "you stay on 6" |
| The layout set on every automatic opening | PatternEngine.qml `begin` | "sets no layout" |
| Claims never turned off after an open | PatternEngine.qml `finish` | "afterwards the claim is off" |
| Two saves in a row, the first lost | SettingsStore.qml `refreshFromDisk` | "two saves in a row both land" (and P13's) |
| One window fills two places of the same app | PatternEngine.qml `check` | "both windows of an app that's in two places" |

## Round 2, node and Lua

| What's undone | Where | Caught by |
|---|---|---|
| `next` allowed as a name | Settings.js `nameProblem` | test_settings.js |
| `__proto__` allowed as a name | Settings.js `nameProblem` | test_settings.js |
| The saved file object has a prototype | Settings.js `applyEdits` | test_settings.js |
| A derived pattern name not unique | PatternModel.js `uniqueName` | test_patterns.js |
| Keep rules on a number a guest holds | PatternModel.js `keepRules` | test_patterns.js |
| Keep rules not following a workspace that's away | PatternModel.js `keepRules` | test_patterns.js |
| No probe answer read as "not loaded" | WorkspaceModel.js `moduleLoaded` | test_patterns.js |
| A name taken away not reset to the number | WorkspaceModel.js `nameRules` | test_patterns.js |
| The names file takes control characters | WorkspaceModel.js `namesFile` | test_patterns.js |
| The module skips the names | hypr/kumiko.lua (`K.load_names` call) | layouts.test.lua |
| The names parser takes any line | hypr/kumiko.lua `K.parse_names` | layouts.test.lua |
| A guest labelled by this monitor's slot | WorkspaceModel.js `label` | test_workspace_model.js |
| Capture's row grouping off | PatternModel.js `capture` | test_patterns.js |
| `kumiko-layout` saves after Hyprland refused | bin/kumiko-layout | test_dispatch.js |
| `kumiko-layout` skips the title bars on a first float | bin/kumiko-layout | test_dispatch.js |

## Round 2, widget

| What's undone | Where | Caught by |
|---|---|---|
| Names not sent as rules | PatternEngine.qml `syncState` (`sendNames`) | "three visits, no rename" |
| A filled place keeps its claim | PatternEngine.qml `check` | "your own new window ... stays" |
| Claim names dropped before Hyprland confirms | PatternEngine.qml `claimsOff` | "that claim is still listed" |
| No sweep | PatternEngine.qml `scheduleSweep` | "the sweep turned it off" |
| Window events postpone the check | PatternEngine.qml `event` | "the opening still ends at once" |
| A failed window list read as no windows | PatternEngine.qml `windowsOf` | "keeps the pattern as it was" |
| A briefly missing file resets at once | SettingsStore.qml `onLoadFailed` | "no name taken back" |
| Places held on an opening that changes nothing | PatternEngine.qml `begin` | "a Kumiko layout that changes nothing" |
| A Kumiko layout written without the module | PatternEngine.qml `begin` | "no module: ... isn't written" |
| A failed probe taken as an answer | Workspaces.qml `luaProbe` | "still offered" |
| A guest's number opens this slot's pattern | PatternEngine.qml `visited` | "opens nothing" |
| An unreadable file read as a missing one (defaults, saves allowed) | SettingsStore.qml `onLoadFailed` | "a change isn't saved" |
| A slow app learned as one-window (no raise needed) | PatternEngine.qml `probe` | "a slow app's open window wasn't moved" |

## Round 4, node and Lua

| What's undone | Where | Caught by |
|---|---|---|
| A window with no app moved under "start another" | PatternModel.js `plan` | test_patterns.js |
| A rename onto an existing key merges over it | Settings.js `applyEdits` (rename) | test_settings.js |
| A 33rd pattern taken | Settings.js `editOk` | test_settings.js |
| Old sizes kept on a re-save without sizes | PatternModel.js `saveOver` | test_patterns.js |
| The dock not told after a layout pick | bin/kumiko-layout | test_dispatch.js |
| A keep rule's class over 256 bytes taken | hypr/kumiko.lua `K.parse_keep` | layouts.test.lua |
| Every widget counts as the last | Live.js `leave` | test_patterns.js |
| The same token after the last widget left | Live.js `leave` | test_patterns.js |
| A leaving notice without a token sent | WorkspaceModel.js `leavingCall` | test_patterns.js |
| Off whatever kumiko-alive holds | hypr/kumiko.lua `K.decide_leaving` | layouts.test.lua |
| An earlier timer decides a later notice | hypr/kumiko.lua `K.decide_leaving` (`at`) | layouts.test.lua |
| The notice not kept for a reload | hypr/kumiko.lua `K.leaving` (file) | layouts.test.lua |
| The notice not taken up at load | hypr/kumiko.lua (`K.resume_leaving` call) | layouts.test.lua |

## Round 4, widget

| What's undone | Where | Caught by |
|---|---|---|
| Every widget counts as the last | Live.js `leave` | "two bars: one going sends no leaving notice" |
| A record written through a view that didn't read it | PatternEngine.qml `syncState` | "records emptied elsewhere: written again" |
| A reload without the module sends nothing | PatternEngine.qml `syncState` (`force`) | "no module, after a reload" |
| No names given back when turned off without the module | PatternEngine.qml `Component.onDestruction` | "no module, turned off" |
| A failed keep-rule off forgotten | PatternEngine.qml `syncState` (`noteRules`) | "a keep rule's off failed: still listed" |
| A held key's repeats count as presses | SettingsPanel.qml `freshPress` | "held x (slow repeats)" |
| Enter on Delete pattern skips the check | SettingsPanel.qml `activate` | "held Enter on Delete pattern" |

## Round 5

| What's undone | Where | Caught by |
|---|---|---|
| `origin()` counts the same home twice | WorkspaceModel.js `origin` | test_workspace_model.js |
| `origin()` takes an id past a workspace's | WorkspaceModel.js `origin` | test_workspace_model.js |
| A `bash -c` / `/bin/sh -lc` call in QML | any QML | test_static.js |
| The module's default wait back to 6 s | hypr/kumiko.lua `K.leaving` | layouts.test.lua |
| uninstall takes a block with no end line | uninstall.sh | tests/install.sh |
| Synced before the settings were read | PatternEngine.qml `syncState` | "unreadable at start: nothing sent" |
| A double-click deletes | SettingsPanel.qml `pressDelete` | "a double-click on Delete pattern" |
| Openings before the desktop entries are read | PatternEngine.qml `startNext` | "before the desktop entries are read" |
| A workspace passed through counts as a visit | PatternEngine.qml `event` | "passed through: not a visit" |
| Missing places left out of the end message | PatternEngine.qml `finish` | "an app no longer installed" |
| A reload never reaches `reloaded()` | Workspaces.qml `luaProbe` | "a reload mid-opening" |
| Claims not sent again after a reload | PatternEngine.qml `reloaded` | "a reload mid-opening" |

## Release review (go-public stage 3)

| What's undone | Where | Caught by |
|---|---|---|
| A helper without the death signal | WorkspaceModel.js `bounded` | test_patterns.js ("dies with it") |
| Any sizes reply trusted | PatternModel.js `weightsAnswer` | test_patterns.js |
| A raw `timeout` command in QML | any QML | test_static.js |
| A shader binary that isn't its source | shaders/*.qsb | test_static.js (rebuild) |
| install re-points any link | install.sh | tests/install.sh |
| uninstall removes any link | uninstall.sh | tests/install.sh |
| install fails on any config error | install.sh | tests/install.sh |
| A failed install leaves its changes | install.sh `undo` | tests/install.sh |
| The sweep re-arms while the settings are unread | PatternEngine.qml `claimSweep` | "the sweep waits" |
| A save with unread sizes replaces them with none | PatternEngine.qml `save` | "M1: sizes unread" |
| The records kept after a reload without the module while unread | PatternEngine.qml `syncState` | "the records emptied" |
| An app learned though its move failed | PatternEngine.qml `probe` | "L5: the move failed" |
| The command hint in double quotes | SettingsPanel.qml `pageHelp` | "P13: a pattern's page shows the command" |

Not covered: `firstRead` (the first read finishing before anything syncs);
offscreen the read always lands first.

Not covered yet: the icon HoverHandler (offscreen can't hover; the harness
sets `pointerIcon` itself) and real key events (offscreen nothing takes
keyboard focus: the key release goes through the panel's function). A
second widget instance is covered since round 4, though offscreen both act
as the notifier.

## After release: the media rig

| What's undone | Where | Caught by |
|---|---|---|
| `rig.sh stop` picks the nested shell by Wayland display (with a fresh runtime folder that's wayland-1, the desktop's: it would end the real desktop's shell) | media/make/rig.sh `scratch_pids` | test_rig.js |

## The sealed nested desktop (2026-12-03)

| What's undone | Where | Caught by |
|---|---|---|
| The widget's Quickshell back on the real session bus (no `DBUS_SESSION_BUS_ADDRESS` export) | tests/widget.test.sh | "the widget's Quickshell is on the nested desktop's private bus", "... isn't on the real session bus" (run 2026-12-03: 364 passed, 2 failed) |
| `nested-bus.conf` dropped (a standard bus that auto-starts portals) | tests/nested.sh `dbus-run-session` | "the private bus can start no service"; not run as a mutant, since an unsealed bus breaks the real session: shown instead by `ListActivatableNames` on the old bus (47 names) |
| The rig's `pkill` stand-in without its scratch-HOME filter (Omarchy's clipboard plugin would kill the real desktop's watchers) | media/make/bin/pkill | test_rig.js ("a watcher outside the rig (the real HOME) is left alone"; run 2026-12-03) |
