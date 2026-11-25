// Guardrails over the QML source.
// Qt 6.12 adds a QtQuick `Color` type: a bare `Color.x` can resolve to it
// instead of Omarchy's Commons.Color, come back undefined, and draw black.
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');
const files = fs.readdirSync(__dirname).filter(f => f.endsWith('.qml'));
assert.ok(files.length > 0);
for (const file of files) {
  fs.readFileSync(path.join(__dirname, file), 'utf8').split('\n').forEach((line, i) => {
    const code = line.replace(/\/\/.*$/, '');
    assert.ok(!/(^|[^.\w])Color\.[a-z]/.test(code), `${file}:${i + 1}: bare Color. (use Commons.Color)`);
    assert.ok(!/\bpython3?\b/.test(code), `${file}:${i + 1}: no Python (phase A2)`);
  });
}
console.log('Static QML checks passed (' + files.length + ' files)');
