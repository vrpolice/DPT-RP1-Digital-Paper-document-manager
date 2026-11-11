const state = { folders: [], documents: [], folder: 'Document', document: null, busy: false };
const $ = selector => document.querySelector(selector);
const { formatCount, localizeError, setLocale, t } = window.i18n;

function applyLocale(locale, persist=true) {
  setLocale(locale);
  document.documentElement.lang=locale==='zh'?'zh-CN':'en';
  document.querySelectorAll('[data-i18n]').forEach(node=>node.textContent=t(node.dataset.i18n));
  document.querySelectorAll('[data-i18n-title]').forEach(node=>node.title=t(node.dataset.i18nTitle));
  document.querySelectorAll('[data-i18n-placeholder]').forEach(node=>node.placeholder=t(node.dataset.i18nPlaceholder));
  const select=$('#language'); if(select)select.value=locale;
  if(persist)localStorage.setItem('language',locale);
  render();
}
function initialLocale(){return localStorage.getItem('language')||(navigator.language.toLowerCase().startsWith('zh')?'zh':'en');}
function toast(message){const node=$('#toast');node.textContent=message;node.classList.add('show');setTimeout(()=>node.classList.remove('show'),3200);}
function errorMessage(error){const message=String(error?.message||t('genericError')).replace(/^Error invoking remote method '[^']+':\s*(Error:\s*)?/,'');return /Traceback| at \S+ \([^)]*:\d+:\d+\)|\{.*\}/s.test(message)?t('genericError'):localizeError(message);}
function setBusy(value,message){state.busy=value;if(message)$('#status').textContent=message;document.querySelectorAll('.toolbar button').forEach(button=>button.disabled=value);}
function basename(path){return path.split('/').filter(Boolean).at(-1)||path;}
function depth(path){return Math.max(0,path.split('/').filter(Boolean).length-1);}

function render(){
  if(!$('#folders'))return;
  $('#folders').replaceChildren(...state.folders.map(path=>{const button=document.createElement('button');button.className=`folder${path===state.folder?' selected':''}`;button.dataset.path=path;button.style.paddingLeft=`${10+depth(path)*18}px`;button.textContent=basename(path);button.title=path;button.onclick=()=>{state.folder=path;state.document=null;hideFolderMenu();render();};button.oncontextmenu=event=>showFolderMenu(event,path);return button;}));
  const visible=state.documents.filter(doc=>doc.folder===state.folder);
  $('#documents').replaceChildren(...visible.map(doc=>{const row=document.createElement('div');row.className=`document-row${state.document?.path===doc.path?' selected':''}`;row.draggable=true;row.innerHTML='<div class="doc-name"><span class="pdf-icon">PDF</span><span></span></div><span class="doc-location"></span>';row.querySelector('.doc-name span:last-child').textContent=doc.name;row.querySelector('.doc-location').textContent=doc.folder;row.onclick=()=>{state.document=doc;render();};row.ondblclick=download;row.ondragstart=event=>dragDocument(event,doc);return row;}));
  $('#empty').hidden=visible.length>0||state.busy;$('#count').textContent=formatCount(state.documents.length,state.folders.length);
  $('[data-action=download]').disabled=state.busy||!state.document;$('[data-action=delete]').disabled=state.busy||!state.document;$('#delete-folder').disabled=state.busy||state.folder==='Document';
}

async function refresh(initial=false){setBusy(true,t(initial?'finding':'syncing'));render();try{const data=await(initial?window.dpt.initialSnapshot():window.dpt.snapshot());state.folders=data.folders;state.documents=data.documents;if(!state.folders.includes(state.folder))state.folder='Document';$('#status-dot').className='online';$('#status').textContent=t('connected');}catch(error){$('#status-dot').className='error';$('#status').textContent=t('connectionFailed');toast(errorMessage(error));}finally{setBusy(false);render();}}
async function mutate(label,action){setBusy(true,label);render();try{await action();await refresh();toast(t('operationDone'));}catch(error){toast(errorMessage(error));}finally{setBusy(false);render();}}
async function upload(){setBusy(true,t('choosePdf'));try{const result=await window.dpt.upload(state.folder);if(!result.canceled){toast(window.i18n.getLocale()==='zh'?`已上传 ${result.count} 个文档`:`Uploaded ${result.count} document${result.count===1?'':'s'}`);await refresh();}}catch(error){toast(errorMessage(error));}finally{setBusy(false);render();}}
async function download(){if(!state.document)return;setBusy(true,t('downloading'));try{const result=await window.dpt.download(state.document);if(!result.canceled)toast(t('downloadDone'));}catch(error){toast(errorMessage(error));}finally{setBusy(false);render();}}
function dragDocument(event,document){event.preventDefault();window.dpt.startFilePromise(document);}
async function uploadDropped(files,folder){let paths;try{paths=[...files].map(file=>window.dpt.pathForFile(file));if(!paths.length||paths.some(file=>!file||!/\.pdf$/i.test(file))){toast(t('pdfOnly'));return;}setBusy(true,t('uploadingDrop'));render();const result=await window.dpt.uploadFiles(folder,paths);toast(window.i18n.getLocale()==='zh'?`已上传 ${result.count} 个拖入的 PDF`:`Uploaded ${result.count} dropped PDF${result.count===1?'':'s'}`);await refresh();}catch(error){toast(errorMessage(error));}finally{setBusy(false);render();}}
function promptDialog(title,message,input=false,value=''){return new Promise(resolve=>{const dialog=$('#prompt-dialog');const field=$('#prompt-input');$('#prompt-title').textContent=title;$('#prompt-message').textContent=message;field.hidden=!input;field.value=value;dialog.returnValue='';dialog.showModal();if(input){field.focus();field.select();}dialog.onclose=()=>resolve(dialog.returnValue==='default'?(input?field.value:true):null);});}
$('#prompt-cancel').onclick = () => $('#prompt-dialog').close('cancel');
$('#prompt-input').addEventListener('keydown', event => {
  if (event.key !== 'Enter' || event.isComposing || event.keyCode === 229) return;
  event.preventDefault();
  $('#prompt-confirm').click();
});
async function newFolder(){const message=window.i18n.getLocale()==='zh'?`将在 ${state.folder} 中创建子文件夹。`:`Create a subfolder in ${state.folder}.`;const name=await promptDialog(t('newFolderTitle'),message,true);if(name?.trim())mutate(t('creatingFolder'),()=>window.dpt.createFolder(`${state.folder}/${name.trim().replaceAll('/','-')}`));}
async function renameFolder(folder=state.folder){if(folder==='Document')return;hideFolderMenu();state.folder=folder;state.document=null;render();const message=window.i18n.getLocale()==='zh'?`请输入“${basename(folder)}”的新名称。`:`Enter a new name for “${basename(folder)}”.`;const name=await promptDialog(t('renameFolderTitle'),message,true,basename(folder));if(!name?.trim()||name.trim()===basename(folder))return;setBusy(true,t('renamingFolder'));render();try{const target=await window.dpt.renameFolder(folder,name);state.folder=target;await refresh();toast(t('operationDone'));}catch(error){toast(errorMessage(error));}finally{setBusy(false);render();}}
async function deleteFolder(){if(state.folder==='Document')return;const message=window.i18n.getLocale()==='zh'?`“${basename(state.folder)}”中的文档也可能被删除，此操作无法撤销。`:`Documents in “${basename(state.folder)}” may also be deleted. This cannot be undone.`;if(await promptDialog(t('deleteFolderTitle'),message))mutate(t('deletingFolder'),()=>window.dpt.deleteFolder(state.folder));}
async function deleteDocument(){if(!state.document)return;const message=window.i18n.getLocale()==='zh'?`将从电子纸永久删除“${state.document.name}”。`:`Permanently delete “${state.document.name}” from Digital Paper.`;if(await promptDialog(t('deleteDocumentTitle'),message))mutate(t('deletingDocument'),()=>window.dpt.deleteDocument(state.document.path));}
async function settings(){try{const config=await window.dpt.getConfig();const dialog=$('#settings-dialog');const form=dialog.querySelector('form');for(const[key,value]of Object.entries(config))if(form.elements[key])form.elements[key].value=value;$('#language').value=window.i18n.getLocale();dialog.showModal();dialog.onclose=async()=>{if(dialog.returnValue==='default'){try{const next=Object.fromEntries(['address','serial','clientId','key','executable'].map(key=>[key,form.elements[key].value]));await window.dpt.saveConfig(next);refresh();}catch(error){toast(errorMessage(error));}}};}catch(error){toast(errorMessage(error));}}
async function discoverDevice(){const form=$('#settings-dialog').querySelector('form');const button=$('#discover-device');button.disabled=true;button.textContent=t('findingShort');try{const device=await window.dpt.discover();form.elements.address.value=device.address;form.elements.serial.value=device.serial;toast(window.i18n.getLocale()==='zh'?`已找到电子纸：${device.address}`:`Digital Paper found at ${device.address}`);}catch(error){toast(errorMessage(error));}finally{button.disabled=false;button.textContent=t('findDevice');}}
async function pairing(){const settingsDialog=$('#settings-dialog');const settingsForm=settingsDialog.querySelector('form');settingsDialog.close('cancel');const dialog=$('#pairing-dialog');const form=dialog.querySelector('form');form.elements.address.value=settingsForm.elements.address.value==='digitalpaper.local'?'':settingsForm.elements.address.value;form.elements.serial.value=settingsForm.elements.serial.value;dialog.showModal();dialog.onclose=async()=>{if(dialog.returnValue!=='default')return;setBusy(true,t('pairingRequest'));render();try{await window.dpt.startPairing({address:form.elements.address.value,serial:form.elements.serial.value});toast(t('pairingSuccess'));await refresh();}catch(error){toast(errorMessage(error));}finally{setBusy(false);render();}};}

window.dpt.onPairingPinRequested(()=>{const dialog=$('#pin-dialog');const input=$('#pairing-pin');input.value='';dialog.showModal();dialog.onclose=async()=>{if(dialog.returnValue==='default'&&input.value.trim())await window.dpt.submitPairingPin(input.value);else await window.dpt.cancelPairing();};});
window.dpt.onFilePromiseError(message=>toast(errorMessage({message})));
let folderMenuPath='';
function hideFolderMenu(){const menu=$('#folder-menu');if(menu)menu.hidden=true;folderMenuPath='';}
function showFolderMenu(event,folder){event.preventDefault();if(state.busy||folder==='Document'){hideFolderMenu();return;}state.folder=folder;state.document=null;render();folderMenuPath=folder;const menu=$('#folder-menu');menu.hidden=false;const margin=8;const left=Math.min(event.clientX,window.innerWidth-menu.offsetWidth-margin);const top=Math.min(event.clientY,window.innerHeight-menu.offsetHeight-margin);menu.style.left=`${Math.max(margin,left)}px`;menu.style.top=`${Math.max(margin,top)}px`;menu.querySelector('button').focus();}
$('#folder-menu button').onclick=()=>renameFolder(folderMenuPath);
document.addEventListener('click',event=>{if(!event.target.closest?.('#folder-menu'))hideFolderMenu();});
document.addEventListener('keydown',event=>{if(event.key==='Escape')hideFolderMenu();});
let fileDragDepth=0;
function clearDropTargets(){document.querySelectorAll('.folder.drop-target').forEach(node=>node.classList.remove('drop-target'));}
document.addEventListener('dragenter',event=>{if(event.dataTransfer?.types?.includes('Files')){event.preventDefault();fileDragDepth++;document.body.classList.add('file-drag');}});
document.addEventListener('dragover',event=>{if(event.dataTransfer?.types?.includes('Files')){event.preventDefault();event.dataTransfer.dropEffect='copy';clearDropTargets();event.target.closest?.('.folder')?.classList.add('drop-target');}});
document.addEventListener('dragleave',event=>{if(event.dataTransfer?.types?.includes('Files')&&--fileDragDepth<=0){fileDragDepth=0;document.body.classList.remove('file-drag');clearDropTargets();}});
document.addEventListener('drop',event=>{if(!event.dataTransfer?.files?.length)return;event.preventDefault();fileDragDepth=0;document.body.classList.remove('file-drag');const folder=event.target.closest?.('.folder')?.dataset.path||state.folder;clearDropTargets();uploadDropped(event.dataTransfer.files,folder);});
$('[data-action=upload]').onclick=upload;$('[data-action=download]').onclick=download;$('[data-action=delete]').onclick=deleteDocument;$('[data-action=refresh]').onclick=()=>refresh();$('[data-action=settings]').onclick=settings;$('#new-folder').onclick=newFolder;$('#delete-folder').onclick=deleteFolder;$('#open-pairing').onclick=pairing;$('#discover-device').onclick=discoverDevice;$('#language').onchange=event=>applyLocale(event.target.value);
applyLocale(initialLocale(),false);refresh(true);
