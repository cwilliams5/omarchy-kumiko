# Mutation checks

One-line regressions planted in a scratch copy of the repo, one at a time,
then the suites run: each must make a test fail. A mutation that passes means
that behaviour isn't really tested. Re-run the list after each review round,
and add one for every fix. Never mutate the working copy.

The node and Lua suites run in seconds; the widget test takes about five
minutes a mutation (one at a time: the nested Hyprland has one state folder).

## Node and Lua (`for t in test_*.js; do node "$t"; done`, `lua tests/layouts.test.lua`)

| What's undone | Where | Caught by |
|---|---|---|
| `luaQuote` no longer escapes `/` | WorkspaceModel.js `luaQuote` | test_dispatch.js |
| No padding at k × 1023 bytes | WorkspaceModel.js `hyprctl` | test_dispatch.js |
| `kumiko-layout` takes any mode | bin/kumiko-layout `case $mode` | test_dispatch.js (stand-ins) |
| The module's class regex escaping off | hypr/kumiko.lua `escape_regex` | layouts.test.lua |
| `merge` ignores what was read (refused entries dropped) | Settings.js `merge` | test_settings.js |
| Refused entries not carried | Settings.js `keepAsWritten` | test_settings.js |
| Unknown pattern fields lost on an edit | Settings.js `keepAsWritten` | test_settings.js |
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
| Keep rules sent on every apply | PatternEngine.qml `applyKeep` (`sendOn`) | "config error still listed" |
| The session flag set at startup trusted | PatternEngine.qml `openedFile.onLoaded` | "nothing opened at login again" |
| No claim counts as live | PatternEngine.qml `liveClaim` | "another bar's live claim" |
| Icons by array, focus order always read | WorkspaceChip.qml model, Workspaces.qml `chipEntries` | "eight focus changes remade no icons" |
| No wheel | Workspaces.qml `scrollWorkspaces` | "a wheel notch down" |
| The user always brought back | PatternEngine.qml `probe` | "you stay on 6" |
| The layout set on every automatic opening | PatternEngine.qml `begin` | "sets no layout" |
| Claims never turned off after an open | PatternEngine.qml `finish` | "afterwards the claim is off" |
| Two saves in a row, the first lost | SettingsStore.qml `refreshFromDisk` | "two saves in a row both land" (and P13's) |
| One window fills two places of the same app | PatternEngine.qml `check` | "both windows of an app that's in two places" |

Not covered yet: the icon HoverHandler (offscreen can't hover; the harness
sets `pointerIcon` itself) and a real second widget instance.
