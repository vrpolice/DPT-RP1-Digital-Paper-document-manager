const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const { DragCache } = require('../lib/drag-cache');
const { validateUploadPaths } = require('../lib/transfers');

test('drag cache uses private permissions and removes prepared files', () => {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'dpt-drag-cache-'));
  const cache = new DragCache(path.join(root, 'cache'), { uuid: () => 'safe-token' });
  cache.initialize();
  const item = cache.create('Example.pdf');
  fs.writeFileSync(item.filePath, 'test-pdf');
  cache.markReady(item.token);
  assert.equal(fs.statSync(item.directory).mode & 0o777, 0o700);
  assert.equal(fs.statSync(item.filePath).mode & 0o777, 0o600);
  cache.cleanupAll();
  assert.equal(fs.existsSync(item.filePath), false);
  fs.rmSync(root, { recursive: true, force: true });
});

test('startup removes stale drag cache directories', () => {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'dpt-stale-cache-'));
  const stale = path.join(root, 'stale-token');
  fs.mkdirSync(stale);
  fs.utimesSync(stale, new Date(0), new Date(0));
  const cache = new DragCache(root, { now: () => 2 * 60 * 60 * 1000 });
  cache.initialize(60 * 60 * 1000);
  assert.equal(fs.existsSync(stale), false);
  cache.cleanupAll();
});

test('prepared drag files are removed after the cleanup delay', async () => {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'dpt-delayed-cache-'));
  const cache = new DragCache(path.join(root, 'cache'), { uuid: () => 'delayed-token' });
  cache.initialize();
  const item = cache.create('Example.pdf');
  fs.writeFileSync(item.filePath, 'test-pdf');
  cache.markReady(item.token);
  cache.scheduleCleanup(item.token, 1);
  await new Promise(resolve => setTimeout(resolve, 20));
  assert.equal(fs.existsSync(item.filePath), false);
  cache.cleanupAll();
  fs.rmSync(root, { recursive: true, force: true });
});

test('dropped uploads accept only existing local PDF files', () => {
  const root = fs.mkdtempSync(path.join(os.tmpdir(), 'dpt-drop-'));
  const pdf = path.join(root, 'Example.pdf');
  const text = path.join(root, 'Example.txt');
  fs.writeFileSync(pdf, 'pdf');
  fs.writeFileSync(text, 'text');
  assert.deepEqual(validateUploadPaths([pdf]), [pdf]);
  assert.throws(() => validateUploadPaths([text]), /PDF/);
  fs.rmSync(root, { recursive: true, force: true });
});
