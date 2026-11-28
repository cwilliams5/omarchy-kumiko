// Guardrails over the QML source.
// Qt 6.12 adds a QtQuick `Color` type: a bare `Color.x` can resolve to it
// instead of Omarchy's Commons.Color, come back undefined, and draw black.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
// The plugin's code lives in src/ (the repo root is the plugin's folder).
const SRC = path.join(__dirname, '..', 'src');
const files = fs.readdirSync(SRC).filter(f => f.endsWith('.qml'));
assert.ok(files.length > 0);
for (const file of files) {
  fs.readFileSync(path.join(SRC, file), 'utf8').split('\n').forEach((line, i) => {
    const code = line.replace(/\/\/.*$/, '');
    assert.ok(!/(^|[^.\w])Color\.[a-z]/.test(code), `${file}:${i + 1}: bare Color. (use Commons.Color)`);
    assert.ok(!/\bpython3?\b/.test(code), `${file}:${i + 1}: no Python (phase A2)`);
    // R7: no native text input (Qt 6.12 fills them from the clipboard by
    // itself; the marketplace reviewer blocks them). Omarchy's NumberField is
    // an editable SpinBox with a TextInput inside.
    assert.ok(!/\b(TextField|TextInput|TextEdit|TextArea|NumberField|SpinBox)\s*\{/.test(code), `${file}:${i + 1}: a native text input (use NameField or Stepper)`);
    // R14: commands are argv, never a shell (sh, bash, dash, zsh, ksh, fish, with -c).
    assert.ok(!/["'](?:[\w./-]*\/)?(?:ba|da|z|k|fi)?sh["']\s*,\s*["']-[a-z]*c["']/.test(code), `${file}:${i + 1}: a shell with -c (commands are argv)`);
    // R1/R8: Lua reaches hyprctl only through Policy.hyprctl (no "/", padded).
    assert.ok(!/["']hyprctl["']\s*,\s*["'](eval|repl|dispatch)["']/.test(code), `${file}:${i + 1}: Lua to hyprctl not through Policy.hyprctl`);
    // Helpers go through Policy.bounded: a deadline, and killed with the plugin.
    assert.ok(!/["']timeout["']\s*,/.test(code), `${file}:${i + 1}: a helper not through Policy.bounded`);
  });
}
console.log('Static QML checks passed (' + files.length + ' files)');

// The shaders' binaries are their sources, built (shaders/README.md,
// "Provenance"): rebuilt here, they must be byte for byte the same.
{
  const qsb = '/usr/lib/qt6/bin/qsb';
  if (!fs.existsSync(qsb)) console.log('SKIP shader rebuild (no qsb)');
  else {
    const { execFileSync } = require('node:child_process');
    const os = require('node:os');
    const tmp = fs.mkdtempSync(path.join(os.tmpdir(), 'kumiko-qsb.'));
    for (const name of ['monochrome', 'tint']) {
      const out = path.join(tmp, name + '.frag.qsb');
      execFileSync(qsb, ['--glsl', '100 es,120,150', '--hlsl', '50', '--msl', '12', '-o', out, path.join(SRC, 'shaders', name + '.frag')]);
      assert.ok(fs.readFileSync(out).equals(fs.readFileSync(path.join(SRC, 'shaders', name + '.frag.qsb'))), name + '.frag.qsb is not its source, rebuilt');
    }
    fs.rmSync(tmp, { recursive: true });
    console.log('Shader binaries match their sources');
  }
}
