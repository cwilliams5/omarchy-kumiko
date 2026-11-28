// What Kumiko sends to Hyprland's Lua (WorkspaceModel.js) and the PID
// fallback (ApplicationIdentity.js). Every dispatch built here is run by a
// real Lua interpreter against a stand-in Hyprland API that only records
// calls, so a hostile name can be seen arriving as data and never as code.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
// The plugin's code lives in src/ (the repo root is the plugin's folder).
const SRC = path.join(__dirname, '..', 'src');
const vm = require('node:vm');
const { execFileSync } = require('node:child_process');

const load = file => { const c = vm.createContext({}); vm.runInContext(fs.readFileSync(path.join(SRC, file), 'utf8'), c); return c; };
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
const values = ['x/--batch;eval kumikoPWN=1;', 'a/hyprsunset', '/', 'a//b', '研发', 'special:研发', 'emoji-🦉', '"\\', Array.from({ length: 32 }, (_, n) => String.fromCharCode(n)).join('') + '\x7f',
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

// --- R1: hyprctl routes a request by searching the whole text for
// "/--batch", "/hyprsunset", "/plugin", ... (hyprctl main.cpp): no "/" may
// reach it from any builder, whatever the input. luaQuote writes it as \047.
assert.equal(policy.luaQuote('a/b'), '"a\\047b"');
const slashy = ['x/--batch;eval kumikoPWN=1;', 'a/hyprsunset', 'special:a/plugin', 'eDP/1'];
for (const text of slashy) {
  const built = [
    policy.renameDispatch([{ id: 3, name: text }]),
    policy.focusWorkspace({ id: 2, name: '2' }, 0, text, 'special:' + text),
    policy.focusWorkspace({ id: -98, name: text }, 0, 'eDP-1', ''),
    policy.toggleOverlay('special:' + text, text),
    policy.focusMonitor(text),
    policy.restoreWindow('0xabc', 4, 'special:' + text),
    policy.focusWindow('0xabc', 'special:' + text),
    policy.windowRule('kumiko-keep-2-1', text, 2, false),
    policy.reserveCall(4, [text, 'Spotify'])];
  for (const out of built) {
    assert.ok(out.length > 0, 'built: ' + text);
    assert.ok(!out.includes('/'), 'no "/" reaches hyprctl: ' + out);
  }
}
// The one way out: refuses a "/" (a builder that forgot luaQuote), only
// eval/repl/dispatch, and pads a request that would be k * 1023 bytes.
assert.deepEqual(clean(policy.hyprctl('eval', 'kumiko = 1')), ['hyprctl', 'eval', 'kumiko = 1']);
assert.deepEqual(clean(policy.hyprctl('eval', 'x = "a/--batch"')), [], 'a "/" never goes out');
assert.deepEqual(clean(policy.hyprctl('keyword', 'x')), []);
assert.deepEqual(clean(policy.hyprctl('eval', '')), []);
const requestBytes = argv => Buffer.byteLength('/' + argv[1] + ' ' + argv[2]);
for (const verb of ['eval', 'repl', 'dispatch']) {
  for (const target of [1023, 2046, 3069]) {
    for (const delta of [-1, 0, 1]) {
      const filler = 'x'.repeat(target + delta - Buffer.byteLength('/' + verb + ' '));
      const argv = policy.hyprctl(verb, filler);
      assert.notEqual(requestBytes(argv) % 1023, 0, verb + ' ' + (target + delta));
      if (delta !== 0) assert.equal(argv[2], filler, 'only a boundary length is padded');
    }
  }
}
// Bytes, not characters: a name in Chinese or an emoji counts as UTF-8.
for (const ch of ['研', '🦉', 'é']) {
  for (let n = 1; n < 400; n++) {
    const argv = policy.hyprctl('dispatch', 'x' + ch.repeat(n));
    assert.notEqual(requestBytes(argv) % 1023, 0, ch + ' x' + n);
  }
}

// --- bin/kumiko-layout (R22, mutant M27): its whitelist is the only guard
// before the mode goes into Lua. Every command it runs is a logging
// stand-in, and HOME and the state folder are scratch: nothing here reaches
// the desktop.
{
  const os = require('node:os');
  const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'kumiko-layout-test.'));
  const bin = path.join(tmp, 'bin'), log = path.join(tmp, 'calls.log');
  fs.mkdirSync(bin);
  const stub = (name, body) => { fs.writeFileSync(path.join(bin, name), '#!/bin/sh\necho "' + name + ' $*" >> "' + log + '"\n' + (body || '') + '\nexit 0\n'); fs.chmodSync(path.join(bin, name), 0o755); };
  stub('hyprctl', '[ "$1" = eval ] && echo "${STUB_EVAL:-ok}"\n[ "$1" = plugin ] && echo "${STUB_PLUGINS:-[]}"');
  stub('omarchy-shell'); stub('omarchy-restart-hyprctl');
  stub('omarchy-hyprland-reload-guard', 'exit 1');  // not paused (never the real one's state)
  stub('omarchy-hyprland-workspace-layout-default', 'echo dwindle');
  const env = { PATH: bin + ':/usr/bin:/bin', HOME: tmp, XDG_STATE_HOME: path.join(tmp, 'state') };
  const layout = (...args) => { try { execFileSync(path.join(SRC, 'bin/kumiko-layout'), args, { env, stdio: 'pipe' }); return 0; } catch (e) { return e.status; } };
  const calls = () => (fs.existsSync(log) ? fs.readFileSync(log, 'utf8') : '');
  for (const [ws, mode] of [['3', 'x" }) os.execute("id") --'], ['3', 'lua:kumiko-grid; x'], ['3', ''], ['3', 'master '], ['1;2', 'master'], ['0', 'master'], ['-1', 'master'], ['', 'master']]) {
    fs.rmSync(log, { force: true });
    assert.equal(layout(ws, mode), 2, 'refused: ' + JSON.stringify([ws, mode]));
    assert.equal(calls(), '', 'and nothing ran: ' + JSON.stringify([ws, mode]));
  }
  fs.rmSync(log, { force: true });
  assert.equal(layout('3', 'master'), 0);
  assert.ok(calls().includes('hyprctl eval o.workspace_mode({ workspace = "3", mode = "master" })'), calls());
  assert.ok(calls().includes('omarchy-shell -q omarchy.workspaces refresh') && calls().includes('omarchy-shell -q omarchy.dock refresh'),
    'the bar and the dock are told, as Omarchy\'s toggle tells them');
  const file = path.join(tmp, 'state/omarchy/workspace-layouts/3.lua');
  assert.equal(fs.readFileSync(file, 'utf8'), 'o.workspace_mode({ workspace = "3", mode = "master" })\n', 'Omarchy\'s mode file, as its toggle writes it');
  assert.equal(layout('3', 'dwindle'), 0);
  assert.equal(fs.existsSync(file), false, 'the default layout: no file (it follows the default)');
  // Hyprland refusing it (fit review 2, B1): no mode file, a failure.
  env.STUB_EVAL = 'error: something';
  assert.equal(layout('4', 'master'), 1, 'refused: exit 1');
  assert.equal(fs.existsSync(path.join(tmp, 'state/omarchy/workspace-layouts/4.lua')), false, 'and nothing saved');
  delete env.STUB_EVAL;
  // The first float loads Omarchy's title bars if they aren't (B2), as its toggle does.
  fs.rmSync(log, { force: true });
  assert.equal(layout('5', 'floating'), 0);
  assert.ok(calls().includes('omarchy-restart-hyprctl'), 'no hyprbars: Omarchy reloads to load them');
  fs.rmSync(log, { force: true });
  // Omarchy's reload guard paused: no reload, even on a first float.
  fs.writeFileSync(path.join(bin, 'omarchy-hyprland-reload-guard'), '#!/bin/sh\n[ "$1" = paused ]\n'); fs.chmodSync(path.join(bin, 'omarchy-hyprland-reload-guard'), 0o755);
  fs.rmSync(log, { force: true });
  assert.equal(layout('7', 'floating'), 0);
  assert.ok(!calls().includes('omarchy-restart-hyprctl'), 'reloads paused: no reload');
  stub('omarchy-hyprland-reload-guard', 'exit 1');
  fs.rmSync(log, { force: true });
  env.STUB_PLUGINS = '[{"name": "hyprbars"}]';
  assert.equal(layout('6', 'floating'), 0);
  assert.ok(!calls().includes('omarchy-restart-hyprctl'), 'hyprbars there: nothing more');
  delete env.STUB_PLUGINS;
  fs.rmSync(tmp, { recursive: true, force: true });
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
