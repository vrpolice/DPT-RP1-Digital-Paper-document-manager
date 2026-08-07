const fs = require('node:fs');

function protectCredentials(paths, stamp = new Date().toISOString().replaceAll(':', '-')) {
  const records = paths.map(file => {
    const existed = fs.existsSync(file);
    const backup = existed ? `${file}.backup-${stamp}` : null;
    if (backup) fs.copyFileSync(file, backup, fs.constants.COPYFILE_EXCL);
    return { file, existed, backup };
  });

  return {
    records,
    restore() {
      for (const record of records) {
        if (record.existed) fs.copyFileSync(record.backup, record.file);
        else if (fs.existsSync(record.file)) fs.rmSync(record.file);
      }
    }
  };
}

module.exports = { protectCredentials };
