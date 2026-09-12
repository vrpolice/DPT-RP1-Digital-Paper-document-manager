const { execFile } = require('node:child_process');
const fs = require('node:fs');
const path = require('node:path');

function normalize(remote) {
  let value = String(remote || '').trim().replace(/^\/+|\/+$/g, '');
  if (value && value !== 'Document' && !value.startsWith('Document/')) value = `Document/${value}`;
  return value;
}

function folderRenameTarget(remotePath, newName) {
  const source = normalize(remotePath);
  const name = String(newName || '').trim();
  if (!source || source === 'Document') throw new Error('根文件夹不能重命名。');
  if (!name || name === '.' || name === '..' || /[\/\\\0]/.test(name)) throw new Error('文件夹名称不能为空，且不能包含斜杠。');
  if (name.length > 255) throw new Error('文件夹名称不能超过 255 个字符。');
  return `${path.posix.dirname(source)}/${name}`;
}

function cleanOutput(text) {
  return String(text || '').split(/\r?\n/)
    .filter(line => !line.includes('pkg_resources is deprecated') && !line.includes('site-packages/httpsig'))
    .join('\n').trim();
}

function safeDetails(text) {
  const cleaned = cleanOutput(text)
    .split(/\r?\n/)
    .filter(line => !/^Traceback \(most recent call last\):/i.test(line))
    .filter(line => !/^\s*File \".*\", line \d+/i.test(line))
    .filter(line => !/^\s*[A-Za-z]+(?:Error|Exception):/i.test(line))
    .join('\n').trim();
  return cleaned.length <= 240 && !/[{}]| at \S+ \([^)]*:\d+:\d+\)/.test(cleaned) ? cleaned : '';
}

function devicePaths(text) {
  return String(text || '').split(/\r?\n/).map(line => line.trim())
    .filter(line => line === 'Document' || line.startsWith('Document/'));
}

function commandArgs(config, args) {
  const target = config.address ? ['--addr', config.address] : (config.serial ? ['--serial', config.serial] : []);
  return [...target, '--client-id', config.clientId, '--key', config.key, ...args];
}

function friendlyError(output, fallback) {
  if (/ENOENT|not found|No such file or directory/i.test(output || fallback)) {
    return new Error('未找到 dptrp1 命令。请先安装 dpt-rp1-py，并在“设置”中填写 dptrp1 的完整路径。');
  }
  if (/Failed to resolve|NameResolutionError|getaddrinfo/i.test(output)) {
    return new Error('无法找到电子纸。请确认设备已唤醒并连接同一网络，或在“设置”中填写设备 IP。');
  }
  if (/Connection refused|Failed to connect|Max retries exceeded/i.test(output)) {
    return new Error('无法连接电子纸。请确认设备已唤醒、网络地址正确，并与 Mac 位于同一网络。');
  }
  if (/401|403|HMAC|authenticat|client.?id|private.?key/i.test(output)) {
    return new Error('设备认证失败。请检查本机凭据；如果尚未配对，请在“设置”中选择“配对新设备”。');
  }
  return new Error(safeDetails(output) || 'dptrp1 操作失败，请检查连接设置后重试。');
}

function run(config, args, timeout = 120000) {
  if (!fs.existsSync(config.executable)) return Promise.reject(new Error('未找到 dptrp1 命令。请先安装 dpt-rp1-py，并在“设置”中填写 dptrp1 的完整路径。'));
  if (!fs.existsSync(config.clientId) || !fs.existsSync(config.key)) return Promise.reject(new Error('缺少设备凭据 deviceid.dat 或 privatekey.dat。请在“设置”中选择“配对新设备”。'));
  return new Promise((resolve, reject) => {
    execFile(config.executable, commandArgs(config, args), { timeout, maxBuffer: 8 * 1024 * 1024 }, (error, stdout, stderr) => {
      const output = cleanOutput(`${stdout || ''}\n${stderr || ''}`);
      if (error) reject(friendlyError(output, error.message));
      else resolve(output);
    });
  });
}

async function snapshot(config) {
  // The DPT-RP1 authentication endpoint can drop the session cookie when two
  // clients authenticate concurrently, so keep these read-only calls serial.
  const folderText = await run(config, ['list-folders']);
  const documentText = await run(config, ['list-documents']);
  const folders = new Set(['Document']);
  devicePaths(folderText).map(normalize).forEach(item => folders.add(item));
  const documents = devicePaths(documentText).filter(item => /\.pdf$/i.test(item)).map(normalize).map(remotePath => ({
    path: remotePath,
    name: path.posix.basename(remotePath),
    folder: path.posix.dirname(remotePath)
  }));
  return { folders: [...folders].sort((a, b) => a.localeCompare(b, 'zh-CN')), documents };
}

async function deleteDocument(config, remotePath, execute = run) {
  const target = normalize(remotePath);
  await execute(config, ['--yes', 'delete', target]);
  const remaining = devicePaths(await execute(config, ['list-documents'])).map(normalize);
  if (remaining.includes(target)) {
    throw new Error('设备未能删除所选文档。它可能是上传失败后留下的损坏条目；请重启电子纸后重试。');
  }
}

async function renameFolder(config, remotePath, newName, execute = run) {
  const source = normalize(remotePath);
  const target = folderRenameTarget(source, newName);
  if (source === target) return target;
  const before = devicePaths(await execute(config, ['list-folders'])).map(normalize);
  if (!before.includes(source)) throw new Error('找不到要重命名的文件夹，请刷新后重试。');
  if (before.includes(target)) throw new Error('同一位置已存在同名文件夹。');
  await execute(config, ['rename-folder', source, target]);
  const after = devicePaths(await execute(config, ['list-folders'])).map(normalize);
  if (after.includes(source) || !after.includes(target)) throw new Error('电子纸未能重命名该文件夹，请刷新后重试。');
  return target;
}

function discoveredDevice(text) {
  return {
    address: String(text).match(/Found digital paper at\s+([^\s]+)/i)?.[1] || '',
    serial: String(text).match(/serial number\s+([^\s]+)/i)?.[1] || ''
  };
}

async function discover(config) {
  const output = await run({ ...config, address: '', serial: config.serial || '' }, ['list-folders'], 45000);
  const device = discoveredDevice(output);
  if (!device.address) throw new Error('未发现电子纸。请重新开启设备 Wi-Fi 后重试。');
  return device;
}

module.exports = { cleanOutput, deleteDocument, devicePaths, discover, discoveredDevice, folderRenameTarget, friendlyError, normalize, renameFolder, run, snapshot };
