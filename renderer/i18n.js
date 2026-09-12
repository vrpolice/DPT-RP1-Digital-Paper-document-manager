(function (root, factory) {
  const api = factory();
  if (typeof module === 'object' && module.exports) module.exports = api;
  if (root) root.i18n = api;
})(typeof window === 'undefined' ? null : window, () => {
  const messages = {
    zh: {
      folders:'文件夹', upload:'上传', download:'下载', delete:'删除', refresh:'刷新', settings:'设置', name:'名称', location:'位置',
      emptyTitle:'这个文件夹是空的', emptyBody:'点击“上传”添加 PDF 文档', connecting:'正在连接…', cancel:'取消', confirm:'确定',
      connectionSettings:'连接设置', language:'界面语言', deviceAddress:'设备地址', addressPlaceholder:'digitalpaper.local 或 IP', serial:'设备序列号', serialPlaceholder:'自动发现时可选', privateKey:'私钥',
      configNote:'配置保存在 ~/.dptrp1/config，密钥仅用于本地设备认证。', findDevice:'查找设备', pairNew:'配对新设备…', saveConnect:'保存并连接',
      pairTitle:'配对电子纸', pairStep1:'让 Mac 和电子纸连接同一网络。', pairStep2:'在电子纸上关闭再开启 Wi-Fi；自动发现窗口通常只有几分钟。', pairStep3:'点击“开始配对”，等待设备显示配对码。', pairAddressPlaceholder:'自动发现时留空；也可填写 IP', pairSerialPlaceholder:'可选，用于锁定自动发现设备', pairNote:'公司网络可能隔离客户端或屏蔽 Bonjour/mDNS。此时配对码不能查询 IP，请联系网络管理员或直接填写设备 IP。', startPairing:'开始配对',
      pinTitle:'输入配对码', pinBody:'请输入电子纸屏幕上刚显示的配对码。', cancelPairing:'取消配对', finishPairing:'完成配对', newFolderTitle:'新建文件夹', renameFolder:'重命名', renameFolderTitle:'重命名文件夹', deleteFolderTitle:'删除文件夹？', deleteDocumentTitle:'删除文档？',
      finding:'正在查找电子纸…', syncing:'正在同步电子纸…', connected:'已连接 · Digital Paper (DPT-RP1)', connectionFailed:'连接失败', operationDone:'操作完成', choosePdf:'请选择 PDF…', downloading:'正在下载…', downloadDone:'下载完成', findingShort:'正在查找…', pairingRequest:'正在发现并请求配对码…', pairingSuccess:'配对成功', creatingFolder:'正在创建文件夹…', renamingFolder:'正在重命名文件夹…', deletingFolder:'正在删除文件夹…', deletingDocument:'正在删除文档…', uploadingDrop:'正在上传拖入的 PDF…', dropUploadDone:'拖入的 PDF 已上传', pdfOnly:'只能拖入 PDF 文件。', genericError:'操作失败，请检查连接设置后重试。'
    },
    en: {
      folders:'Folders', upload:'Upload', download:'Download', delete:'Delete', refresh:'Refresh', settings:'Settings', name:'Name', location:'Location',
      emptyTitle:'This folder is empty', emptyBody:'Click Upload to add a PDF document', connecting:'Connecting…', cancel:'Cancel', confirm:'OK',
      connectionSettings:'Connection Settings', language:'Language', deviceAddress:'Device address', addressPlaceholder:'digitalpaper.local or IP address', serial:'Device serial', serialPlaceholder:'Optional for automatic discovery', privateKey:'Private key',
      configNote:'Settings are stored in ~/.dptrp1/config. Credentials are used only for local device authentication.', findDevice:'Find Device', pairNew:'Pair New Device…', saveConnect:'Save & Connect',
      pairTitle:'Pair Digital Paper', pairStep1:'Connect your Mac and Digital Paper to the same network.', pairStep2:'Turn Wi-Fi off and on again on the device. Discovery is usually available for only a few minutes.', pairStep3:'Click Start Pairing and wait for the pairing code to appear on the device.', pairAddressPlaceholder:'Leave blank for discovery, or enter an IP address', pairSerialPlaceholder:'Optional; limits discovery to this device', pairNote:'Corporate networks may block Bonjour/mDNS or isolate clients. A pairing code cannot reveal the IP address; contact your network administrator or enter the device IP directly.', startPairing:'Start Pairing',
      pinTitle:'Enter Pairing Code', pinBody:'Enter the pairing code currently shown on the Digital Paper screen.', cancelPairing:'Cancel Pairing', finishPairing:'Finish Pairing', newFolderTitle:'New Folder', renameFolder:'Rename', renameFolderTitle:'Rename Folder', deleteFolderTitle:'Delete Folder?', deleteDocumentTitle:'Delete Document?',
      finding:'Finding Digital Paper…', syncing:'Syncing Digital Paper…', connected:'Connected · Digital Paper (DPT-RP1)', connectionFailed:'Connection failed', operationDone:'Done', choosePdf:'Choose PDF files…', downloading:'Downloading…', downloadDone:'Download complete', findingShort:'Finding…', pairingRequest:'Finding device and requesting a pairing code…', pairingSuccess:'Pairing complete', creatingFolder:'Creating folder…', renamingFolder:'Renaming folder…', deletingFolder:'Deleting folder…', deletingDocument:'Deleting document…', uploadingDrop:'Uploading dropped PDFs…', dropUploadDone:'Dropped PDFs uploaded', pdfOnly:'Only PDF files can be dropped here.', genericError:'The operation failed. Check the connection settings and try again.'
    }
  };
  let locale = 'en';
  const setLocale = value => { locale = value === 'zh' ? 'zh' : 'en'; return locale; };
  const t = key => messages[locale][key] || messages.en[key] || key;
  const formatCount = (documents, folders) => locale === 'zh' ? `${documents} 个文档，${folders} 个文件夹` : `${documents} document${documents===1?'':'s'}, ${folders} folder${folders===1?'':'s'}`;
  const localizeError = message => {
    if (locale === 'zh') return message;
    const rules = [
      [/未找到 dptrp1/, 'The bundled dptrp1 command could not be found. Reinstall the complete application.'],
      [/缺少设备凭据/, 'Device credentials are missing. Open Settings and choose Pair New Device.'],
      [/无法找到电子纸|未发现电子纸/, 'Digital Paper was not found. Wake the device, reconnect its Wi-Fi, or enter its IP address in Settings.'],
      [/无法连接电子纸/, 'Could not connect to Digital Paper. Check that it is awake, on the same network, and using the correct address.'],
      [/设备认证失败/, 'Device authentication failed. Check the credentials or pair the device again.'],
      [/配对码无效|已过期/, 'The pairing code is invalid or expired. Start pairing again.'],
      [/配对失败/, 'Pairing failed. Existing credentials were restored.'],
      [/只能上传本地 PDF|请选择 1 到 100 个 PDF/, 'Only 1 to 100 local PDF files can be uploaded.'],
      [/仅支持将 PDF 文档拖到 Finder/, 'Only PDF documents can be dragged to Finder.'],
      [/未能创建拖拽所需的临时文件/, 'The temporary download could not be created.'],
      [/无法读取 .*config/, 'Could not read ~/.dptrp1/config. Check its permissions or save the settings again.'],
      [/设备未能删除所选文档/, 'Digital Paper could not delete the selected document. It may be a damaged entry left by a failed upload; restart the device and try again.'],
      [/根文件夹不能重命名/, 'The root folder cannot be renamed.'],
      [/文件夹名称不能为空/, 'A folder name cannot be empty or contain a slash.'],
      [/文件夹名称不能超过/, 'A folder name cannot exceed 255 characters.'],
      [/找不到要重命名的文件夹/, 'The folder could not be found. Refresh and try again.'],
      [/同一位置已存在同名文件夹/, 'A folder with that name already exists in this location.'],
      [/电子纸未能重命名/, 'Digital Paper could not rename the folder. Refresh and try again.']
    ];
    return rules.find(([pattern])=>pattern.test(message))?.[1] || message;
  };
  return { formatCount, getLocale:()=>locale, localizeError, messages, setLocale, t };
});
