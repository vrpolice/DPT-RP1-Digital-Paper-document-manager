const test = require('node:test');
const assert = require('node:assert/strict');
const fs = require('node:fs');
const path = require('node:path');

const root = path.join(__dirname, '..');
const read = file => fs.readFileSync(path.join(root, file), 'utf8');

test('folder rename is wired through the isolated renderer bridge', () => {
  assert.match(read('preload.js'), /renameFolder: \(path, newName\) => ipcRenderer\.invoke\('folder:rename'/);
  assert.match(read('main.js'), /ipcMain\.handle\('folder:rename'/);
});

test('folder context menu offers rename without root-folder mutation', () => {
  assert.match(read('renderer/index.html'), /id="folder-menu"/);
  assert.match(read('renderer/renderer.js'), /oncontextmenu=event=>showFolderMenu\(event,path\)/);
  assert.match(read('renderer/renderer.js'), /folder==='Document'/);
});

test('bundled CLI renames folders by entry id', () => {
  const source = read('scripts/dptrp1-entry.py');
  assert.match(source, /cli\.commands\["rename-folder"\]/);
  assert.match(source, /f'\/folders\/\{folder\["entry_id"\]\}'/);
  assert.match(source, /"folder_name": os\.path\.basename\(new_path\)/);
  assert.match(source, /device\._resolve_object_by_path\(parent_path\)/);
});
