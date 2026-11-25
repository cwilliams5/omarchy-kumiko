// What Kumiko sends to Hyprland's Lua (WorkspaceModel.js) and the PID
// fallback (ApplicationIdentity.js). Every dispatch built here is run by a
// real Lua interpreter against a stand-in Hyprland API that only records
// calls, so a hostile name can be seen arriving as data and never as code.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const vm = require('node:vm');
const { execFileSync } = require('node:child_process');

const load = file => { const c = vm.createContext({}); vm.runInContext(fs.readFileSync(path.join(__dirname, file), 'utf8'), c); return c; };
const policy = load('WorkspaceModel.js');
const identity = load('ApplicationIdentity.js');
const clean = value => JSON.parse(JSON.stringify(value));

const lua = ['lua5.5', 'lua5.4', 'lua'].map(name => {
  try { return execFileSync('sh', ['-c', 'command -v ' + name]).toString().trim(); } catch { return ''; }
}).find(Boolean);

// The stand-in: hl.dsp.* and o.workspaces.focus build tables describing the
// call; hl.dispatch records them (running a function dispatcher like
// Hyprland does). `return hl.dispatch(<expr>)` is what `hyprctl dispatch`
// runs. Prints one line per dispatched step, as JSON-ish "name|arg".
const stand_in = `
local out = {}
local function ser(v)
  if type(v) ~= "table" then return tostring(v) end
  local keys = {}
  for k in pairs(v) do keys[#keys + 1] = k end
  table.sort(keys)
  local parts = {}
  for _, k in ipairs(keys) do parts[#parts + 1] = k .. "=" .. ser(v[k]) end
  return "{" .. table.concat(parts, ",") .. "}"
end
local function dsp(name) return function(arg) return { name = name, arg = arg } end end
hl = { dsp = { focus = dsp("focus"), window = { move = dsp("window.move"), alter_zorder = dsp("window.alter_zorder") },
  workspace = { toggle_special = dsp("workspace.toggle_special") } } }
o = { workspaces = { focus = function(slot, monitor) return { name = "o.workspaces.focus", arg = { slot = slot, monitor = monitor } } end } }
function hl.dispatch(d)
  if type(d) == "function" then d() return end
  out[#out + 1] = d.name .. "|" .. ser(d.arg)
end
function error(msg) out[#out + 1] = "RAN error(" .. tostring(msg) .. ")" end
local chunk = assert(load("return hl.dispatch(" .. io.read("a") .. ")"))
chunk()
io.write(table.concat(out, "\\n"))
`;
const runLua = (program, input) => execFileSync(lua, ['-e', program], { input }).toString();
const dispatched = expression => runLua(stand_in, expression).split('\n').filter(Boolean);

// --- luaQuote round-trips through a real Lua parser
const values = ['研发', 'special:研发', 'emoji-🦉', '"\\', Array.from({ length: 32 }, (_, n) => String.fromCharCode(n)).join('') + '\x7f',
  '\x00123\n456', '\\u7814', '"); error("not code") --', ']]  [[', '" .. os.execute("x") .. "'];
if (lua) {
  for (const value of values) assert.equal(runLua('io.write(' + policy.luaQuote(value) + ')'), value, 'round trip: ' + JSON.stringify(value));
} else console.log('SKIP: no lua binary, quoting not checked against a real parser');

// --- addresses
assert.equal(policy.isAddress('0xabc'), true);
assert.equal(policy.isAddress('abc'), true);
for (const bad of ['', '0x', 'xyz', '0xabc"', '0xabc )', '1'.repeat(17), null]) assert.equal(policy.isAddress(bad), false, String(bad));

// --- what a click sends
assert.equal(policy.focusWorkspace({ id: 3, name: 'Media' }, 0, 'eDP-1', ''), 'o.workspaces.focus(3, "eDP-1")');
assert.equal(policy.focusWorkspace({ id: 10, name: '10' }, 0, 'eDP-1', ''), 'o.workspaces.focus(10, "eDP-1")');
assert.equal(policy.focusWorkspace({ id: 13, name: 'Com' }, 0, 'eDP-1', ''), 'hl.dsp.focus({ workspace = "13" })', 'a guest is focused by id');
assert.equal(policy.focusWorkspace({ id: 13, name: '13' }, 1, 'HDMI-A-1', ''), 'o.workspaces.focus(3, "HDMI-A-1")', 'monitor 2 is block 1');
assert.equal(policy.restoreWindow('0xabc', 0, ''), '', 'no regular workspace to restore into');
assert.equal(policy.restoreWindow('0xabc', -1300, ''), '', 'a name: workspace is not a restore target');
assert.equal(policy.restoreWindow('0xabc"); error("x") --', 2, ''), '', 'not an address');

if (lua) {
  assert.deepEqual(dispatched(policy.focusWorkspace({ id: 3, name: 'Media' }, 0, 'eDP-1', '')), ['o.workspaces.focus|{monitor=eDP-1,slot=3}']);
  assert.deepEqual(dispatched(policy.focusWorkspace({ id: 2, name: 'x' }, 0, 'A', 'special:scratchpad')),
    ['workspace.toggle_special|scratchpad', 'o.workspaces.focus|{monitor=A,slot=2}'], 'an open overlay closes first');
  assert.deepEqual(dispatched(policy.restoreWindow('abc', 2, '')), [
    'window.move|{follow=false,window=address:0xabc,workspace=2}',
    'focus|{window=address:0xabc}', 'window.alter_zorder|{mode=top,window=address:0xabc}']);
  // Hostile text from Hyprland itself (monitor, special workspace and
  // name: workspace names) arrives as data, and nothing else runs.
  const evil = '"); error("pwned") --';
  assert.deepEqual(dispatched(policy.focusWorkspace({ id: 1, name: '1' }, 0, evil, '')), ['o.workspaces.focus|{monitor=' + evil + ',slot=1}']);
  assert.deepEqual(dispatched(policy.focusWorkspace({ id: -1300, name: evil }, 0, 'A', '')), ['focus|{workspace=name:' + evil + '}']);
  assert.deepEqual(dispatched(policy.toggleOverlay('special:' + evil, evil)), ['focus|{monitor=' + evil + '}', 'workspace.toggle_special|' + evil]);
  assert.deepEqual(dispatched(policy.focusWorkspace({ id: 4, name: '4' }, 0, 'A', 'special:' + evil)),
    ['workspace.toggle_special|' + evil, 'o.workspaces.focus|{monitor=A,slot=4}']);
}

// --- U6: a click on an app icon focuses that window
assert.equal(policy.focusWindow('0xabc"); error("x") --', ''), '', 'not an address');
if (lua) {
  assert.deepEqual(dispatched(policy.focusWindow('abc', '')), ['focus|{window=address:0xabc}', 'window.alter_zorder|{mode=top,window=address:0xabc}']);
  assert.deepEqual(dispatched(policy.focusWindow('0xabc', 'special:scratchpad')),
    ['workspace.toggle_special|scratchpad', 'focus|{window=address:0xabc}', 'window.alter_zorder|{mode=top,window=address:0xabc}']);
}

// --- names (B1): renames run through the real Lua, names arrive as data
assert.equal(policy.renameDispatch([]), '');
assert.equal(policy.renameDispatch([{ id: 'x', name: 'A' }, { id: 1.5, name: 'B' }]), '', 'only whole workspace numbers');
if (lua) {
  const stand_in_rename = stand_in.replace('workspace = { toggle_special', 'workspace = { rename = dsp("workspace.rename"), toggle_special');
  const renamed = expr => runLua(stand_in_rename, expr).split('\n').filter(Boolean);
  assert.deepEqual(renamed(policy.renameDispatch([{ id: 1, name: 'Main' }, { id: 2, name: '研发 🦉' }])),
    ['workspace.rename|{name=Main,workspace=1}', 'workspace.rename|{name=研发 🦉,workspace=2}']);
  // Past the allow-list, but quoting still holds (defense in depth).
  assert.deepEqual(renamed(policy.renameDispatch([{ id: 3, name: '"); error("pwned") --' }])),
    ['workspace.rename|{name="); error("pwned") --,workspace=3}']);
}

// --- Omarchy's per-monitor block file
const blocks = policy.parseBlocks('0\teDP-1\tSharp x\n1\tHDMI-A-1\tDell y\n\nbad line\n2\tconstructor\tz\n-1\tneg\tq\n');
assert.deepEqual(clean(blocks), { 'eDP-1': 0, 'HDMI-A-1': 1, constructor: 2 });
assert.equal(Object.getPrototypeOf(blocks), null, 'no prototype: connector names are keys');
assert.equal(policy.parseBlocks('')['toString'], undefined);

// --- the PID fallback
const exes = identity.parseExecutables('/proc/12/exe\t/usr/bin/foo\n/proc/13/exe\t\n/proc/x/exe\t/bin/a\n/proc/14/exe\t/opt/Bar/bar\n');
assert.deepEqual(clean(exes), { 12: '/usr/bin/foo', 14: '/opt/Bar/bar' });
const entries = [{ id: 'foo.desktop', command: ['/usr/bin/foo'] }, { id: 'bar.desktop', command: ['bar', '--x'] },
  { id: 'bar2.desktop', command: ['/usr/local/bin/baz'] }, { id: 'baz.desktop', command: ['baz'] }];
assert.deepEqual(clean(identity.processMatches(entries, exes)), { 12: 'foo.desktop', 14: 'bar.desktop' });
assert.deepEqual(clean(identity.processMatches(entries, { 20: '/usr/bin/baz' })), {}, 'two entries run baz: ambiguous');
assert.deepEqual(clean(identity.processMatches(entries, { 21: '/usr/local/bin/baz', 22: '/x/qux' })), { 21: 'bar2.desktop' }, 'an exact path beats the basename');

console.log('Dispatch, quoting, block file and PID fallback tests passed' + (lua ? '' : ' (no lua: quoting skipped)'));
