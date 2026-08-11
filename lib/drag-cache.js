const fs = require('node:fs');
const path = require('node:path');
const { randomUUID } = require('node:crypto');

class DragCache {
  constructor(root, options = {}) {
    this.root = root;
    this.now = options.now || (() => Date.now());
    this.uuid = options.uuid || randomUUID;
    this.items = new Map();
  }

  initialize(maxAge = 60 * 60 * 1000) {
    fs.mkdirSync(this.root, { recursive: true, mode: 0o700 });
    fs.chmodSync(this.root, 0o700);
    this.cleanupStale(maxAge);
  }

  create(name) {
    const safeName = path.basename(String(name || ''));
    if (!safeName || !/\.pdf$/i.test(safeName)) throw new Error('仅支持将 PDF 文档拖到 Finder。');
    const token = this.uuid();
    const directory = path.join(this.root, token);
    fs.mkdirSync(directory, { mode: 0o700 });
    const item = { token, directory, filePath: path.join(directory, safeName), createdAt: this.now(), icon: null, timer: null };
    this.items.set(token, item);
    return item;
  }

  markReady(token) {
    const item = this.get(token);
    if (!item || !fs.existsSync(item.filePath)) throw new Error('未能创建拖拽所需的临时文件。');
    fs.chmodSync(item.filePath, 0o600);
    return item;
  }

  get(token) {
    return this.items.get(String(token || '')) || null;
  }

  discard(token) {
    const item = this.get(token);
    if (!item) return;
    if (item.timer) clearTimeout(item.timer);
    fs.rmSync(item.directory, { recursive: true, force: true });
    this.items.delete(item.token);
  }

  scheduleCleanup(token, delay = 5 * 60 * 1000) {
    const item = this.get(token);
    if (!item) return;
    if (item.timer) clearTimeout(item.timer);
    item.timer = setTimeout(() => this.discard(token), delay);
    item.timer.unref?.();
  }

  cleanupStale(maxAge = 60 * 60 * 1000) {
    if (!fs.existsSync(this.root)) return;
    for (const entry of fs.readdirSync(this.root, { withFileTypes: true })) {
      if (!entry.isDirectory()) continue;
      const directory = path.join(this.root, entry.name);
      try {
        if (this.now() - fs.statSync(directory).mtimeMs > maxAge) fs.rmSync(directory, { recursive: true, force: true });
      } catch { /* A concurrent cleanup may already have removed it. */ }
    }
  }

  cleanupAll() {
    for (const token of [...this.items.keys()]) this.discard(token);
    fs.rmSync(this.root, { recursive: true, force: true });
  }
}

module.exports = { DragCache };
