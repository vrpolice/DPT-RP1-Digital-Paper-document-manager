const { contextBridge, ipcRenderer, webUtils } = require('electron');

contextBridge.exposeInMainWorld('dpt', {
  getConfig: () => ipcRenderer.invoke('config:get'),
  saveConfig: config => ipcRenderer.invoke('config:save', config),
  discover: () => ipcRenderer.invoke('device:discover'),
  startPairing: options => ipcRenderer.invoke('pairing:start', options),
  submitPairingPin: pin => ipcRenderer.invoke('pairing:submit-pin', pin),
  cancelPairing: () => ipcRenderer.invoke('pairing:cancel'),
  onPairingPinRequested: callback => ipcRenderer.on('pairing:pin-requested', callback),
  snapshot: () => ipcRenderer.invoke('library:snapshot'),
  initialSnapshot: () => ipcRenderer.invoke('library:initial-snapshot'),
  createFolder: path => ipcRenderer.invoke('folder:create', path),
  renameFolder: (path, newName) => ipcRenderer.invoke('folder:rename', path, newName),
  deleteFolder: path => ipcRenderer.invoke('folder:delete', path),
  deleteDocument: path => ipcRenderer.invoke('document:delete', path),
  upload: folder => ipcRenderer.invoke('document:upload', folder),
  uploadFiles: (folder, paths) => ipcRenderer.invoke('document:upload-files', folder, paths),
  pathForFile: file => webUtils.getPathForFile(file),
  startFilePromise: document => ipcRenderer.send('document:start-file-promise', document),
  onFilePromiseError: callback => ipcRenderer.on('file-promise:error', (_event, message) => callback(message)),
  download: document => ipcRenderer.invoke('document:download', document)
});
