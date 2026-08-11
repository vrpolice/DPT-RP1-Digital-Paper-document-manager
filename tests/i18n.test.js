const test = require('node:test');
const assert = require('node:assert/strict');
const i18n = require('../renderer/i18n');

test('English is the primary interface language', () => {
  i18n.setLocale('en');
  assert.equal(i18n.t('settings'), 'Settings');
  assert.equal(i18n.formatCount(1, 2), '1 document, 2 folders');
});

test('Chinese interface remains available', () => {
  i18n.setLocale('zh');
  assert.equal(i18n.t('settings'), '设置');
  assert.equal(i18n.formatCount(1, 2), '1 个文档，2 个文件夹');
});

test('known backend errors are localized for English users', () => {
  i18n.setLocale('en');
  assert.match(i18n.localizeError('缺少设备凭据 deviceid.dat 或 privatekey.dat。'), /credentials are missing/i);
  assert.match(i18n.localizeError('只能上传本地 PDF 文件。'), /local PDF/i);
});
