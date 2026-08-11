const fs = require('node:fs');
const path = require('node:path');

function filePromiseAddonPath(resourcesPath, applicationDirectory, exists = fs.existsSync) {
  const packaged = path.join(resourcesPath || '', 'native', 'file-promise.node');
  if (resourcesPath && exists(packaged)) return packaged;
  return path.join(applicationDirectory, '.native-build', 'file-promise.node');
}

module.exports = { filePromiseAddonPath };
