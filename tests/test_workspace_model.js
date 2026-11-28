const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
// The plugin's code lives in src/ (the repo root is the plugin's folder).
const SRC = path.join(__dirname, '..', 'src');
const vm = require('node:vm');
const policy = vm.createContext({});
vm.runInContext(fs.readFileSync(path.join(SRC, 'WorkspaceModel.js'), 'utf8'), policy);
const clean = value => JSON.parse(JSON.stringify(value));
const ws = (id, name, monitorName = 'A', count = 1) => ({id, name, monitorName, windows: Array(count).fill({})});
const data = [
  ws(1, '1'), ws(3, '3', 'A', 0), ws(11, '11', 'B'), ws(-1300, 'design'),
  ws(-99, 'special:minimized'), ws(-98, 'special:qconsole'),
  ws(-97, 'special:scratchpad'), ws(-96, 'special:screensaver'),
  ws(-95, 'special:notes'), ws(-94, 'special:<img src="https://example.invalid">')
];
const monitors = [{name: 'A', specialWorkspace: {name: 'special:qconsole'}}, {name: 'B', specialWorkspace: {name: ''}}];
let groups = clean(policy.partition(data, 'A', 0, 3, monitors));
assert.deepEqual(groups.regular.map(w => w.name), ['1', '3', 'design']);
assert.deepEqual(groups.overlays.map(w => w.name).slice(0, 2), ['special:scratchpad', 'special:qconsole']);
assert.ok(!groups.overlays.some(w => ['special:minimized', 'special:screensaver'].includes(w.name)));
assert.ok(groups.overlays.some(w => w.name === 'special:notes'));
groups = clean(policy.partition(data, 'B', 1, 11, monitors));
assert.deepEqual(groups.regular.map(w => w.name), ['11']);
assert.ok(!groups.overlays.some(w => w.name === 'special:qconsole'));
// slots: 1..N of this monitor's block always show (Omarchy's widget does 5)
groups = clean(policy.partition(data, 'A', 0, 1, monitors, 5));
assert.deepEqual(groups.regular.map(w => w.id), [1, 2, 3, 4, 5, -1300], 'empty 2, 4, 5 appear; 3 (empty, existing) too');
assert.deepEqual(groups.regular.filter(w => w.empty).map(w => w.id), [2, 4, 5]);
assert.deepEqual(groups.regular.find(w => w.id === 4).windows, []);
groups = clean(policy.partition(data, 'B', 1, 11, monitors, 3));
assert.deepEqual(groups.regular.map(w => w.id), [11, 12, 13], 'monitor B: its own block');
groups = clean(policy.partition([ws(1, '1'), ws(2, '2', 'B')], 'A', 0, 1, monitors, 3));
assert.deepEqual(groups.regular.map(w => w.id), [1, 3], 'workspace 2 sits on B: not shown twice');
groups = clean(policy.partition([ws(1, 'Main'), ws(7, '7')], 'A', 0, 1, monitors, 0));
assert.deepEqual(groups.regular.map(w => w.id), [1, 7], 'slots 0: only occupied');
groups = clean(policy.partition([ws(9, '9')], 'A', 0, 1, monitors, 99));
assert.equal(groups.regular.length, 10, 'slots past 10 are capped at the block');
// names: empty workspaces show their configured name (B2); renames (B1)
groups = clean(policy.partition([ws(1, '1')], 'A', 0, 1, monitors, 5, { 2: 'Media', 4: 'Com', 12: 'Far' }));
assert.deepEqual(groups.regular.map(w => policy.label(w, 0)), ['1', 'Media', '3', 'Com', '5']);
const named = [ws(1, '1'), ws(2, 'Media'), ws(3, 'Theirs'), ws(4, '4'), ws(-9, 'special:x')];
assert.deepEqual(clean(policy.renames(named, { 1: 'Main', 2: 'Media' }, {})), [{ id: 1, name: 'Main' }], 'only what differs');
assert.deepEqual(clean(policy.renames(named, {}, { 2: 'Media', 3: 'Mine' })), [{ id: 2, name: '2' }],
  'a name Kumiko gave goes back to the number; one someone else changed is left alone');
assert.deepEqual(clean(policy.renames(named, {}, {})), [], 'nothing configured: nothing renamed');
// B4: a guest (an unplugged monitor's workspace on a borrowed number) keeps its home name
const guests = policy.parseMerged('3\t11\tDell X\n7\t12\tDell X\nbad\n0\t1\tx\n');
assert.deepEqual(clean(guests), { 3: 11, 7: 12 });
assert.equal(Object.getPrototypeOf(guests), null);
const visiting = [ws(3, 'Desk'), ws(7, '7'), ws(1, '1')];
assert.deepEqual(clean(policy.renames(visiting, { 1: 'Main', 3: 'Chat', 11: 'Desk', 12: 'Docs' }, { 3: 'Chat', 7: 'Old' }, guests)),
  [{ id: 7, name: 'Docs' }, { id: 1, name: 'Main' }], 'guest 3 keeps Desk (not Chat); guest 7 gets its home name Docs');
assert.deepEqual(clean(policy.renames([ws(7, 'Seven')], {}, { 7: 'Seven' }, { 7: 12 })), [], 'a guest is never renamed back to its borrowed number');
assert.equal(policy.label(ws(11, '11', 'B'), 1), '1');
assert.equal(policy.label(ws(20, '20', 'B'), 1), '0');
assert.equal(policy.label(ws(10, '10'), 0), '0');
assert.equal(policy.label(ws(-1300, 'design'), 0), 'design');
// A guest (another monitor's workspace, numbered in its block) shows its own
// number, not this monitor's slot (fit review 2, N1).
assert.equal(policy.label(ws(13, '13', 'A'), 0), '13');
assert.equal(policy.label(ws(13, 'Desk', 'A'), 0, true), 'Desk', 'a guest with a name: the name, never a slot');
assert.equal(policy.kind('floating'), 'regular');
assert.equal(policy.kind('special:minimized-copy'), 'overlay');
assert.equal(policy.label(ws(-98, 'special:qconsole'), 0), '>_');
assert.equal(policy.isViewed(ws(3, '3', 'A', 0), 3, ''), true); // empty viewed workspace
assert.equal(policy.isViewed(ws(3, '3'), 3, 'special:qconsole'), false);
assert.equal(policy.isViewed(ws(3, '3'), 3, 'special:scratchpad'), false);
assert.equal(policy.isViewed(ws(-97, 'special:scratchpad'), 3, 'special:scratchpad'), true);
assert.equal(policy.isViewed(ws(3, '3'), 3, ''), true); // restored after closing the overlay
for (const opened of ['', 'special:qconsole', 'special:scratchpad']) {
  const candidates = [ws(3, '3'), ws(-97, 'special:scratchpad'), ws(-98, 'special:qconsole')];
  assert.equal(candidates.filter(w => policy.isViewed(w, 3, opened)).length, 1);
}
assert.equal(policy.isViewed(ws(1, '1'), 3, ''), false);
assert.equal(policy.isViewed(ws(-98, 'special:qconsole'), 3, 'special:qconsole'), true);
assert.equal(policy.isViewed(ws(-97, 'special:scratchpad'), 3, 'special:qconsole'), false);
assert.equal(policy.isViewed(ws(-99, 'special:minimized'), -99, ''), false);
assert.equal(policy.windowActive(false, true), false); // hidden overlay retains stale window focus
assert.equal(policy.windowActive(false, false), false);
assert.equal(policy.windowActive(true, false), false);
assert.equal(policy.windowActive(true, true), true);
assert.equal(policy.icon('1'), '');
assert.equal(policy.icon('special:qconsole'), '\uf489');
assert.equal(policy.icon('special:scratchpad'), '\u{f014c}');
assert.equal(policy.icon('special:minimized'), '\u{f10ac}');
assert.equal([...policy.icon('special:notes')].length, 1);
assert.equal(policy.origin(['omarchy-minimized-from-3']), 3);
assert.equal(policy.origin(['omarchy-minimized-from-3', 'omarchy-minimized-from-4']), 0);
assert.equal(policy.origin(['omarchy-minimized-from-0', 'other']), 0);
assert.equal(policy.origin(['omarchy-minimized-from-3', 'omarchy-minimized-from-3']), 3, 'the same home twice is one home');
assert.equal(policy.origin(['omarchy-minimized-from-2147483648']), 0, 'past a workspace id: none');
assert.equal(policy.safeTooltip('<img src="https://example.invalid">&'), '\u2039img src="https://example.invalid"\u203a&', 'no tag can form');
assert.equal(policy.safeTooltip(policy.label(ws(-42, 'special:<b>notes</b>'), 0)), '\u2039b\u203anotes\u2039/b\u203a');
assert.equal(policy.safeTooltip('Q&A - R&D notes'), 'Q&A - R&D notes', 'shown as plain text: no entities to read');

// --- U7: the number with the name
assert.equal(policy.label({ id: 1, name: 'Main' }, 0, true), '1 Main');
assert.equal(policy.label({ id: 10, name: 'Ten' }, 0, true), '0 Ten', 'workspace 10 is key 0');
assert.equal(policy.label({ id: 1, name: 'Main' }, 0, false), 'Main');
assert.equal(policy.label({ id: 3, name: '3' }, 0, true), '3', 'a number alone stays a number');
assert.equal(policy.label({ id: 12, name: 'Far' }, 0, true), 'Far', "another monitor's workspace: no local number");
assert.equal(policy.label({ id: 12, name: 'Far' }, 1, true), '2 Far', "on its own monitor's bar");
assert.equal(policy.label({ id: -98, name: 'special:qconsole' }, 0, true), '>_');

// --- U7: which windows show, and in what order
const e = (address, name, launch, recent, minimized = false) => ({ address, name, launch, recent, minimized });
const wins = [e('a', 'Zed', 0, 2), e('b', 'chrome', 1, 0), e('c', 'Alacritty', 2, 9), e('m', 'Mail', 3, 1, true)];
const base = { iconsShown: 'unminimized', iconsOn: 'all', iconSort: 'launch' };
const shown = (over, viewed = true) => policy.shownWindows(wins, Object.assign({}, base, over), viewed).map(w => w.address).join('');
assert.equal(shown({}), 'abc', 'unminimized, in launch order');
assert.equal(shown({ iconsShown: 'all' }), 'abcm', 'all: the minimized one too');
assert.equal(shown({ iconsShown: 'active' }), 'b', 'active: the most recently focused');
assert.equal(policy.shownWindows([e('m', 'M', 0, 0, true)], Object.assign({}, base, { iconsShown: 'active' }), true).length, 0,
  'a minimized window is never the active one');
assert.equal(policy.shownWindows([e('x', 'X', 5, Infinity), e('y', 'Y', 2, Infinity)], Object.assign({}, base, { iconsShown: 'active' }), true)[0].address,
  'y', 'none focused yet: the first opened');
assert.equal(shown({ iconSort: 'alpha' }), 'cba', 'alphabetical, ignoring case');
assert.equal(shown({ iconSort: 'recent' }), 'bac', 'most recent first');
assert.equal(shown({ iconSort: 'recent', iconsShown: 'all' }), 'bmac');
assert.equal(shown({ iconsOn: 'active' }, false), '', 'active only: not on a workspace out of view');
assert.equal(shown({ iconsOn: 'active' }, true), 'abc');
assert.equal(shown({ iconsOn: 'inactive' }, true), '', 'inactive only: not on the one in view');
assert.equal(shown({ iconsOn: 'inactive' }, false), 'abc');
assert.deepEqual(wins.map(w => w.address), ['a', 'b', 'c', 'm'], 'the input is left alone');
const ties = [e('p', 'same', 4, Infinity), e('q', 'Same', 1, Infinity)];
assert.equal(policy.shownWindows(ties, Object.assign({}, base, { iconSort: 'alpha' }), true).map(w => w.address).join(''), 'qp', 'ties: launch order');

// --- U7: how an icon looks
const look = (over, focused, viewed) => policy.iconLook(Object.assign({ iconColour: 'activeWindow', colourType: 'true', focusedTrueColour: false }, over), focused, viewed);
assert.equal(look({}, true, true), 'true', 'the focused window in colour (the default, as before U7)');
assert.equal(look({}, false, true), 'plain', 'the rest plain');
assert.equal(look({ iconColour: 'activeWorkspace' }, false, true), 'true');
assert.equal(look({ iconColour: 'activeWorkspace' }, false, false), 'plain');
assert.equal(look({ iconColour: 'all' }, false, false), 'true');
assert.equal(look({ iconColour: 'all', colourType: 'grayscale' }, false, false), 'grayscale');
assert.equal(look({ iconColour: 'all', colourType: 'theme' }, true, true), 'theme');
assert.equal(look({ iconColour: 'all', colourType: 'theme', focusedTrueColour: true }, true, true), 'true', 'the override');
assert.equal(look({ iconColour: 'activeWorkspace', colourType: 'grayscale', focusedTrueColour: true }, false, true), 'grayscale', 'the override is for the focused one only');
const dim = (d, focused, viewed, minimized = false) => policy.iconDimmed({ dimIcons: d }, focused, viewed, minimized);
assert.deepEqual([dim('allButActive', true, true), dim('allButActive', false, true)], [false, true]);
assert.deepEqual([dim('inactiveWorkspaces', false, true), dim('inactiveWorkspaces', false, false)], [false, true]);
assert.deepEqual([dim('none', false, false), dim('none', false, false, true)], [false, true], 'minimized: always faded');

// --- U7: focus order (most recent first)
let order = policy.focusOrder([], '0xab', 3);
order = policy.focusOrder(order, 'cd', 3);
order = policy.focusOrder(order, 'ab', 3);
assert.deepEqual(clean(order), ['ab', 'cd'], 'refocused moves to the front, once');
order = policy.focusOrder(policy.focusOrder(order, 'ef', 3), '12', 3);
assert.deepEqual(clean(order), ['12', 'ef', 'ab'], 'capped');
assert.deepEqual(clean(policy.focusOrder(order, 'not an address', 3)), ['12', 'ef', 'ab'], 'junk ignored');
assert.deepEqual(clean(policy.focusOrder(order, '', 3)), ['12', 'ef', 'ab'], 'no window focused: unchanged');
console.log('Workspace classification, multi-monitor, origin and tooltip tests passed');
