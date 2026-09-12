const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { defaultConfig, loadConfig, parseConfig } = require('../lib/config');
const { cleanOutput, deleteDocument, devicePaths, discoveredDevice, folderRenameTarget, friendlyError, normalize, renameFolder } = require('../lib/dpt');
const { protectCredentials } = require('../lib/credentials');

test('parses shell-style dptrp1 config', () => {
  const cfg = parseConfig('DPT_ADDR="192.0.2.10"\nDPT_SERIAL="5000000"\nCLIENT_ID="/tmp/example-id"\nKEY="/tmp/example-key"\nDPTRP1_BIN="/opt/example/dptrp1"\n');
  assert.equal(cfg.address, '192.0.2.10');
  assert.equal(cfg.serial, '5000000');
  assert.equal(cfg.clientId, '/tmp/example-id');
});

test('empty or missing config has safe first-run defaults', () => {
  const cfg = parseConfig('');
  assert.equal(cfg.address, '');
  assert.equal(cfg.serial, '');
  assert.deepEqual(cfg, defaultConfig());
  assert.deepEqual(loadConfig(path.join(os.tmpdir(), 'definitely-missing-dptrp1-config')), defaultConfig());
});

test('normalizes remote paths', () => {
  assert.equal(normalize('/Books/Test/'), 'Document/Books/Test');
  assert.equal(normalize('Document/Books'), 'Document/Books');
  assert.equal(normalize(''), '');
});

test('validates folder rename targets', () => {
  assert.equal(folderRenameTarget('/Books', ' Research '), 'Document/Research');
  assert.throws(() => folderRenameTarget('Document', 'Archive'), /根文件夹不能重命名/);
  assert.throws(() => folderRenameTarget('Document/Books', '../Archive'), /不能包含斜杠/);
  assert.throws(() => folderRenameTarget('Document/Books', ''), /不能为空/);
});

test('renames a folder and verifies the refreshed device list', async () => {
  const calls = [];
  let listings = 0;
  const execute = async (_config, args) => {
    calls.push(args);
    if (args[0] !== 'list-folders') return '';
    listings += 1;
    return listings === 1 ? 'Document/Books/' : 'Document/Research/';
  };
  assert.equal(await renameFolder({}, 'Document/Books', 'Research', execute), 'Document/Research');
  assert.deepEqual(calls, [
    ['list-folders'],
    ['rename-folder', 'Document/Books', 'Document/Research'],
    ['list-folders']
  ]);
});

test('does not rename a folder over an existing sibling', async () => {
  const execute = async () => 'Document/Books/\nDocument/Research/';
  await assert.rejects(renameFolder({}, 'Document/Books', 'Research', execute), /已存在同名文件夹/);
});

test('parses safe auto-discovery output', () => {
  assert.deepEqual(discoveredDevice('Found Digital Paper with serial number 5000000\nFound digital paper at 192.0.2.10'), {
    address: '192.0.2.10', serial: '5000000'
  });
});

test('filters Python warnings and accepts only device paths', () => {
  const text = '/site-packages/httpsig/__init__.py: warning\nDocument/Book\nDocument/Book/a.pdf\nUserWarning: ignored';
  assert.deepEqual(devicePaths(cleanOutput(text)), ['Document/Book', 'Document/Book/a.pdf']);
});

test('distinguishes PDF documents from folders and other files', () => {
  const paths = devicePaths('Document/Books\nDocument/Books/a.pdf\nDocument/Books/notes.txt');
  assert.deepEqual(paths.filter(item => /\.pdf$/i.test(item)), ['Document/Books/a.pdf']);
});

test('verifies that a requested document was actually deleted', async () => {
  const calls = [];
  const execute = async (_config, args) => {
    calls.push(args);
    return args[0] === 'list-documents' ? 'Document/Books/stubborn.pdf' : '';
  };
  await assert.rejects(
    deleteDocument({}, 'Document/Books/stubborn.pdf', execute),
    /设备未能删除所选文档/
  );
  assert.deepEqual(calls, [
    ['--yes', 'delete', 'Document/Books/stubborn.pdf'],
    ['list-documents']
  ]);
});

test('accepts a deletion only after the document disappears', async () => {
  const execute = async (_config, args) => args[0] === 'list-documents' ? 'Document/Books/other.pdf' : '';
  await deleteDocument({}, 'Document/Books/deleted.pdf', execute);
});

test('missing credentials have a pairing-oriented Chinese message', () => {
  const error = friendlyError('403 authentication failed', 'internal failure');
  assert.match(error.message, /认证失败.*配对新设备/);
  assert.doesNotMatch(error.message, /Traceback|internal failure/);
});

test('pairing failure restores old credentials and removes partial new ones', () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'dpt-credentials-'));
  const existing = path.join(dir, 'deviceid.dat');
  const missing = path.join(dir, 'privatekey.dat');
  fs.writeFileSync(existing, 'old-safe-value');
  const protection = protectCredentials([existing, missing], 'test');
  fs.writeFileSync(existing, 'new-partial-value');
  fs.writeFileSync(missing, 'new-partial-key');
  protection.restore();
  assert.equal(fs.readFileSync(existing, 'utf8'), 'old-safe-value');
  assert.equal(fs.existsSync(missing), false);
  fs.rmSync(dir, { recursive: true });
});

test('resource paths are based on the application directory, not cwd', () => {
  const source = fs.readFileSync(path.join(__dirname, '..', 'main.js'), 'utf8');
  assert.match(source, /path\.join\(__dirname, 'renderer', 'index\.html'\)/);
  assert.doesNotMatch(source, /process\.cwd\(\)/);
});

test('packaged first run selects the bundled dptrp1 executable', () => {
  const resources = path.join(os.tmpdir(), 'Example.app', 'Contents', 'Resources');
  const cfg = defaultConfig('/tmp/example-home', resources);
  assert.equal(cfg.executable, path.join(resources, 'dptrp1', 'dptrp1'));
});

test('installed app prefers its bundled CLI over a saved external CLI', () => {
  const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'dpt-packaged-config-'));
  const resources = path.join(dir, 'Example.app', 'Contents', 'Resources');
  const executable = path.join(resources, 'dptrp1', 'dptrp1');
  const config = path.join(dir, 'config');
  fs.mkdirSync(path.dirname(executable), { recursive: true });
  fs.writeFileSync(executable, 'bundled');
  fs.writeFileSync(config, 'DPTRP1_BIN="/opt/old/dptrp1"\n');
  const descriptor = Object.getOwnPropertyDescriptor(process, 'resourcesPath');
  Object.defineProperty(process, 'resourcesPath', { configurable: true, value: resources });
  try {
    assert.equal(loadConfig(config).executable, executable);
  } finally {
    if (descriptor) Object.defineProperty(process, 'resourcesPath', descriptor);
    else delete process.resourcesPath;
    fs.rmSync(dir, { recursive: true });
  }
});
