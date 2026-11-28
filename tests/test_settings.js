// Settings.js: reading kumiko.json, merging a change, bringing values over
// from the old bar entry.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
// The plugin's code lives in src/ (the repo root is the plugin's folder).
const SRC = path.join(__dirname, '..', 'src');
const vm = require('node:vm');
const S = vm.createContext({});
vm.runInContext(fs.readFileSync(path.join(SRC, 'Settings.js'), 'utf8'), S);
// A `{ key: value }` save, as SettingsStore turns one into edits.
const merge = (raw, changes) => S.applyEdits(raw, S.editsFromChanges(changes || {}));
const clean = value => JSON.parse(JSON.stringify(value));

// defaults
assert.deepEqual(clean(S.defaults()), { layoutButtonSide: 'left', layoutButtonShows: 'icon', layoutClick: 'menu', chipShows: 'both', windowsAs: 'icons',
  showNumber: false, workspacesShown: 'upTo', slots: 5, specialWorkspaces: 'none', activeStyle: 'pill', hoverHighlight: true, tooltips: true,
  iconsShown: 'unminimized', iconsOn: 'all', iconSort: 'launch', iconColour: 'activeWindow', colourType: 'true',
  focusedTrueColour: false, dimIcons: 'allButActive', iconSize: 16, iconClickFocusesWindow: false, iconSpacing: 4,
  workspaceSpacing: 2, chipPadding: 5, pillPadding: 0, labelGap: 4, windowNameMaxWidth: 100, names: {}, patterns: {}, assign: {},
  patternsAtLogin: false, oneWindowApps: [], oneWindowAlways: [], oneWindowNever: [], oneWindowDetect: true, oneWindowSeconds: 6,
  oneWindowRemember: true });

// names (B1): the allow-list, by workspace number, unique ignoring case
for (const ok of ['Main', 'Media', 'Docs', 'Game', '研发', '🦉 owl', 'emptiness', 'x'.repeat(32)]) assert.equal(S.nameProblem(ok), '', ok);
for (const bad of ['', ' Main', 'Main ', '2nd', '+1', '-x', '~1', 'e+1', 'r-2', 'm~1', 'special', 'Special x', 'name:x', 'empty',
  'emptynm', 'prev', 'previous', 'a\nb', 'tab\there', 'quo"te', 'back\\slash', 'x'.repeat(33), 7, null]) assert.notEqual(S.nameProblem(bad), '', JSON.stringify(bad));
let rn = S.read(JSON.stringify({ names: { 1: 'Main', 2: 'main', 3: 'Com', 4: 'e+1', 0: 'Zero', 101: 'Far', x: 'Y' } }));
assert.deepEqual(clean(rn.settings.names), { 1: 'Main', 3: 'Com' });
assert.equal(rn.warnings.length, 5, 'one warning per refused name');
assert.deepEqual(clean(S.read('{"names": []}').settings.names), {}, 'not an object: none');
assert.deepEqual(clean(merge({}, { names: { 1: 'Main' } })), { names: { 1: 'Main' } });
assert.equal(merge({}, { names: { 1: 'e+1' } }), null, 'a save with a refused name is refused');
assert.equal(merge({}, { names: { 1: 'A', 2: 'a' } }), null, 'and with a duplicate');
assert.equal(S.read('{"specialWorkspaces": "icons"}').settings.specialWorkspaces, 'icons');
assert.equal(S.read('{"showSpecialWorkspaces": true}').settings.specialWorkspaces, 'both', 'the old switch, on: glyph and icons');
assert.equal(S.read('{"showSpecialWorkspaces": false}').settings.specialWorkspaces, 'none');
assert.equal(S.read('{"showSpecialWorkspaces": "yes"}').settings.specialWorkspaces, 'none', 'the old switch: a JSON boolean only');
assert.equal(S.read('{"showSpecialWorkspaces": true, "specialWorkspaces": "icons"}').settings.specialWorkspaces, 'icons', 'the new key wins');
assert.equal(S.read('{"iconClickFocusesWindow": 1}').settings.iconClickFocusesWindow, false);
assert.equal(S.read('{"iconSize": 40}').settings.iconSize, 16, 'out of range');
assert.equal(S.read('{"layoutButtonSide": "right"}').settings.layoutButtonSide, 'right');
assert.deepEqual(clean(merge({}, { specialWorkspaces: 'both' })), { specialWorkspaces: 'both' });
assert.equal(merge({}, { specialWorkspaces: true }), null);
assert.equal(S.read('{"layoutClick": "cycle"}').settings.layoutClick, 'cycle');
assert.equal(S.read('{"layoutClick": "double"}').settings.layoutClick, 'menu', 'only menu or cycle');

// problems pause saving: not JSON, not an object
for (const text of ['', '{', '[]', '"x"', 'null', '3']) {
  const r = S.read(text);
  assert.equal(r.problems.length, 1, text);
  assert.equal(r.raw, null, text);
  assert.deepEqual(clean(r.settings), clean(S.defaults()), text);
}

// good values read; bad values warn and fall back; unknown keys kept in raw
const r = S.read('{"chipShows": "name", "windowNameMaxWidth": 9999, "future": {"x": 1}}');
assert.deepEqual(clean(r.problems), []);
assert.equal(r.settings.chipShows, 'name');
assert.equal(r.settings.windowNameMaxWidth, 100);
assert.equal(r.warnings.length, 1);
assert.deepEqual(clean(r.raw.future), { x: 1 });
assert.equal(S.read('{"windowNameMaxWidth": 50.5}').settings.windowNameMaxWidth, 100, 'not an integer');
assert.equal(S.read('{"chipShows": "constructor"}').settings.chipShows, 'both');
assert.equal(S.read('{"__proto__": {"chipShows": "name"}}').settings.chipShows, 'both', 'a __proto__ key changes nothing');

// U7's choices: each takes only its own values
const choices = { layoutButtonShows: ['icon', 'text', 'both'], chipShows: ['both', 'name', 'windows'], specialWorkspaces: ['both', 'icons', 'none'], windowsAs: ['icons', 'names'], activeStyle: ['pill', 'fill', 'outline', 'bold'],
  iconsShown: ['all', 'unminimized', 'active'], iconsOn: ['all', 'active', 'inactive'], iconSort: ['launch', 'alpha', 'recent'],
  iconColour: ['activeWindow', 'activeWorkspace', 'all'], colourType: ['true', 'grayscale', 'theme'],
  dimIcons: ['allButActive', 'inactiveWorkspaces', 'none'] };
for (const [key, values] of Object.entries(choices)) {
  assert.deepEqual(clean(S.SPEC[key].values), values, key);
  for (const v of values) assert.equal(S.read(JSON.stringify({ [key]: v })).settings[key], v, key + ' ' + v);
  assert.equal(S.read(JSON.stringify({ [key]: 'nope' })).warnings.length, 1, key + ' refuses others');
}
for (const key of ['showNumber', 'hoverHighlight', 'tooltips', 'focusedTrueColour'])
  assert.equal(S.read(JSON.stringify({ [key]: 'yes' })).settings[key], S.SPEC[key].fallback, key + ': a JSON boolean only');
for (const [key, max] of [['workspaceSpacing', 24], ['chipPadding', 16], ['labelGap', 16], ['iconSpacing', 24]]) {
  assert.equal(S.read(JSON.stringify({ [key]: 0 })).settings[key], 0, key + ' may be 0 (smooshed)');
  assert.equal(S.read(JSON.stringify({ [key]: max + 1 })).settings[key], S.SPEC[key].fallback, key + ' capped');
}

// displayMode (before U7) reads as what it meant, unless the file says otherwise
assert.equal(S.read('{"displayMode": "text"}').settings.windowsAs, 'names');
assert.equal(S.read('{"displayMode": "none"}').settings.chipShows, 'name');
let legacy = S.read('{"displayMode": "original"}').settings;
assert.deepEqual([legacy.iconColour, legacy.colourType], ['all', 'true']);
assert.deepEqual(clean(S.read('{"displayMode": "icons"}').settings), clean(S.defaults()), 'icons was the default');
assert.equal(S.read('{"displayMode": "none", "chipShows": "windows"}').settings.chipShows, 'windows', 'the new key wins');
assert.equal(S.read('{"displayMode": "loud"}').warnings.length, 0, 'an unknown old value is just an unknown key');
assert.equal(S.read('{"displayMode": "constructor"}').settings.chipShows, 'both');

// a { key: value } save: only changed keys change; undefined removes; bad changes refused
const raw = { chipShows: 'name', windowNameMaxWidth: 'oops', future: [1, 2] };
assert.deepEqual(clean(merge(raw, { chipShows: 'windows' })), { chipShows: 'windows', windowNameMaxWidth: 'oops', future: [1, 2] });
assert.deepEqual(clean(merge(raw, { chipShows: undefined })), { windowNameMaxWidth: 'oops', future: [1, 2] });
assert.equal(merge(raw, { chipShows: 'loud' }), null);
assert.equal(merge(raw, { unknown: 1 }), null);
assert.equal(merge(raw, { displayMode: 'loud' }), null, 'the old key is never written');
assert.deepEqual(clean(raw), { chipShows: 'name', windowNameMaxWidth: 'oops', future: [1, 2] }, 'merge leaves its input alone');
assert.equal(S.serialize({ a: 1 }), '{\n  "a": 1\n}\n');

// The bar entry is never read (R24): nothing to bring over, nothing to merge.
assert.equal(S.fromBarEntry, undefined);
assert.equal(merge({}, { displayMode: 'text' }), null, 'the old key is only ever read, never written');

// stepping a choice (the widget test's cycle, the panel's Enter)


// --- patterns (E1): what a pattern holds, checked before anything uses it
const music = { layout: 'lua:kumiko-columns', weights: { cols: [1.2, 0.8] }, alreadyOpen: 'new',
  places: [{ app: 'spotify', class: 'Spotify', x: 0.25, y: 0.5, keep: 'follow' }, { app: '', class: 'foot' }] };
let rp = S.read(JSON.stringify({ patterns: { Music: music }, assign: { 2: 'Music' }, patternsAtLogin: true }));
assert.deepEqual(clean(rp.warnings), []);
assert.deepEqual(clean(rp.settings.patterns.Music), { layout: 'lua:kumiko-columns', weights: { cols: [1.2, 0.8] }, alreadyOpen: 'new',
  opens: 'login', ifNotEmpty: 'fill', showInMenu: true,
  places: [{ app: 'spotify', class: 'Spotify', x: 0.25, y: 0.5, keep: 'follow' }, { app: '', class: 'foot', x: 0.5, y: 0.5, keep: 'off' }] },
  'defaults filled in: no app (bring only), the middle, keep off');
assert.deepEqual(clean(rp.settings.assign), { 2: 'Music' });
assert.equal(rp.settings.patternsAtLogin, true);
assert.equal(S.read('{"slots": 0}').settings.workspacesShown, 'inUse', 'P8: slots 0 (before P8) reads as in use only');
assert.equal(S.read('{"slots": 0, "workspacesShown": "upTo"}').settings.workspacesShown, 'upTo', 'the new key wins');
assert.equal(S.readPattern({ showInMenu: false }).pattern.showInMenu, false);
assert.ok(S.readPattern({ showInMenu: 'no' }).problem, 'showInMenu: true or false only');
assert.deepEqual(clean(S.readPattern({}).pattern), { layout: '', weights: {}, alreadyOpen: 'new', opens: 'firstVisit', ifNotEmpty: 'fill', showInMenu: true, places: [] },
  'an empty pattern: start another (Cody), first visit, fill in, no layout');
for (const v of ['firstVisit', 'everyVisit', 'login', 'manual']) assert.equal(S.readPattern({ opens: v }).pattern.opens, v);
for (const v of ['fill', 'ownOnly', 'empty']) assert.equal(S.readPattern({ ifNotEmpty: v }).pattern.ifNotEmpty, v);
assert.ok(S.readPattern({ opens: 'always' }).problem, 'opens: only its values');
assert.ok(S.readPattern({ ifNotEmpty: true }).problem, 'ifNotEmpty: only its values');
const legacyLogin = S.read(JSON.stringify({ patternsAtLogin: true, patterns: { A: {}, B: { opens: 'manual' } } })).settings.patterns;
assert.deepEqual([legacyLogin.A.opens, legacyLogin.B.opens], ['login', 'manual'], 'the old at-login switch: patterns that do not say open at login');
assert.deepEqual(clean(S.read('{"oneWindowApps": ["signal", "signal", "Spotify"]}').settings.oneWindowApps), ['signal', 'Spotify'], 'one-window apps: classes, once each');
assert.equal(S.read('{"oneWindowApps": ["a\\nb", "ok"]}').warnings.length, 1, 'a bad class is dropped with a warning');
assert.deepEqual(clean(S.read('{"oneWindowApps": "signal"}').settings.oneWindowApps), [], 'not a list: none');
assert.notEqual(merge({}, { oneWindowApps: ['signal'] }), null);
assert.equal(merge({}, { oneWindowApps: [''] }), null);
assert.equal(S.readPattern({ alreadyOpen: 'bring' }).pattern.alreadyOpen, 'bring');
const bad = p => S.read(JSON.stringify({ patterns: { P: Object.assign({ places: [{ class: 'c' }] }, p) } }));
for (const [what, p] of [
  ['an unknown layout', { layout: 'spiral' }], ['a plain layout name for a Lua one', { layout: 'kumiko-grid' }],
  ['weights not a list', { weights: { cols: 2 } }], ['a zero weight', { weights: { cols: [1, 0] } }],
  ['a negative weight', { weights: { rows: [-1] } }], ['an unknown axis', { weights: { diag: [1] } }],
  ['too many weights', { weights: { cols: Array(65).fill(1) } }], ['alreadyOpen other', { alreadyOpen: 'maybe' }],
  ['places not a list', { places: {} }], ['too many places', { places: Array(17).fill({ class: 'c' }) }],
  ['a place without a class', { places: [{ app: 'x' }] }], ['an empty class', { places: [{ class: '' }] }],
  ['a class with a newline', { places: [{ class: 'a\nb' }] }], ['a position past 1', { places: [{ class: 'c', x: 1.5 }] }],
  ['a position as text', { places: [{ class: 'c', y: '0.5' }] }], ['keep true (old style)', { places: [{ class: 'c', keep: true }] }],
]) {
  const r = bad(p);
  assert.equal(Object.keys(r.settings.patterns).length, 0, what + ': the pattern is dropped');
  assert.equal(r.warnings.length, 1, what + ': and said once');
}
for (const app of ['spotify', 'Google Messages', 'org.telegram', 'a@b.c', 'Slay the Spire 2', '']) assert.equal(S.appProblem(app), '', JSON.stringify(app));
for (const app of ['-x', ' x', '.hidden', 'a/b', '../x', 'a"b', "a'b", 'a`b', 'a$b', 'a\\b', 'a\nb', 'x.desktop', 'x'.repeat(129), 3, null])
  assert.notEqual(S.appProblem(app), '', JSON.stringify(app));
const names = S.read(JSON.stringify({ patterns: { 'e+1': {}, Code: {}, code: {}, Music: [] } }));
assert.deepEqual(Object.keys(names.settings.patterns), ['Code'], 'pattern names: the allow-list, unique ignoring case, objects only');
assert.equal(names.warnings.length, 3);
const many = {}; for (let i = 0; i < 40; i++) many['P' + i] = {};
assert.equal(Object.keys(S.read(JSON.stringify({ patterns: many })).settings.patterns).length, 32, 'at most 32');
const as = S.read(JSON.stringify({ patterns: { Music: {} }, assign: { 2: 'Music', 3: 'Gone', x: 'Music', 4: 7, 101: 'Music' } }));
assert.deepEqual(clean(as.settings.assign), { 2: 'Music' }, 'only workspace numbers, only existing patterns');
assert.equal(as.warnings.length, 4);
assert.equal(S.read(JSON.stringify({ assign: { 2: 'Music' } })).settings.assign[2], undefined, 'no patterns: no assignment');
// what's read saves back as it is (the panel edits patterns as read)
const asRead = S.read(JSON.stringify({ patterns: { Solo: { places: [{ class: 'c' }] }, Music: music } })).settings.patterns;
assert.notEqual(merge({}, { patterns: asRead }), null, 'a pattern as read (layout "", no sizes) saves back');
assert.deepEqual(clean(S.readPatterns(JSON.parse(JSON.stringify(asRead))).patterns), clean(asRead), 'and reads back the same');
// saving: a pattern that wouldn't read back is refused whole
assert.deepEqual(clean(merge({}, { patterns: { Music: music } })), { patterns: { Music: music } });
assert.equal(merge({}, { patterns: { Music: { layout: 'spiral' } } }), null);
assert.equal(merge({}, { patterns: { 'e+1': {} } }), null);
assert.deepEqual(clean(merge({}, { assign: { 2: 'Music' } })), { assign: { 2: 'Music' } });
assert.equal(merge({}, { assign: { 2: 'e+1' } }), null);
assert.equal(merge({}, { assign: { x: 'Music' } }), null);

// --- R4 (and redesign C): a save is edits on the file as written; what the
// reader refused, and fields it doesn't know, stay byte for byte
{
  const file = {
    names: { 1: 'Main', 2: 'Main', 3: 'Chat' },                     // 2: a name used twice
    patterns: {
      Work: { places: [{ app: 'a', class: 'A', keep: 'folow' }] },   // a typo: refused
      Music: { opens: 'manual', futureField: { x: 1 }, places: [{ app: 'm', class: 'M', placeFuture: true }] },
      Old: { places: [] } },
    assign: { 4: 'Work', 5: 'Music', 6: 'Old' },
    someFutureKey: true };
  const read = S.read(JSON.stringify(file));
  assert.ok(read.warnings.length >= 2, 'the refusals are reported');
  assert.deepEqual(Object.keys(clean(read.settings.patterns)).sort(), ['Music', 'Old'], 'Work is not used');
  const save = edits => clean(S.applyEdits(read.raw, edits));
  let out = save([{ set: ['names', '7'], value: 'Games' }]);
  assert.deepEqual(out.names, { 1: 'Main', 2: 'Main', 3: 'Chat', 7: 'Games' }, 'the refused name stays');
  assert.equal(out.someFutureKey, true);
  assert.equal(save([{ set: ['names', '2'], value: 'Media' }]).names[2], 'Media', 'a name set over a refused one: the new one wins');
  assert.equal(S.applyEdits(read.raw, [{ set: ['names', '8'], value: 'chat' }]), null, 'a name another workspace has (ignoring case): refused');
  // Deleting a pattern and its assignments: Work and its assignment survive.
  out = save([{ remove: ['patterns', 'Old'] }, { remove: ['assign', '6'] }]);
  assert.deepEqual(Object.keys(out.patterns).sort(), ['Music', 'Work']);
  assert.deepEqual(out.patterns.Work, file.patterns.Work, 'the refused pattern, byte for byte');
  assert.deepEqual(out.patterns.Music, file.patterns.Music, 'an untouched pattern as written');
  assert.deepEqual(out.assign, { 4: 'Work', 5: 'Music' });
  // One field of a pattern: everything else in it stays, inside places too.
  out = save([{ set: ['patterns', 'Music', 'opens'], value: 'everyVisit' }]);
  assert.equal(out.patterns.Music.opens, 'everyVisit');
  assert.deepEqual(out.patterns.Music.futureField, { x: 1 });
  out = save([{ set: ['patterns', 'Music', 'places', 0, 'keep'], value: 'quiet' }]);
  assert.equal(out.patterns.Music.places[0].keep, 'quiet');
  assert.equal(out.patterns.Music.places[0].placeFuture, true, "a place's field Kumiko doesn't know stays");
  assert.equal(S.applyEdits(read.raw, [{ set: ['patterns', 'Music', 'places', 5, 'keep'], value: 'quiet' }]), null, 'no such place: refused');
  assert.equal(S.applyEdits(read.raw, [{ set: ['patterns', 'Music', 'opens'], value: 'sometimes' }]), null, 'a bad value: refused');
  // Renaming a pattern keeps it whole, and refuses a clash.
  out = save([{ rename: ['patterns', 'Music'], to: 'Tunes' }, { set: ['assign', '5'], value: 'Tunes' }]);
  assert.deepEqual(out.patterns.Tunes, file.patterns.Music);
  assert.equal(out.assign[5], 'Tunes');
  assert.equal(S.applyEdits(read.raw, [{ rename: ['patterns', 'Music'], to: 'old' }]), null, 'a name another pattern has: refused');
  assert.equal(S.applyEdits({ patterns: { Music: { layout: 'bogus', note: 'mine' }, Work: { places: [] } } }, [{ rename: ['patterns', 'Work'], to: 'Music' }]), null,
    'renaming onto the exact name of an entry the reader refused: refused, the entry kept');
  const full = { patterns: {} };
  for (let i = 0; i < 32; i++) full.patterns['P' + i] = { places: [] };
  assert.ok(S.applyEdits(full, [{ set: ['patterns', 'P0', 'opens'], value: 'manual' }]), '32 patterns: an edit is fine');
  assert.equal(S.applyEdits(full, [{ set: ['patterns', 'P32'], value: { places: [] } }]), null, 'a 33rd pattern (one the reader would skip): refused');
  // A class list: added once, dropped, capped; a bad class refused.
  out = save([{ add: ['oneWindowApps'], value: 'signal' }, { add: ['oneWindowApps'], value: 'signal' }]);
  assert.deepEqual(out.oneWindowApps, ['signal']);
  assert.deepEqual(save([{ add: ['oneWindowApps'], value: 'a' }, { add: ['oneWindowApps'], value: 'b', max: 1 }]).oneWindowApps, ['b']);
  assert.equal(S.applyEdits(read.raw, [{ add: ['oneWindowApps'], value: 'a\nb' }]), null);
  // Unknown keys: never set, but a remove of one is fine; the change itself is still checked.
  assert.equal(S.applyEdits(read.raw, [{ set: ['someFutureKey'], value: false }]), null);
  assert.equal(S.applyEdits(read.raw, [{ set: ['names', '1'], value: 'x/../\u0000' }]), null);
  assert.equal(clean(merge({}, { names: { 1: 'A' } })).names[1], 'A', 'a whole-key change still works');
}

// --- R35/R36: words that can't be names
for (const bad of ['next', 'Next', '__proto__', 'constructor', 'prototype']) assert.notEqual(S.nameProblem(bad), '', bad);
for (const ok of ['nexter', 'Next steps', 'proto']) assert.equal(S.nameProblem(ok), '', ok);
{
  // A "__proto__" pattern in the file: refused (kept as written), the others
  // still read and editable, and a save neither drops nor misplaces it.
  const text = '{"patterns": {"__proto__": {"places": []}, "Work": {"places": []}}}';
  const read = S.read(text);
  assert.deepEqual(Object.keys(read.settings.patterns), ['Work']);
  assert.ok(read.warnings.some(w => w.includes('__proto__')));
  const out = S.applyEdits(read.raw, [{ set: ['patterns', 'Home'], value: { places: [] } }]);
  assert.deepEqual(Object.keys(JSON.parse(S.serialize(out)).patterns).sort(), ['Home', 'Work', '__proto__']);
}

// A top-level "__proto__" key Kumiko doesn't know survives a save too.
{
  const raw = JSON.parse('{"__proto__": {"x": 1}, "chipShows": "name"}');
  assert.deepEqual(JSON.parse(S.serialize(merge(raw, { chipShows: 'both' })))['__proto__'], { x: 1 });
}

console.log('Settings tests passed');
