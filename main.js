const { app, BrowserWindow, dialog, ipcMain, shell } = require('electron');
const fs = require('node:fs');
const { spawn } = require('node:child_process');
const path = require('node:path');
const { loadConfig, saveConfig } = require('./lib/config');
const { deleteDocument, discover, normalize, renameFolder, run, snapshot } = require('./lib/dpt');
const { protectCredentials } = require('./lib/credentials');
const { initialSnapshot } = require('./lib/connect');
const { validateUploadPaths } = require('./lib/transfers');
const { filePromiseAddonPath } = require('./lib/runtime-paths');

let window;
let pairingProcess;
let filePromiseAddon;

function getFilePromiseAddon() {
  if (!filePromiseAddon) {
    const addonPath = filePromiseAddonPath(process.resourcesPath, __dirname);
    filePromiseAddon = require(addonPath);
  }
  return filePromiseAddon;
}

function pairingError(output, fallback) {
  if (/Failed\s*$/m.test(output)) return '未发现电子纸。请重新开启设备 Wi-Fi 后重试；公司网络也可能屏蔽 Bonjour/mDNS。';
  if (/403|Bad parameters|HMAC|doesn.t match/i.test(output)) return '配对码无效或已过期，请重新开始配对。';
  return fallback;
}

function createWindow() {
  window = new BrowserWindow({
    width: 1280, height: 780, minWidth: 900, minHeight: 580,
    title: 'Digital Paper Manager',
    backgroundColor: '#ffffff',
    titleBarStyle: 'hiddenInset',
    trafficLightPosition: { x: 17, y: 17 },
    webPreferences: { preload: path.join(__dirname, 'preload.js'), contextIsolation: true, sandbox: true }
  });
  window.loadFile(path.join(__dirname, 'renderer', 'index.html'));

}

app.whenReady().then(createWindow);
app.on('window-all-closed', () => { if (process.platform !== 'darwin') app.quit(); });
app.on('activate', () => { if (BrowserWindow.getAllWindows().length === 0) createWindow(); });

ipcMain.handle('config:get', () => loadConfig());
ipcMain.handle('config:save', (_event, config) => saveConfig(config));
ipcMain.handle('device:discover', async () => {
  const config = loadConfig();
  const device = await discover(config);
  saveConfig({ ...config, ...device });
  return device;
});
ipcMain.handle('pairing:start', (_event, options) => {
  if (pairingProcess) throw new Error('已有配对任务正在进行。');
  const config = loadConfig();
  const target = options.address?.trim() ? ['--addr', options.address.trim()] : (options.serial?.trim() ? ['--serial', options.serial.trim()] : []);
  if (!fs.existsSync(config.executable)) throw new Error('未找到 dptrp1 命令。请先安装 dpt-rp1-py，并在“设置”中填写 dptrp1 的完整路径。');
  const protection = protectCredentials([config.clientId, config.key]);
  const args = [...target, '--client-id', config.clientId, '--key', config.key, 'register'];
  return new Promise((resolve, reject) => {
    let output = '';
    let pinRequested = false;
    const child = spawn(config.executable, args, { stdio: ['pipe', 'pipe', 'pipe'] });
    pairingProcess = child;
    const consume = data => {
      const text = data.toString(); output += text;
      if (!pinRequested && /Please enter the PIN/i.test(output)) {
        pinRequested = true;
        window.webContents.send('pairing:pin-requested');
      }
    };
    child.stdout.on('data', consume);
    child.stderr.on('data', consume);
    child.on('error', () => { pairingProcess = null; protection.restore(); reject(new Error('无法启动 dptrp1 配对程序，请检查“设置”中的命令路径。')); });
    child.on('close', code => {
      pairingProcess = null;
      if (code !== 0) {
        protection.restore();
        return reject(new Error(pairingError(output, '配对失败，原有凭据已恢复。请确认设备地址和配对码后重试。')));
      }
      if (!fs.existsSync(config.clientId) || !fs.existsSync(config.key)) {
        protection.restore();
        return reject(new Error('配对未生成完整凭据，原有凭据已恢复。请重试。'));
      }
      const discovered = output.match(/Found digital paper at\s+([^\s]+)/i)?.[1];
      const next = saveConfig({ ...config, address: options.address?.trim() || discovered || '', serial: options.serial?.trim() || '' });
      resolve(next);
    });
  });
});
ipcMain.handle('pairing:submit-pin', (_event, pin) => {
  if (!pairingProcess) throw new Error('当前没有等待配对码的任务。');
  pairingProcess.stdin.write(`${String(pin).trim()}\n`);
  return true;
});
ipcMain.handle('pairing:cancel', () => {
  if (pairingProcess) pairingProcess.kill('SIGTERM');
  pairingProcess = null;
  return true;
});
ipcMain.handle('library:snapshot', () => snapshot(loadConfig()));
ipcMain.handle('library:initial-snapshot', () => initialSnapshot(loadConfig(), { discover, saveConfig, snapshot }));
ipcMain.handle('folder:create', async (_event, remotePath) => run(loadConfig(), ['new-folder', normalize(remotePath)]));
ipcMain.handle('folder:rename', async (_event, remotePath, newName) => renameFolder(loadConfig(), remotePath, newName));
ipcMain.handle('folder:delete', async (_event, remotePath) => run(loadConfig(), ['--yes', 'delete-folder', normalize(remotePath)]));
ipcMain.handle('document:delete', async (_event, remotePath) => deleteDocument(loadConfig(), remotePath));

ipcMain.handle('document:upload', async (_event, remoteFolder) => {
  const result = await dialog.showOpenDialog(window, { properties: ['openFile', 'multiSelections'], filters: [{ name: 'PDF 文档', extensions: ['pdf'] }] });
  if (result.canceled) return { canceled: true };
  const config = loadConfig();
  for (const localPath of result.filePaths) {
    await run(config, ['upload', localPath, `${normalize(remoteFolder)}/${path.basename(localPath)}`], 300000);
  }
  return { canceled: false, count: result.filePaths.length };
});

ipcMain.handle('document:upload-files', async (_event, remoteFolder, paths) => {
  const files = validateUploadPaths(paths);
  const config = loadConfig();
  for (const localPath of files) {
    await run(config, ['upload', localPath, `${normalize(remoteFolder)}/${path.basename(localPath)}`], 300000);
  }
  return { count: files.length };
});

ipcMain.handle('document:download', async (_event, document) => {
  const result = await dialog.showSaveDialog(window, { defaultPath: document.name, filters: [{ name: 'PDF 文档', extensions: ['pdf'] }] });
  if (result.canceled || !result.filePath) return { canceled: true };
  await run(loadConfig(), ['download', normalize(document.path), result.filePath], 300000);
  shell.showItemInFolder(result.filePath);
  return { canceled: false, path: result.filePath };
});

ipcMain.on('document:start-file-promise', (event, document) => {
  try {
    if (!document || !/\.pdf$/i.test(document.name || '') || !/\.pdf$/i.test(document.path || '')) throw new Error('仅支持将 PDF 文档拖到 Finder。');
    const config = loadConfig();
    if (!fs.existsSync(config.executable)) throw new Error('未找到 dptrp1 命令。');
    if (!fs.existsSync(config.clientId) || !fs.existsSync(config.key)) throw new Error('缺少设备凭据。');
    const browserWindow = BrowserWindow.fromWebContents(event.sender);
    if (!browserWindow) throw new Error('无法访问应用窗口。');
    getFilePromiseAddon().startFilePromise(browserWindow.getNativeWindowHandle(), {
      fileName: path.basename(document.name),
      executable: config.executable,
      address: config.address || '',
      serial: config.serial || '',
      clientId: config.clientId,
      key: config.key,
      remotePath: normalize(document.path)
    });
  } catch (error) {
    event.sender.send('file-promise:error', error.message || '无法开始拖拽下载。');
  }
});
