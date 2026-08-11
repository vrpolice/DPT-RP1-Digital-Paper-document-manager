const test = require('node:test');
const assert = require('node:assert/strict');
const path = require('node:path');
const { filePromiseAddonPath } = require('../lib/runtime-paths');

test('packaged app selects the native module in Resources without relying on app.isPackaged', () => {
  const resources = path.join('/Applications', 'Digital Paper Manager.app', 'Contents', 'Resources');
  const expected = path.join(resources, 'native', 'file-promise.node');
  assert.equal(filePromiseAddonPath(resources, path.join(resources, 'app.asar'), candidate => candidate === expected), expected);
});

test('development mode falls back to the local native build', () => {
  assert.equal(
    filePromiseAddonPath('/tmp/resources', '/project', () => false),
    path.join('/project', '.native-build', 'file-promise.node')
  );
});
