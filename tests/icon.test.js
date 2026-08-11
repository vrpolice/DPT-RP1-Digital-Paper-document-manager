const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const root = path.join(__dirname, '..');

test('project includes a PNG icon master and a valid ICNS container', () => {
  const png = fs.readFileSync(path.join(root, 'assets', 'app-icon.png'));
  const icns = fs.readFileSync(path.join(root, 'assets', 'app-icon.icns'));
  assert.deepEqual([...png.subarray(0, 8)], [137, 80, 78, 71, 13, 10, 26, 10]);
  assert.equal(icns.subarray(0, 4).toString('ascii'), 'icns');
});

test('macOS build installs and selects the custom icon', () => {
  const script = fs.readFileSync(path.join(root, 'build-local-mac.sh'), 'utf8');
  assert.match(script, /cp \"\$ROOT\/assets\/app-icon\.icns\" \"\$OUT\/Contents\/Resources\/app-icon\.icns\"/);
  assert.match(script, /Set :CFBundleIconFile app-icon\.icns/);
});
