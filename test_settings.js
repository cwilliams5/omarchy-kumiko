// Settings.js: reading kumiko.json, merging a change, bringing values over
// from the old bar entry.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const S = vm.createContext({});
vm.runInContext(fs.readFileSync(path.join(__dirname, 'Settings.js'), 'utf8'), S);
const clean = value => JSON.parse(JSON.stringify(value));

// defaults
assert.deepEqual(clean(S.defaults()), { layoutButtonSide: 'left', layoutClick: 'menu', chipShows: 'both', windowsAs: 'icons',
  showNumber: false, slots: 5, specialWorkspaces: 'none', activeStyle: 'pill', hoverHighlight: true, tooltips: true,
  iconsShown: 'unminimized', iconsOn: 'all', iconSort: 'launch', iconColour: 'activeWindow', colourType: 'true',
  focusedTrueColour: false, dimIcons: 'allButActive', iconSize: 16, iconClickFocusesWindow: false, iconSpacing: 4,
  workspaceSpacing: 2, chipPadding: 5, labelGap: 4, windowNameMaxWidth: 100, names: {} });

// names (B1): the allow-list, by workspace number, unique ignoring case
for (const ok of ['Main', 'Media', 'RDP', 'Game', '研发', '🦉 owl', 'emptiness', 'x'.repeat(32)]) assert.equal(S.nameProblem(ok), '', ok);
for (const bad of ['', ' Main', 'Main ', '2nd', '+1', '-x', '~1', 'e+1', 'r-2', 'm~1', 'special', 'Special x', 'name:x', 'empty',
  'emptynm', 'prev', 'previous', 'a\nb', 'tab\there', 'quo"te', 'back\\slash', 'x'.repeat(33), 7, null]) assert.notEqual(S.nameProblem(bad), '', JSON.stringify(bad));
let rn = S.read(JSON.stringify({ names: { 1: 'Main', 2: 'main', 3: 'Com', 4: 'e+1', 0: 'Zero', 101: 'Far', x: 'Y' } }));
assert.deepEqual(clean(rn.settings.names), { 1: 'Main', 3: 'Com' });
assert.equal(rn.warnings.length, 5, 'one warning per refused name');
assert.deepEqual(clean(S.read('{"names": []}').settings.names), {}, 'not an object: none');
assert.deepEqual(clean(S.merge({}, { names: { 1: 'Main' } })), { names: { 1: 'Main' } });
assert.equal(S.merge({}, { names: { 1: 'e+1' } }), null, 'a save with a refused name is refused');
assert.equal(S.merge({}, { names: { 1: 'A', 2: 'a' } }), null, 'and with a duplicate');
assert.equal(S.read('{"specialWorkspaces": "icons"}').settings.specialWorkspaces, 'icons');
assert.equal(S.read('{"showSpecialWorkspaces": true}').settings.specialWorkspaces, 'both', 'the old switch, on: glyph and icons');
assert.equal(S.read('{"showSpecialWorkspaces": false}').settings.specialWorkspaces, 'none');
assert.equal(S.read('{"showSpecialWorkspaces": "yes"}').settings.specialWorkspaces, 'none', 'the old switch: a JSON boolean only');
assert.equal(S.read('{"showSpecialWorkspaces": true, "specialWorkspaces": "icons"}').settings.specialWorkspaces, 'icons', 'the new key wins');
assert.equal(S.read('{"iconClickFocusesWindow": 1}').settings.iconClickFocusesWindow, false);
assert.equal(S.read('{"iconSize": 40}').settings.iconSize, 16, 'out of range');
assert.equal(S.read('{"layoutButtonSide": "right"}').settings.layoutButtonSide, 'right');
assert.deepEqual(clean(S.merge({}, { specialWorkspaces: 'both' })), { specialWorkspaces: 'both' });
assert.equal(S.merge({}, { specialWorkspaces: true }), null);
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
const choices = { chipShows: ['both', 'name', 'windows'], specialWorkspaces: ['both', 'icons', 'none'], windowsAs: ['icons', 'names'], activeStyle: ['pill', 'fill', 'outline', 'bold'],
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

// merge: only changed keys change; undefined removes; bad changes refused
const raw = { chipShows: 'name', windowNameMaxWidth: 'oops', future: [1, 2] };
assert.deepEqual(clean(S.merge(raw, { chipShows: 'windows' })), { chipShows: 'windows', windowNameMaxWidth: 'oops', future: [1, 2] });
assert.deepEqual(clean(S.merge(raw, { chipShows: undefined })), { windowNameMaxWidth: 'oops', future: [1, 2] });
assert.equal(S.merge(raw, { chipShows: 'loud' }), null);
assert.equal(S.merge(raw, { unknown: 1 }), null);
assert.equal(S.merge(raw, { displayMode: 'loud' }), null, 'the old key only with an old value');
assert.deepEqual(clean(S.merge({}, { displayMode: 'text' })), { displayMode: 'text' }, "a Konospaces entry's migration keeps it");
assert.deepEqual(clean(raw), { chipShows: 'name', windowNameMaxWidth: 'oops', future: [1, 2] }, 'merge leaves its input alone');
assert.equal(S.serialize({ a: 1 }), '{\n  "a": 1\n}\n');

// the old bar entry: only known keys with good values (and the old displayMode)
assert.deepEqual(clean(S.fromBarEntry({ id: 'konochi.konospaces', displayMode: 'original', windowNameMaxWidth: 80, other: 1 })),
  { displayMode: 'original', windowNameMaxWidth: 80 });
assert.deepEqual(clean(S.fromBarEntry({ displayMode: 'loud' })), {});
assert.deepEqual(clean(S.fromBarEntry(null)), {});

// stepping a choice (the widget test's cycle, the panel's Enter)
assert.deepEqual(['both', 'name', 'windows'].map(v => S.nextValue('chipShows', v)), ['name', 'windows', 'both']);
assert.equal(S.nextValue('tooltips', true), false);
assert.equal(S.nextValue('iconSize', 16), undefined);
assert.equal(S.nextValue('nope', 1), undefined);

console.log('Settings tests passed');
