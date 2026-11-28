// PatternModel.js (phase E) and the pattern dispatches in WorkspaceModel.js.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
// The plugin's code lives in src/ (the repo root is the plugin's folder).
const SRC = path.join(__dirname, '..', 'src');
const vm = require('node:vm');
const { execFileSync } = require('node:child_process');
const P = vm.createContext({});
vm.runInContext(fs.readFileSync(path.join(SRC, 'PatternModel.js'), 'utf8'), P);
const W = vm.createContext({});
vm.runInContext(fs.readFileSync(path.join(SRC, 'WorkspaceModel.js'), 'utf8'), W);
const clean = value => JSON.parse(JSON.stringify(value));

// --- capture (E2): reading order, centres as fractions of the arrangement
const win = (address, cls, x, y, w, h, app = '') => ({ address, class: cls, app, x, y, w, h });
let pat = clean(P.capture([win('c', 'foot', 960, 540, 960, 540), win('a', 'Spotify', 0, 0, 960, 1080, 'spotify'),
  win('b', 'chrome', 960, 0, 960, 540, 'chromium')], 'lua:kumiko-columns', { cols: [1.2, 0.8] }));
assert.deepEqual(pat.places.map(p => p.class), ['Spotify', 'chrome', 'foot'], 'top row first, left to right');
assert.deepEqual(pat.places.map(p => [p.x, p.y]), [[0.25, 0.5], [0.75, 0.25], [0.75, 0.75]]);
assert.deepEqual(pat.places.map(p => p.app), ['spotify', 'chromium', '']);
assert.deepEqual(pat.places.map(p => p.keep), ['off', 'off', 'off']);
assert.equal(pat.layout, 'lua:kumiko-columns');
assert.deepEqual(pat.weights, { cols: [1.2, 0.8] }, "a Kumiko layout's sizes are kept");
assert.equal(pat.alreadyOpen, 'new', 'a new pattern starts another (Cody)');
assert.equal(clean(P.capture([win('a', 'x', 0, 0, 10, 10)], 'dwindle', { cols: [1, 2] })).weights, undefined, 'no sizes for a Hyprland layout');
// Reading order groups windows whose tops differ a little into one row (fit
// review 2, N9): left to right, not by the few pixels of a top.
assert.deepEqual(clean(P.capture([win('r', 'right', 960, 0, 960, 1080), win('l', 'left', 0, 6, 960, 1074)], 'dwindle', {})).places.map(p => p.class), ['left', 'right']);
assert.deepEqual(clean(P.capture([win('b', 'below', 0, 600, 1920, 480), win('t', 'top', 300, 0, 1000, 590)], 'dwindle', {})).places.map(p => p.class), ['top', 'below'], 'a real second row stays second');
assert.deepEqual(clean(P.capture([], 'master', {})), { alreadyOpen: 'new', places: [], layout: 'master' }, 'nothing there: an empty pattern');
assert.equal(clean(P.capture([win('a', '', 0, 0, 10, 10)], '', {})).places.length, 0, 'a window without a class is skipped');
// a captured pattern reads back as a valid one
const S = vm.createContext({});
vm.runInContext(fs.readFileSync(path.join(SRC, 'Settings.js'), 'utf8'), S);
assert.equal(S.readPatterns({ Music: pat }).warnings.length, 0, 'capture makes a pattern Settings.js accepts');

// D5's lines, for capture
assert.deepEqual(clean(P.weightsFromLines('3\tcolumns\tcols\t1.2,0.8\n3\tgrid\trows\t1,2\n4\tcolumns\tcols\t9,9\nnoise\n3\tcolumns\trows\t0,1\n', 3, 'columns')),
  { cols: [1.2, 0.8] }, 'only this workspace and kind, positive numbers');
assert.equal(P.kumikoKind('lua:kumiko-grid'), 'grid');
assert.equal(P.kumikoKind('dwindle'), '');

// --- plan (E4): here, bring, launch, missing; each window serves one place
const music = { alreadyOpen: 'bring', places: [{ app: 'spotify', class: 'Spotify' }, { app: 'foot', class: 'foot' },
  { app: 'foot', class: 'foot' }, { app: '', class: 'Mystery' }, { app: 'chromium', class: 'chrome' }] };
const windows = [{ address: 'f1', class: 'foot', workspace: 2 }, { address: 's1', class: 'Spotify', workspace: 5 },
  { address: 'f2', class: 'foot', workspace: 7 }, { address: 'q', class: 'chrome', workspace: -98, special: true },
  { address: 'm', class: 'Mystery', workspace: -99, minimized: true }];
let steps = clean(P.plan(music, windows, 2));
assert.deepEqual(steps.map(s => s.action + ':' + (s.address || s.app || '')), ['bring:s1', 'here:f1', 'bring:f2', 'bring:m', 'launch:chromium'],
  'already here first; then brought from elsewhere (a minimized one too, not one on another special workspace); then started');
steps = clean(P.plan(Object.assign({}, music, { alreadyOpen: 'leave' }), windows, 2));
assert.deepEqual(steps.map(s => s.action), ['elsewhere', 'here', 'elsewhere', 'elsewhere', 'launch'],
  'leave (the default): open elsewhere, left alone; only an app open nowhere is started');
steps = clean(P.plan(Object.assign({}, music, { alreadyOpen: 'new' }), windows, 2));
assert.deepEqual(steps.map(s => s.action + ':' + (s.probe || s.address || '')), ['launch:s1', 'here:f1', 'launch:f2', 'elsewhere:m', 'launch:'],
  'new (the default): start another, keeping the open one in mind (moved if no new window comes); no app to start: left where it is');
assert.equal(clean(P.plan(Object.assign({}, music, { alreadyOpen: 'new' }), [{ address: 'g1', class: 'Mystery', workspace: 1 }], 2))[3].action, 'elsewhere',
  'start another never takes a window with no app from another workspace (a game, an AppImage)');
assert.equal(clean(P.plan({ places: music.places }, windows, 2))[0].action, 'launch', 'no alreadyOpen: start another');
const known = clean(P.plan(Object.assign({}, music, { alreadyOpen: 'new' }), windows, 2, ['Spotify']));
assert.equal(known[0].action + ':' + known[0].address, 'bring:s1', 'a known one-window app is moved, not started');
assert.equal(clean(P.plan(Object.assign({}, music, { alreadyOpen: 'leave' }), windows, 2, ['Spotify']))[0].action, 'elsewhere', 'leave means leave, one-window or not');
assert.equal(steps[0].class, 'Spotify', 'a launch carries its class (for its claim)');
assert.deepEqual(clean(P.plan({ places: [] }, windows, 2)), []);

// --- arrange (E3): swaps that put each window where its place was
const box = (address, x, y, w, h) => ({ address, x, y, w, h });
// three columns: places want A left, B middle, C right; they arrived C, A, B
let swaps = clean(P.arrange([{ x: 0.17, y: 0.5 }, { x: 0.5, y: 0.5 }, { x: 0.83, y: 0.5 }], { 0: 'A', 1: 'B', 2: 'C' },
  [box('C', 0, 0, 100, 100), box('A', 100, 0, 100, 100), box('B', 200, 0, 100, 100)]));
assert.deepEqual(swaps, [['A', 'C'], ['B', 'C']], 'A to the left (C was there), then B to the middle (where C went): two swaps');
// simulate the swaps to check the end state
const sim = (wins, sw) => { const at = Object.fromEntries(wins.map(w => [w.address, w.x])); for (const [a, b] of sw) [at[a], at[b]] = [at[b], at[a]]; return at; };
assert.deepEqual(sim([box('C', 0, 0, 100, 100), box('A', 100, 0, 100, 100), box('B', 200, 0, 100, 100)], swaps), { A: 0, B: 100, C: 200 });
assert.deepEqual(clean(P.arrange([{ x: 0.25, y: 0.5 }, { x: 0.75, y: 0.5 }], { 0: 'A', 1: 'B' }, [box('A', 0, 0, 50, 50), box('B', 50, 0, 50, 50)])), [], 'already in place: nothing');
assert.deepEqual(clean(P.arrange([{ x: 0.75, y: 0.5 }], { 0: 'A' }, [box('A', 0, 0, 50, 50), box('X', 50, 0, 50, 50)])), [['A', 'X']],
  'a window that is not the pattern\'s moves out of the way');
assert.deepEqual(clean(P.arrange([{ x: 0.1, y: 0.1 }, { x: 0.1, y: 0.1 }], { 0: 'A', 1: 'B' }, [box('B', 0, 0, 50, 50), box('A', 50, 0, 50, 50)])),
  [['A', 'B']], 'two places on one spot (shapes differ): the first wins, the settled one is not moved again');
assert.deepEqual(clean(P.arrange([{ x: 0.5, y: 0.5 }], { 0: 'gone' }, [box('A', 0, 0, 50, 50), box('B', 50, 0, 50, 50)])), [], 'a place whose window is gone: skipped');
assert.deepEqual(clean(P.arrange([{ x: 0.5, y: 0.5 }], { 0: 'A' }, [box('A', 0, 0, 50, 50)])), [], 'one window: nothing to arrange');

// --- one-window apps under the user's control (P11)
const ow = (o) => clean(P.plan(Object.assign({}, music, { alreadyOpen: 'new' }), windows, 2, o));
assert.equal(ow({ single: ['Spotify'] })[0].action, 'bring', 'always (or learned): moved');
assert.equal(ow({ single: ['Spotify'], never: ['Spotify'] })[0].action + ':' + (ow({ single: ['Spotify'], never: ['Spotify'] })[0].probe || ''), 'launch:',
  'never wins: started again, and not tested');
assert.equal(ow({ detect: false })[0].probe, undefined, 'detection off: started again, not tested');
assert.equal(ow({})[0].probe, 's1', 'detection on (the default): tested');
assert.equal(P.oneWindowMode('a', { oneWindowNever: ['a'], oneWindowAlways: ['a'] }), 'several');
assert.equal(P.oneWindowMode('a', { oneWindowAlways: ['a'] }), 'one');
assert.equal(P.oneWindowMode('a', { oneWindowApps: ['a'] }), 'auto', 'learned is still auto');
const lists = { oneWindowAlways: ['x'], oneWindowNever: ['a'], oneWindowApps: ['a', 'b'] };
// P11 as edits: one window, several, or Kumiko decides.
assert.deepEqual(clean(P.oneWindowEdits('a', 'one')), [{ drop: ['oneWindowAlways'], value: 'a' }, { drop: ['oneWindowNever'], value: 'a' },
  { add: ['oneWindowAlways'], value: 'a' }, { drop: ['oneWindowApps'], value: 'a' }]);
assert.deepEqual(clean(P.oneWindowEdits('b', 'several')).slice(2), [{ add: ['oneWindowNever'], value: 'b' }, { drop: ['oneWindowApps'], value: 'b' }]);
assert.deepEqual(clean(P.oneWindowEdits('a', 'auto')), [{ drop: ['oneWindowAlways'], value: 'a' }, { drop: ['oneWindowNever'], value: 'a' }], 'auto: on neither list, what was learned stays');
assert.deepEqual(clean(lists), { oneWindowAlways: ['x'], oneWindowNever: ['a'], oneWindowApps: ['a', 'b'] }, 'the input is left alone');

// --- an automatic opening on a workspace with windows (P6)
const own = { ifNotEmpty: 'ownOnly', places: [{ class: 'foot' }, { class: 'Spotify' }] };
assert.equal(P.skipReason({ places: [] }, [{ class: 'x' }]), '', 'fill (the default): goes ahead');
assert.equal(P.skipReason(own, [{ class: 'foot' }]), '', 'its own apps only: goes ahead');
assert.notEqual(P.skipReason(own, [{ class: 'foot' }, { class: 'chrome' }]), '', 'another app there: skipped');
assert.equal(P.skipReason({ ifNotEmpty: 'empty', places: [] }, []), '', 'empty: goes ahead');
assert.notEqual(P.skipReason({ ifNotEmpty: 'empty', places: [{ class: 'foot' }] }, [{ class: 'foot' }]), '', 'only when empty: even its own app stops it');

// --- keep here (E5)
const pats = { Music: { places: [{ class: 'Spotify', keep: 'follow' }, { class: 'foot', keep: 'off' }, { class: 'chrome', keep: 'quiet' }] } };
assert.deepEqual(clean(P.keepRules({ 2: 'Music', 4: 'Gone' }, pats)), [
  { name: 'kumiko-keep-2-1', cls: 'Spotify', workspace: 2, silent: false },
  { name: 'kumiko-keep-2-3', cls: 'chrome', workspace: 2, silent: true }]);
assert.deepEqual(clean(P.parseOpened('2\n2\nx\n0\n13\n1000\n')), [2, 13]);
assert.deepEqual(clean(P.parseRules('kumiko-keep-2-1\nkumiko-claim-3-4\nother\nkumiko-keep-2-1\nkumiko-keep-0-1\n').names), ['kumiko-keep-2-1', 'kumiko-claim-3-4']);

// --- the dispatches (WorkspaceModel.js)
assert.equal(W.escapeRegex('a.b*c(d)[e]{f}|g^h$i?j+k\\l-m'), 'a\\.b\\*c\\(d\\)\\[e\\]\\{f\\}\\|g\\^h\\$i\\?j\\+k\\\\l-m');
assert.equal(W.windowRule('kumiko-keep-2-1', 'Spotify', 2, false),
  'hl.window_rule({ name = "kumiko-keep-2-1", match = { class = "^(Spotify)$" }, workspace = "2", enabled = true })');
assert.equal(W.windowRule('kumiko-claim-2-3', 'a.b', 2, true, false),
  'hl.window_rule({ name = "kumiko-claim-2-3", match = { class = "^(a\\\\.b)$" }, workspace = "2 silent", enabled = false })');
for (const [name, cls, ws] of [['evil', 'x', 2], ['kumiko-keep-2-1"); os.execute("x', 'x', 2], ['kumiko-keep-2-1', '', 2], ['kumiko-keep-2-1', 'x', 0],
  ['kumiko-keep-2-1', 'x', '2"'], ['kumiko-keep-2-1', 7, 2]]) assert.equal(W.windowRule(name, cls, ws, false), '', JSON.stringify([name, cls, ws]));
assert.equal(W.moveWindow('abc', 3), 'hl.dsp.window.move({ workspace = "3", follow = false, window = "address:0xabc" })');
assert.equal(W.moveWindow('0xabc"); x("', 3), '');
assert.equal(W.moveWindow('abc', -1), '');
assert.equal(W.swapWindows('0x1', '2'), 'hl.dsp.window.swap({ window = "address:0x1", target = "address:0x2" })');
assert.equal(W.swapWindows('1', 'nope'), '');
assert.equal(W.setWeights(3, 'grid', { cols: [1, 2.5], rows: [1] }),
  'if kumiko and kumiko.set_weights then kumiko.set_weights(3, "grid", { cols = { 1, 2.5 }, rows = { 1 } }) end');
for (const bad of [{ cols: [0] }, { cols: [NaN] }, { cols: [Infinity] }, { cols: ['1'] }, { diag: [1] }, { cols: [] }, { cols: Array(65).fill(1) }])
  assert.equal(W.setWeights(3, 'grid', bad), '', JSON.stringify(bad));
assert.equal(W.setWeights(3, 'spiral', { cols: [1] }), '');
assert.equal(W.weightsQuery(3), "return kumiko and kumiko.workspace_weights and kumiko.workspace_weights(3) or 'none'");
assert.equal(W.reserveCall(4, ['Spotify', 'a"b']), 'if kumiko and kumiko.reserve then kumiko.reserve(4, { "Spotify", "a\\"b" }) end');
for (const bad of [[0, ['a']], [4, []], [4, ['']], [4, ['a\nb']], [4, [3]], [4, Array(17).fill('a')]]) assert.equal(W.reserveCall(bad[0], bad[1]), '', JSON.stringify(bad));
assert.equal(W.releaseCall(4), 'if kumiko and kumiko.release then kumiko.release(4) end');
assert.equal(W.releaseCall('4) os.exit('), '');
assert.equal(W.weightsQuery('3; os.exit()'), '');

// Hostile classes through a real Lua parser: the rule's match is exactly the
// escaped regex, nothing runs.
let lua = '';
try { lua = execFileSync('sh', ['-c', 'command -v lua || command -v lua5.4'], { encoding: 'utf8' }).trim(); } catch (e) {}
if (lua) {
  for (const cls of ['"); os.exit(1) --', 'a]] .. os.exit(1) .. [[b', 'back\\slash', 'line\nbreak', 'tab\there', 'ünïcödé 🦉', '(.*)', '\u0000x']) {
    const rule = W.windowRule('kumiko-keep-1-1', cls, 1, false);
    const out = execFileSync(lua, ['-e', 'local got; hl = { window_rule = function(spec) got = spec.match.class end }; ' + rule + '; io.write(got)'], { encoding: 'utf8' });
    assert.equal(out, '^(' + W.escapeRegex(cls) + ')$', JSON.stringify(cls));
  }
} else console.log('SKIP: no lua binary for the hostile class checks');

// --- R9: saving over a pattern keeps its choices, its name as written and
// what Kumiko doesn't know; the arrangement is the new capture's
{
  const old = { Work: { layout: 'master', alreadyOpen: 'leave', opens: 'manual', ifNotEmpty: 'empty', showInMenu: false, future: 1,
    places: [{ app: 'a', class: 'A', x: 0.2, y: 0.5, keep: 'quiet' }] }, Chat: { places: [] } };
  const fresh = { alreadyOpen: 'new', places: [{ app: 'a', class: 'A', x: 0.7, y: 0.5, keep: 'off' }, { app: 'b', class: 'B', x: 0.3, y: 0.5, keep: 'off' }] };
  const saved = clean(P.saveOver(old, 'work', fresh));
  assert.equal(saved.key, 'Work', 'saved under its name as written: assignments still point at it');
  const w = saved.value;
  assert.equal(w.opens, 'manual'); assert.equal(w.ifNotEmpty, 'empty'); assert.equal(w.showInMenu, false); assert.equal(w.alreadyOpen, 'leave');
  assert.equal(w.future, 1, "a field Kumiko doesn't know stays");
  assert.equal(w.layout, undefined, 'the new capture has no layout: none');
  assert.equal(w.places[0].keep, 'quiet', 'an app it still has keeps its keep here');
  assert.equal(w.places[1].keep, 'off');
  assert.equal(w.places[0].x, 0.7, 'the arrangement is the new one');
  assert.deepEqual(clean(P.saveOver(old, 'New', { places: [] })), { key: 'New', value: { places: [] } }, 'a new name: the capture as it is');
  const sized = { Grid: { layout: 'lua:kumiko-grid', weights: { cols: [2, 1] }, places: [] } };
  assert.equal(clean(P.saveOver(sized, 'Grid', { layout: 'dwindle', places: [] })).value.weights, undefined,
    "saved again where it has no sizes: the old sizes don't stay");
}

// --- R6: the keep rules file Kumiko's Lua module reads at each reload
assert.equal(P.keepFile([]), '# Kumiko: keep-here rules, re-added by hypr/kumiko.lua at each config reload\n');
assert.equal(P.keepFile([{ name: 'kumiko-keep-2-1', cls: 'Spotify', workspace: 2, silent: false }, { name: 'kumiko-keep-3-2', cls: 'a.b c', workspace: 3, silent: true }]).split('\n').slice(1).join('\n'),
  'kumiko-keep-2-1\t2\t0\tSpotify\nkumiko-keep-3-2\t3\t1\ta.b c\n');
for (const bad of [{ name: 'kumiko-claim-2-1', cls: 'x', workspace: 2 }, { name: 'kumiko-keep-2-1', cls: 'a\tb', workspace: 2 }, { name: 'kumiko-keep-2-1', cls: 'a\nkumiko-keep-9-9\t9\t0\tz', workspace: 2 },
  { name: 'kumiko-keep-2-1', cls: '', workspace: 2 }, { name: 'kumiko-keep-2-1', cls: 'x', workspace: 0 }, { name: 'kumiko-keep-2-1', cls: 'x', workspace: 1.5 }])
  assert.equal(P.keepFile([bad]).split('\n').length, 2, 'refused: ' + JSON.stringify(bad));

// --- R10: claims carry when they were added
{
  const read = clean(P.parseRules('# header\nkumiko-keep-2-1\nkumiko-claim-3-4\t1764045000\nkumiko-claim-3-5\tsoon\nkumiko-claim-3-4\t1\n'));
  assert.deepEqual(read.names, ['kumiko-keep-2-1', 'kumiko-claim-3-4']);
  assert.deepEqual(read.times, { 'kumiko-claim-3-4': 1764045000 });
}

// --- R6: the layout with no process and no eval
const modeFile = mode => 'o.workspace_mode({ workspace = "3", mode = "' + mode + '" })\n';
assert.equal(W.layoutFrom(modeFile('floating'), '', 'dwindle'), 'floating', 'floating is Omarchy\'s mode: the file says');
assert.equal(W.layoutFrom('', 'return { default = "floating" }', 'scrolling'), 'floating', 'the default file, for a workspace with none');
assert.equal(W.layoutFrom(modeFile('master'), '', 'dwindle'), 'dwindle', 'Hyprland is right about its own layouts');
assert.equal(W.layoutFrom('', '', 'scrolling'), 'scrolling');
assert.equal(W.layoutFrom(modeFile('lua:kumiko-rows'), '', 'lua:kumiko-grid'), 'lua:kumiko-rows', 'Hyprland names every Lua layout after the first: the file says which');
assert.equal(W.layoutFrom('', '', 'lua:kumiko-grid'), 'lua:kumiko-grid', 'no file: what Hyprland said');
assert.equal(W.layoutFrom(modeFile('lua:kumiko-rows'), '', 'dwindle'), 'dwindle', 'the module not loaded: Hyprland fell back');
assert.equal(W.layoutFrom(modeFile('master'), '', ''), 'master', 'Hyprland has not described it yet: the file');
assert.equal(W.layoutFrom('', '', ''), 'dwindle');
assert.equal(W.layoutFrom(modeFile('lua:other'), '', 'lua:other'), 'dwindle', 'a layout Kumiko does not know');
// The module, from Hyprland's binds (not an eval)
assert.equal(W.moduleLoaded(JSON.stringify([{ description: 'x' }, { description: 'Kumiko: resize in Grid, Columns or Rows' }])), true);
assert.equal(W.moduleLoaded(JSON.stringify([{ description: 'Kumiko' }])), false);
assert.equal(W.moduleLoaded('not json'), null, 'no usable answer is not "not loaded"');
assert.equal(W.moduleLoaded(''), null);
assert.equal(W.moduleLoaded('{"description": "Kumiko: resize in Grid, Columns or Rows"}'), null, 'a list only');
assert.equal(W.moduleLoaded('[]'), false, 'an empty list: not loaded');

// --- R30: a derived name never lands on an existing pattern
assert.equal(P.uniqueName({ Main: {} }, 'Code'), 'Code');
assert.equal(P.uniqueName({ code: {}, 'Code 2': {} }, 'Code'), 'Code 3', 'names ignore case');
assert.equal(Array.from(P.uniqueName({ ['x'.repeat(32)]: {} }, 'x'.repeat(32))).length, 32, 'still within 32 characters');
// --- R29: keep rules and guests (an unplugged monitor's workspaces)
{
  const pats = { A: { places: [{ class: 'a', keep: 'quiet' }] }, B: { places: [{ class: 'b', keep: 'follow' }] } };
  const rules = guests => clean(P.keepRules({ 2: 'A', 11: 'B' }, pats, guests)).map(r => r.name + '@' + r.workspace);
  assert.deepEqual(rules({}), ['kumiko-keep-2-1@2', 'kumiko-keep-11-1@11']);
  assert.deepEqual(rules({ 2: 11 }), ['kumiko-keep-11-1@2'], '11 sits on 2 now: its rules follow it, and 2 (held by a guest) keeps none');
  assert.deepEqual(rules(undefined), ['kumiko-keep-2-1@2', 'kumiko-keep-11-1@11']);
}

// --- R25: names as default_name workspace rules
assert.equal(W.nameRules({ 1: 'Main' }, {}), 'hl.workspace_rule({ workspace = "1", default_name = "Main" })');
assert.equal(W.nameRules({ 1: 'Main' }, { 1: 'Old', 4: 'Gone' }),
  'hl.workspace_rule({ workspace = "1", default_name = "Main" }); hl.workspace_rule({ workspace = "4", default_name = "4" })', 'a name taken away: born with its number again');
assert.equal(W.nameRules({}, {}), '');
assert.ok(!W.nameRules({ 2: 'a/--batch;eval x=1' }, {}).includes('/'), 'no "/" (hyprctl routing)');
assert.equal(W.namesFile({ 11: 'Desk', 1: 'Main' }), '# Kumiko: workspace names, added by hypr/kumiko.lua at each config load\n1\tMain\n11\tDesk\n');
assert.equal(W.namesFile({ 1: 'a\nb', 2: 'c\td', x: 'e' }).split('\n').length, 2, 'no control characters, workspace numbers only');
assert.deepEqual(clean(W.parseNamesFile(W.namesFile({ 1: 'Main', 3: '研发 🦉' }))), { 1: 'Main', 3: '研发 🦉' });
assert.deepEqual(clean(W.parseNamesFile('1\tok\n0\tzero\nx\ty\n2\t\n')), { 1: 'ok' });

// --- Redesign B: one answer to "which window fills which place"
{
  const places = [{ class: 'A' }, { class: 'A' }, { class: 'B' }, { class: 'C' }, { class: 'D' }];
  const here = [{ address: 'a2', class: 'A' }, { address: 'a1', class: 'A' }, { address: 'b9', class: 'B' }, { address: 'x', class: 'X' },
    { address: 'c5', class: 'C' }, { address: 'd5', class: 'D' }];
  const steps = [{ action: 'here', address: 'a1' }, { action: 'launch' }, { action: 'launch' }, { action: 'elsewhere', address: 'c1' }, { action: 'missing' }];
  assert.deepEqual(clean(P.fill(steps, places, here)), { 0: 'a1', 1: 'a2', 2: 'b9' }, "the plan's choice first, then the first of its class nobody has; none for elsewhere or missing");
  assert.deepEqual(clean(P.fill([{ action: 'bring', address: 'gone' }, { action: 'launch' }], [{ class: 'A' }, { class: 'A' }], [{ address: 'a1', class: 'A' }])), { 0: 'a1' },
    'a chosen window not here: the place takes one of its class, and one window never fills two places');
  assert.deepEqual(clean(P.fill([{ action: 'launch' }], [{ class: 'A' }], [])), {});
  // The plan's "here" is the same answer.
  assert.deepEqual(clean(P.plan({ places: [{ class: 'A' }, { class: 'A' }] }, [{ address: 'a1', class: 'A', workspace: 3 }, { address: 'a2', class: 'A', workspace: 3 }], 3)).map(s => s.address), ['a1', 'a2']);
}
// One clock: the module's hold lasts as long as the widget says.
assert.equal(W.reserveCall(4, ['A'], 45), 'if kumiko and kumiko.reserve then kumiko.reserve(4, { "A" }, 45) end');
assert.equal(W.reserveCall(4, ['A']), 'if kumiko and kumiko.reserve then kumiko.reserve(4, { "A" }) end', 'none given: the module\'s own');
assert.equal(W.reserveCall(4, ['A'], 'x'), 'if kumiko and kumiko.reserve then kumiko.reserve(4, { "A" }) end', 'a length that isn\'t a number: none');

// Redesign A: the leaving notice.
assert.equal(W.leavingCall(6, '1700000000000123'), 'if kumiko and kumiko.leaving then kumiko.leaving(6, "1700000000000123") end');
assert.equal(W.leavingCall('x', '42'), 'if kumiko and kumiko.leaving then kumiko.leaving(20, "42") end');
assert.equal(W.leavingCall(99, '42'), 'if kumiko and kumiko.leaving then kumiko.leaving(20, "42") end');
assert.equal(W.leavingCall(6, ''), '', 'no token: nothing (the module would have nothing to compare)');
// The sizes answer: none, sizes, or nothing to trust (never "no sizes").
assert.deepEqual(clean(P.weightsAnswer('none\n', 3, 'grid')), {});
assert.deepEqual(clean(P.weightsAnswer('3\tgrid\tcols\t2,1\n', 3, 'grid')), { cols: [2, 1] });
assert.equal(P.weightsAnswer('', 3, 'grid'), null, 'an empty reply: not "no sizes"');
assert.equal(P.weightsAnswer('error: timed out', 3, 'grid'), null, 'an error: not "no sizes"');
assert.equal(P.weightsAnswer('3\tgrid\tcols\t2,1\nunknown request', 3, 'grid'), null, 'a reply with anything else in it: not trusted');
// A helper: under a deadline, killed with its parent.
assert.deepEqual(clean(W.bounded(5, ['hyprctl', 'binds', '-j'])), ['timeout', '5', 'setpriv', '--pdeathsig', 'KILL', 'hyprctl', 'binds', '-j']);
{
  // ... and that really holds: the shell kills timeout outright when the
  // plugin unloads; the command it ran must not keep running.
  const { spawn } = require('node:child_process');
  const argv = W.bounded(30, ['sleep', '30']);
  const parent = spawn(argv[0], argv.slice(1), { stdio: 'ignore' });
  const deadline = Date.now() + 3000;
  let child = '';
  while (!child && Date.now() < deadline) {
    try { child = fs.readFileSync(`/proc/${parent.pid}/task/${parent.pid}/children`, 'utf8').trim(); } catch (e) {}
    if (!child) execFileSync('sleep', ['0.05']);
  }
  assert.ok(child, 'the helper started');
  execFileSync('sleep', ['0.2']);  // setpriv has set the death signal and become sleep
  process.kill(parent.pid, 'SIGKILL');
  let alive = true;
  for (let i = 0; i < 40 && alive; i++) { alive = fs.existsSync(`/proc/${child}`) && !/^State:\s+Z/m.test(fs.readFileSync(`/proc/${child}/status`, 'utf8')); if (alive) execFileSync('sleep', ['0.05']); }
  assert.equal(alive, false, 'timeout killed outright: its command dies with it');
}
assert.equal(W.leavingCall(6, '4") os.exit(1) --'), '', 'a token is digits only');
// Live.js: only the last widget in the shell gets the token back; a widget
// starting after that makes a new one.
{
  const L = vm.createContext({});
  vm.runInContext(fs.readFileSync(path.join(SRC, 'Live.js'), 'utf8').replace(/^\.pragma library$/m, ''), L);
  const t1 = L.arrive();
  assert.equal(L.arrive(), t1, "a second bar's widget shares the run's token");
  assert.match(t1, /^[0-9]+$/);
  assert.equal(L.leave(), '', 'a bar going while another stays: not the last');
  assert.equal(L.count(), 1);
  assert.equal(L.leave(), t1, 'the last widget gets the token');
  const t2 = L.arrive();
  assert.notEqual(t2, t1, 'a widget starting after the last one left: a new run');
  assert.equal(L.leave(), t2);
  assert.equal(L.leave(), '', 'never below none');
}

console.log('Pattern model and dispatch tests passed');
