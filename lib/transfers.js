const fs = require('node:fs');
const path = require('node:path');

function validateUploadPaths(paths) {
  if (!Array.isArray(paths) || paths.length === 0 || paths.length > 100) throw new Error('请选择 1 到 100 个 PDF 文件。');
  return paths.map(value => {
    const file = String(value || '');
    if (!path.isAbsolute(file) || !/\.pdf$/i.test(file)) throw new Error('只能上传本地 PDF 文件。');
    const stat = fs.statSync(file);
    if (!stat.isFile()) throw new Error('只能上传本地 PDF 文件。');
    return file;
  });
}

module.exports = { validateUploadPaths };
