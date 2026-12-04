// media/make/rig.sh's stop must end only the rig's own processes. It used to
// pick the nested shell by Wayland display. That only worked because the
// nested Hyprland shares the desktop's runtime folder and so takes another
// name; given a fresh runtime folder it takes wayland-1, the desktop's name
// too, and Tracery's copy of this rig ended the real desktop's shell that
// way. Stand-in processes (sleep, one copy renamed quickshell) run with the
// rig's scratch HOME, or with the real HOME and the desktop's display;
// `rig.sh pids` lists what stop would end, and ends nothing. Needs no
// Hyprland.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { spawn, execFileSync } = require('node:child_process');

const RIG = path.join(__dirname, '..', 'media', 'make', 'rig.sh');
const pids = (state) => execFileSync('bash', [RIG, 'pids'], {
  encoding: 'utf8', env: { ...process.env, RIG_STATE: state },
});

// The rig never started: nothing listed.
{
  const state = fs.mkdtempSync(path.join(os.tmpdir(), 'kumiko-rig-'));
  try {
    assert.equal(pids(state), '', 'a rig never started lists nothing');
  } finally {
    fs.rmSync(state, { recursive: true, force: true });
  }
}

// The rig running beside the desktop.
{
  const state = fs.mkdtempSync(path.join(os.tmpdir(), 'kumiko-rig-'));
  const home = path.join(state, 'home');
  fs.mkdirSync(home);
  // The env file the nested Hyprland leaves, with the desktop's display name
  // (as it gets with a fresh runtime folder).
  fs.writeFileSync(path.join(state, 'env'),
    `export WAYLAND_DISPLAY=wayland-1 NESTED_HOME=${home}\nNESTED_PID=1\n`);
  const fakeShell = path.join(state, 'quickshell');
  fs.copyFileSync(execFileSync('sh', ['-c', 'command -v sleep'], { encoding: 'utf8' }).trim(), fakeShell);
  fs.chmodSync(fakeShell, 0o755);
  const kids = [];
  const run = (cmd, env) => {
    const child = spawn(cmd, ['30'], { env: { ...process.env, ...env }, stdio: 'ignore' });
    kids.push(child);
    return child.pid;
  };
  try {
    const rigShell = run(fakeShell, { HOME: home, WAYLAND_DISPLAY: 'wayland-1' });
    const deskShell = run(fakeShell, { HOME: os.homedir(), WAYLAND_DISPLAY: 'wayland-1' });
    const rigOther = run('sleep', { HOME: home });
    const deskOther = run('sleep', { HOME: os.homedir(), WAYLAND_DISPLAY: 'wayland-1' });
    // Wait until each stand-in has exec'd, so its environment is its own.
    const deadline = Date.now() + 5000;
    const pending = () => kids.some((c) => {
      try { return fs.readFileSync(`/proc/${c.pid}/comm`, 'utf8').trim() === 'node'; } catch { return true; }
    });
    while (Date.now() < deadline && pending()) execFileSync('sleep', ['0.05']);
    assert.ok(!pending(), 'the stand-ins started');

    const out = pids(state).split('\n');
    const shells = out.filter((l) => l.startsWith('shell ')).map((l) => Number(l.slice(6)));
    const any = out.filter((l) => l.startsWith('any ')).map((l) => Number(l.slice(4)));
    assert.deepEqual(shells, [rigShell], "only the rig's shell is taken for the nested shell");
    assert.ok(any.includes(rigShell) && any.includes(rigOther), "the rig's leftovers are listed");
    assert.ok(!any.includes(deskShell) && !any.includes(deskOther), 'nothing with the real HOME is listed');
    // And never the real desktop's shell.
    let desktop = [];
    try {
      desktop = execFileSync('pgrep', ['-x', 'quickshell'], { encoding: 'utf8' }).split('\n').filter(Boolean).map(Number);
    } catch { /* no shell running */ }
    for (const pid of desktop.filter((p) => !kids.some((c) => c.pid === p))) {
      assert.ok(!shells.includes(pid) && !any.includes(pid), `the desktop's quickshell ${pid} is never listed`);
    }
  } finally {
    for (const child of kids) child.kill('SIGKILL');
    fs.rmSync(state, { recursive: true, force: true });
  }
}

// The pkill and killall Omarchy's shell gets inside the rig (media/make/bin):
// they signal only processes with the rig's scratch HOME. Its clipboard
// plugin's real `pkill -f "wl-paste .*--watch ..."` killed the real
// desktop's clipboard watchers at every rig start. The stand-in processes
// here carry a pattern and a name only this test uses, so even a broken
// stand-in can't reach a real process.
{
  const BIN = path.join(__dirname, '..', 'media', 'make', 'bin');
  const state = fs.mkdtempSync(path.join(os.tmpdir(), 'kumiko-rig-'));
  const home = path.join(state, 'home');
  fs.mkdirSync(home);
  const tag = path.basename(state);
  const watchArgv0 = `wl-paste --type text --watch /${tag}/shell/plugins/clipboard/capture.sh text`;
  const watchPattern = `wl-paste .*--watch .*/${tag}/shell/plugins/clipboard/capture\\.sh`;
  const named = path.join(state, 'kumiko-ttfx');
  fs.copyFileSync(execFileSync('sh', ['-c', 'command -v sleep'], { encoding: 'utf8' }).trim(), named);
  fs.chmodSync(named, 0o755);
  const kids = [];
  const watcher = (h) => {
    const c = spawn('bash', ['-c', `exec -a "${watchArgv0}" sleep 30`], { env: { ...process.env, HOME: h }, stdio: 'ignore' });
    kids.push(c); return c.pid;
  };
  const sleeper = (h) => {
    const c = spawn(named, ['30'], { env: { ...process.env, HOME: h }, stdio: 'ignore' });
    kids.push(c); return c.pid;
  };
  // Alive = in /proc and not a zombie (nothing reaps them while this runs).
  const alive = (pid) => {
    try { return fs.readFileSync(`/proc/${pid}/stat`, 'utf8').replace(/^.*\) /, '')[0] !== 'Z'; } catch { return false; }
  };
  const settledDead = (pid) => {
    const end = Date.now() + 3000;
    while (Date.now() < end && alive(pid)) execFileSync('sleep', ['0.05']);
    return !alive(pid);
  };
  const execed = () => {
    const end = Date.now() + 5000;
    const pending = () => kids.some((c) => {
      try { return !/^(sleep|kumiko-ttfx)$/.test(fs.readFileSync(`/proc/${c.pid}/comm`, 'utf8').trim()); } catch { return false; }
    });
    while (Date.now() < end && pending()) execFileSync('sleep', ['0.05']);
  };
  const standin = (name, args, env) => {
    try { execFileSync(path.join(BIN, name), args, { env: { ...process.env, ...env }, stdio: 'pipe' }); return 0; } catch (e) { return e.status; }
  };
  try {
    const rigWatch = watcher(home), realWatch = watcher(os.homedir());
    const rigNamed = sleeper(home), realNamed = sleeper(os.homedir());
    const spare = watcher(home);
    execed();
    assert.ok([rigWatch, realWatch, rigNamed, realNamed, spare].every(alive), 'the stand-in processes started');

    // No KUMIKO_RIG_HOME: nothing is signalled.
    assert.equal(standin('pkill', ['-f', watchPattern], { KUMIKO_RIG_HOME: '' }), 1, 'pkill without the rig HOME signals nothing');
    assert.ok(alive(rigWatch) && alive(realWatch) && alive(spare), 'nothing was signalled without the rig HOME');

    // The clipboard plugin's call, with this test's own path.
    assert.equal(standin('pkill', ['-f', watchPattern], { KUMIKO_RIG_HOME: home }), 0, 'pkill -f reports what it signalled');
    assert.ok(settledDead(rigWatch) && settledDead(spare), "the rig's watchers are stopped");
    assert.ok(alive(realWatch), 'a watcher outside the rig (the real HOME) is left alone');
    assert.match(fs.readFileSync(path.join(home, 'pkill.log'), 'utf8'), /signalled 2, left 1 outside the rig/, 'each call is logged');

    // killall by exact name, with a signal option.
    assert.equal(standin('killall', ['-q', '-s', 'TERM', 'kumiko-ttfx'], { KUMIKO_RIG_HOME: home }), 0, 'killall signals the rig one');
    assert.ok(settledDead(rigNamed), "killall stops the rig's process");
    assert.ok(alive(realNamed), 'killall leaves the same name outside the rig alone');
    assert.equal(standin('killall', ['--user', 'x', 'kumiko-ttfx'], { KUMIKO_RIG_HOME: home }), 1, 'an unknown killall option is refused');
    assert.ok(alive(realNamed), 'a refused killall signals nothing');
  } finally {
    for (const c of kids) c.kill('SIGKILL');
    fs.rmSync(state, { recursive: true, force: true });
  }
}

console.log('Rig stop selection and pkill stand-in tests passed');
