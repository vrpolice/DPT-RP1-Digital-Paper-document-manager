const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');

const configPath = path.join(os.homedir(), '.dptrp1', 'config');

function defaultConfig(home = os.homedir()) {
  return {
    address: '',
    serial: '',
    clientId: path.join(home, '.dptrp1', 'deviceid.dat'),
    key: path.join(home, '.dptrp1', 'privatekey.dat'),
    executable: path.join(home, '.local', 'bin', 'dptrp1')
  };
}

function parseConfig(text) {
  const defaults = defaultConfig();
  const values = {};
  for (const source of text.split(/\r?\n/)) {
    const line = source.trim();
    if (!line || line.startsWith('#') || !line.includes('=')) continue;
    const index = line.indexOf('=');
    const key = line.slice(0, index).trim();
    let value = line.slice(index + 1).trim();
    if ((value.startsWith('"') && value.endsWith('"')) || (value.startsWith("'") && value.endsWith("'"))) {
      value = value.slice(1, -1);
    }
    values[key] = value.replace(/^~/, os.homedir());
  }
  return {
    address: values.DPT_ADDR || defaults.address,
    serial: values.DPT_SERIAL || '',
    clientId: values.CLIENT_ID || defaults.clientId,
    key: values.KEY || defaults.key,
    executable: values.DPTRP1_BIN || defaults.executable
  };
}

function loadConfig(file = configPath) {
  if (!fs.existsSync(file)) return defaultConfig();
  try {
    return parseConfig(fs.readFileSync(file, 'utf8'));
  } catch (error) {
    throw new Error('无法读取 ~/.dptrp1/config，请检查文件权限或在设置中重新保存配置。', { cause: error });
  }
}

function saveConfig(next) {
  fs.mkdirSync(path.dirname(configPath), { recursive: true });
  let text = fs.existsSync(configPath) ? fs.readFileSync(configPath, 'utf8') : '';
  const entries = {
    DPT_ADDR: next.address,
    DPT_SERIAL: next.serial || '',
    CLIENT_ID: next.clientId,
    KEY: next.key,
    DPTRP1_BIN: next.executable
  };
  for (const [key, value] of Object.entries(entries)) {
    const line = `${key}="${String(value).replaceAll('"', '\\"')}"`;
    const regex = new RegExp(`^\\s*${key}\\s*=.*$`, 'm');
    text = regex.test(text) ? text.replace(regex, line) : `${text}${text && !text.endsWith('\n') ? '\n' : ''}${line}\n`;
  }
  fs.writeFileSync(configPath, text, { mode: 0o600 });
  return loadConfig();
}

module.exports = { configPath, defaultConfig, loadConfig, parseConfig, saveConfig };
