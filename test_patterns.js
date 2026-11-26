// PatternModel.js (phase E) and the pattern dispatches in WorkspaceModel.js.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const { execFileSync } = require('node:child_process');
const P = vm.createContext({});
vm.runInContext(fs.readFileSync(path.join(__dirname, 'PatternModel.js'), 'utf8'), P);
const W = vm.createContext({});
vm.runInContext(fs.readFileSync(path.join(__dirname, 'WorkspaceModel.js'), 'utf8'), W);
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
assert.deepEqual(clean(P.capture([], 'master', {})), { alreadyOpen: 'new', places: [], layout: 'master' }, 'nothing there: an empty pattern');
assert.equal(clean(P.capture([win('a', '', 0, 0, 10, 10)], '', {})).places.length, 0, 'a window without a class is skipped');
// a captured pattern reads back as a valid one
const S = vm.createContext({});
vm.runInContext(fs.readFileSync(path.join(__dirname, 'Settings.js'), 'utf8'), S);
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
assert.deepEqual(steps.map(s => s.action + ':' + (s.probe || s.address || '')), ['launch:s1', 'here:f1', 'launch:f2', 'bring:m', 'launch:'],
  'new (the default): start another, keeping the open one in mind (moved if no new window comes); no app to start: brought');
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
assert.deepEqual(clean(P.withOneWindowMode('a', 'one', lists)), { oneWindowAlways: ['x', 'a'], oneWindowNever: [], oneWindowApps: ['b'] }, 'one window: into always, out of never and learned');
assert.deepEqual(clean(P.withOneWindowMode('b', 'several', lists)), { oneWindowAlways: ['x'], oneWindowNever: ['a', 'b'], oneWindowApps: ['a'] }, 'several: into never');
assert.deepEqual(clean(P.withOneWindowMode('a', 'auto', lists)), { oneWindowAlways: ['x'], oneWindowNever: [], oneWindowApps: ['a', 'b'] }, 'auto: out of the user lists, learned kept');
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
assert.deepEqual(clean(P.parseRuleNames('kumiko-keep-2-1\nkumiko-claim-3-4\nother\nkumiko-keep-2-1\nkumiko-keep-0-1\n')), ['kumiko-keep-2-1', 'kumiko-claim-3-4']);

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

console.log('Pattern model and dispatch tests passed');
