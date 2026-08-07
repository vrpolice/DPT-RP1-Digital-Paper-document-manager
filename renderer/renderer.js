const state = { folders: [], documents: [], folder: 'Document', document: null, busy: false };
const $ = selector => document.querySelector(selector);

function toast(message) { const node=$('#toast'); node.textContent=message; node.classList.add('show'); setTimeout(()=>node.classList.remove('show'),3200); }
function errorMessage(error) { const message=String(error?.message||'操作失败，请稍后重试。').replace(/^Error invoking remote method '[^']+':\s*(Error:\s*)?/,''); return /Traceback| at \S+ \([^)]*:\d+:\d+\)|\{.*\}/s.test(message)?'操作失败，请检查连接设置后重试。':message; }
function setBusy(value, message) { state.busy=value; if(message) $('#status').textContent=message; document.querySelectorAll('.toolbar button').forEach(b=>b.disabled=value); }
function basename(path) { return path.split('/').filter(Boolean).at(-1) || path; }
function depth(path) { return Math.max(0,path.split('/').filter(Boolean).length-1); }

function render() {
  $('#folders').replaceChildren(...state.folders.map(path => {
    const button=document.createElement('button'); button.className=`folder${path===state.folder?' selected':''}`;
    button.style.paddingLeft=`${10+depth(path)*18}px`; button.textContent=basename(path); button.title=path;
    button.onclick=()=>{state.folder=path;state.document=null;render();}; return button;
  }));
  const visible=state.documents.filter(doc=>doc.folder===state.folder);
  $('#documents').replaceChildren(...visible.map(doc=>{
    const row=document.createElement('div'); row.className=`document-row${state.document?.path===doc.path?' selected':''}`;
    row.innerHTML=`<div class="doc-name"><span class="pdf-icon">PDF</span><span></span></div><span class="doc-location"></span>`;
    row.querySelector('.doc-name span:last-child').textContent=doc.name; row.querySelector('.doc-location').textContent=doc.folder;
    row.onclick=()=>{state.document=doc;render();}; row.ondblclick=download; return row;
  }));
  $('#empty').hidden=visible.length>0||state.busy; $('#count').textContent=`${state.documents.length} 个文档，${state.folders.length} 个文件夹`;
  document.querySelector('[data-action=download]').disabled=state.busy||!state.document;
  document.querySelector('[data-action=delete]').disabled=state.busy||!state.document;
  $('#delete-folder').disabled=state.busy||state.folder==='Document';
}

async function refresh(initial=false) {
  setBusy(true,initial?'正在查找电子纸…':'正在同步电子纸…'); render();
  try { const data=await (initial?window.dpt.initialSnapshot():window.dpt.snapshot()); state.folders=data.folders; state.documents=data.documents; if(!state.folders.includes(state.folder))state.folder='Document'; $('#status-dot').className='online'; $('#status').textContent='已连接 · Digital Paper (DPT-RP1)'; }
  catch(error){$('#status-dot').className='error';$('#status').textContent='连接失败';toast(errorMessage(error));}
  finally{setBusy(false);render();}
}

async function mutate(label, action) { setBusy(true,label);render();try{await action();await refresh();toast('操作完成');}catch(error){toast(errorMessage(error));}finally{setBusy(false);render();} }
async function upload(){setBusy(true,'请选择 PDF…');try{const result=await window.dpt.upload(state.folder);if(!result.canceled){toast(`已上传 ${result.count} 个文档`);await refresh();}}catch(e){toast(errorMessage(e));}finally{setBusy(false);render();}}
async function download(){if(!state.document)return;setBusy(true,'正在下载…');try{const r=await window.dpt.download(state.document);if(!r.canceled)toast('下载完成');}catch(e){toast(errorMessage(e));}finally{setBusy(false);render();}}

function promptDialog(title,message,input=false){return new Promise(resolve=>{const d=$('#prompt-dialog');$('#prompt-title').textContent=title;$('#prompt-message').textContent=message;$('#prompt-input').hidden=!input;$('#prompt-input').value='';d.showModal();d.onclose=()=>resolve(d.returnValue==='default'?(input?$('#prompt-input').value:true):null);});}
async function newFolder(){const name=await promptDialog('新建文件夹',`将在 ${state.folder} 中创建子文件夹。`,true);if(name?.trim())mutate('正在创建文件夹…',()=>window.dpt.createFolder(`${state.folder}/${name.trim().replaceAll('/','-')}`));}
async function deleteFolder(){if(state.folder==='Document')return;const yes=await promptDialog('删除文件夹？',`“${basename(state.folder)}”中的文档也可能被删除，此操作无法撤销。`);if(yes)mutate('正在删除文件夹…',()=>window.dpt.deleteFolder(state.folder));}
async function deleteDocument(){if(!state.document)return;const yes=await promptDialog('删除文档？',`将从电子纸永久删除“${state.document.name}”。`);if(yes)mutate('正在删除文档…',()=>window.dpt.deleteDocument(state.document.path));}
async function settings(){try{const config=await window.dpt.getConfig();const d=$('#settings-dialog');const form=d.querySelector('form');for(const [key,value]of Object.entries(config))if(form.elements[key])form.elements[key].value=value;d.showModal();d.onclose=async()=>{if(d.returnValue==='default'){try{const next=Object.fromEntries(['address','serial','clientId','key','executable'].map(k=>[k,form.elements[k].value]));await window.dpt.saveConfig(next);refresh();}catch(error){toast(errorMessage(error));}}};}catch(error){toast(errorMessage(error));}}
async function discoverDevice(){const form=$('#settings-dialog').querySelector('form');const button=$('#discover-device');button.disabled=true;button.textContent='正在查找…';try{const device=await window.dpt.discover();form.elements.address.value=device.address;form.elements.serial.value=device.serial;toast(`已找到电子纸：${device.address}`);}catch(error){toast(errorMessage(error));}finally{button.disabled=false;button.textContent='查找设备';}}
async function pairing(){const settingsDialog=$('#settings-dialog');const settingsForm=settingsDialog.querySelector('form');settingsDialog.close('cancel');const d=$('#pairing-dialog');const form=d.querySelector('form');form.elements.address.value=settingsForm.elements.address.value==='digitalpaper.local'?'':settingsForm.elements.address.value;form.elements.serial.value=settingsForm.elements.serial.value;d.showModal();d.onclose=async()=>{if(d.returnValue!=='default')return;setBusy(true,'正在发现并请求配对码…');render();try{await window.dpt.startPairing({address:form.elements.address.value,serial:form.elements.serial.value});toast('配对成功');await refresh();}catch(error){toast(errorMessage(error));}finally{setBusy(false);render();}};}

window.dpt.onPairingPinRequested(()=>{const d=$('#pin-dialog');const input=$('#pairing-pin');input.value='';d.showModal();d.onclose=async()=>{if(d.returnValue==='default'&&input.value.trim()){await window.dpt.submitPairingPin(input.value);}else{await window.dpt.cancelPairing();}};});

document.querySelector('[data-action=upload]').onclick=upload;document.querySelector('[data-action=download]').onclick=download;document.querySelector('[data-action=delete]').onclick=deleteDocument;document.querySelector('[data-action=refresh]').onclick=refresh;document.querySelector('[data-action=settings]').onclick=settings;$('#new-folder').onclick=newFolder;$('#delete-folder').onclick=deleteFolder;
$('#open-pairing').onclick=pairing;
$('#discover-device').onclick=discoverDevice;
refresh(true);
