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
assert.deepEqual(clean(S.defaults()), { displayMode: 'icons', layoutButtonSide: 'left', layoutClick: 'menu', slots: 5,
  showSpecialWorkspaces: true, iconSize: 16, iconSpacing: 8, iconClickFocusesWindow: false, windowNameMaxWidth: 100 });
assert.equal(S.read('{"showSpecialWorkspaces": false}').settings.showSpecialWorkspaces, false);
assert.equal(S.read('{"showSpecialWorkspaces": "no"}').settings.showSpecialWorkspaces, true, 'a bool must be a JSON boolean');
assert.equal(S.read('{"iconClickFocusesWindow": 1}').settings.iconClickFocusesWindow, false);
assert.equal(S.read('{"iconSize": 40}').settings.iconSize, 16, 'out of range');
assert.equal(S.read('{"layoutButtonSide": "right"}').settings.layoutButtonSide, 'right');
assert.deepEqual(clean(S.merge({}, { showSpecialWorkspaces: false })), { showSpecialWorkspaces: false });
assert.equal(S.merge({}, { showSpecialWorkspaces: 'false' }), null);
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
const r = S.read('{"displayMode": "text", "windowNameMaxWidth": 9999, "future": {"x": 1}}');
assert.deepEqual(clean(r.problems), []);
assert.equal(r.settings.displayMode, 'text');
assert.equal(r.settings.windowNameMaxWidth, 100);
assert.equal(r.warnings.length, 1);
assert.deepEqual(clean(r.raw.future), { x: 1 });
assert.equal(S.read('{"windowNameMaxWidth": 50.5}').settings.windowNameMaxWidth, 100, 'not an integer');
assert.equal(S.read('{"displayMode": "constructor"}').settings.displayMode, 'icons');
assert.equal(S.read('{"__proto__": {"displayMode": "none"}}').settings.displayMode, 'icons', 'a __proto__ key changes nothing');

// merge: only changed keys change; undefined removes; bad changes refused
const raw = { displayMode: 'text', windowNameMaxWidth: 'oops', future: [1, 2] };
assert.deepEqual(clean(S.merge(raw, { displayMode: 'none' })), { displayMode: 'none', windowNameMaxWidth: 'oops', future: [1, 2] });
assert.deepEqual(clean(S.merge(raw, { displayMode: undefined })), { windowNameMaxWidth: 'oops', future: [1, 2] });
assert.equal(S.merge(raw, { displayMode: 'loud' }), null);
assert.equal(S.merge(raw, { unknown: 1 }), null);
assert.deepEqual(clean(raw), { displayMode: 'text', windowNameMaxWidth: 'oops', future: [1, 2] }, 'merge leaves its input alone');
assert.equal(S.serialize({ a: 1 }), '{\n  "a": 1\n}\n');

// the old bar entry: only known keys with good values
assert.deepEqual(clean(S.fromBarEntry({ id: 'konochi.konospaces', displayMode: 'original', windowNameMaxWidth: 80, other: 1 })),
  { displayMode: 'original', windowNameMaxWidth: 80 });
assert.deepEqual(clean(S.fromBarEntry({ displayMode: 'loud' })), {});
assert.deepEqual(clean(S.fromBarEntry(null)), {});

// right-click cycle
assert.deepEqual(['icons', 'text', 'original', 'none'].map(S.nextDisplayMode), ['text', 'original', 'none', 'icons']);

console.log('Settings tests passed');
