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

console.log('Rig stop selection tests passed');
