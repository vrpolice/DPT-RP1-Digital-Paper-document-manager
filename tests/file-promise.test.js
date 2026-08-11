const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const root = path.join(__dirname, '..');

test('native File Promise source downloads directly to the Finder URL', () => {
  const source = fs.readFileSync(path.join(root, 'native', 'file-promise.mm'), 'utf8');
  assert.match(source, /NSFilePromiseProvider/);
  assert.match(source, /writePromiseToURL/);
  assert.match(source, /@"download", self\.remotePath, destination\.path/);
  assert.match(source, /removeItemAtURL:destination/);
  assert.match(source, /DISPATCH_QUEUE_SERIAL/);
});

test('macOS build bundles the native File Promise module outside app.asar', () => {
  const script = fs.readFileSync(path.join(root, 'build-local-mac.sh'), 'utf8');
  assert.match(script, /Resources\/native\/file-promise\.node/);
  assert.match(script, /build-file-promise\.sh/);
});
