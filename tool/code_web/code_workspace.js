import {zipSync, strToU8} from 'fflate';

function choose(folder) {
  return new Promise((resolve,reject) => {
    const el = document.createElement('input');
    el.type = 'file';
    el.multiple = true;
    if (folder) {
      if (!('webkitdirectory' in el)) return reject(Error('Usa Seleccionar archivos en este navegador.'));
      el.webkitdirectory = true;
    }
    el.oncancel = () => resolve([]);
    el.onchange = () => resolve(Array.from(el.files));
    el.click();
  });
}
function validate(name) {
  if (!name || name.length > 150 || /[\\:\x00-\x1f"]/.test(name) ||
      name.split('/').some(s => !s || s.startsWith('.') ||
      ['__proto__','constructor','prototype'].includes(s))) throw Error('Ruta inválida: '+name);
}
// Solo lee los archivos. Qué entra y qué no lo decide Dart (ZipProyecto.reunir),
// con las mismas reglas que un ZIP.
async function open(folder) {
  const out = [];
  let total = 0;
  for (const file of await choose(folder)) {
    const name = file.webkitRelativePath ? file.webkitRelativePath.split('/').slice(1).join('/') : file.name;
    const partes = name.split('/');
    if (partes.some(s => ['node_modules','build','dist','venv','__pycache__','target','.git'].includes(s))) continue;
    if (file.size > 4000000 || (partes.at(-1).startsWith('.') && partes.at(-1) !== '.gitignore')) continue;
    if ((total += file.size) > 60000000) throw Error('El proyecto supera 60 MB. Abre una subcarpeta.');
    out.push([name, new Uint8Array(await file.arrayBuffer())]);
  }
  return out;
}

let cancel;
function test(data) {
  return new Promise(resolve=>{
    const worker = new Worker('code_worker.js');
    function done(result) {
      clearTimeout(timer);
      worker.terminate();
      cancel = null;
      resolve(JSON.stringify(result));
    }
    const timer = setTimeout(()=>done({passed:false,output:'Tiempo agotado'}),8000);
    cancel = ()=>done({passed:false,output:'Cancelado'});
    worker.onmessage = e => done(e.data);
    worker.onerror = e => done({passed:false,output:'Error del motor: '+e.message});
    worker.postMessage(JSON.parse(data));
  });
}
// Descarga de un archivo ya preparado por Dart (ZIP o parche), en base64.
function guardar(nombre,base64,tipo) {
  const link=document.createElement('a');
  link.download=nombre;
  link.href=URL.createObjectURL(new Blob([Uint8Array.from(atob(base64),c=>c.charCodeAt(0))],{type:tipo}));
  link.click();
  setTimeout(()=>URL.revokeObjectURL(link.href),30000);
}
function download(text,patch) {
  const data = JSON.parse(text);
  const zip = Object.create(null);
  let diff = '';
  function lines(s) {
    if (!s) return [];
    const a = s.split('\n');
    if (s.endsWith('\n')) a.pop();
    return a;
  }
  for (const [name,[before,after]] of Object.entries(data)) {
    validate(name);
    zip[name] = strToU8(after);
    if (!patch || before===after) continue;
    const a=lines(before), b=lines(after);
    diff+='diff --git a/'+name+' b/'+name+'\n--- a/'+name+'\n+++ b/'+name+'\n';
    diff+='@@ -'+(a.length?1:0)+','+a.length+' +'+(b.length?1:0)+','+b.length+' @@\n';
    for (const [arr,prefix,source] of [[a,'-',before],[b,'+',after]]) {
      for (const l of arr) diff+=prefix+l+'\n';
      if (source && !source.endsWith('\n')) diff+='\\ No newline at end of file\n';
    }
  }
  const blob=new Blob([patch?diff:zipSync(zip,{level:1})],{type:patch?'text/plain':'application/zip'});
  const link=document.createElement('a');
  link.download='LILI-Code.'+(patch?'patch':'zip');
  link.href=URL.createObjectURL(blob);
  link.click();
  setTimeout(()=>URL.revokeObjectURL(link.href),30000);
}
// Sesión de Code entre recargas. Todo queda en IndexedDB de este navegador.
// Hasta la 1.26.0 el almacén tenía otro nombre: se trae lo que hubiera, una vez.
let traido;
async function traer() {
  const antes='anticristo_code';
  try {
    if (!(await indexedDB.databases()).some(b=>b.name===antes)) return;
    const pares=[];
    await conBase(antes,'readonly',s=>{
      const c=s.openCursor();
      c.onsuccess=()=>{ if(c.result){ pares.push([c.result.key,c.result.value]); c.result.continue(); } };
      return c;
    });
    await conBase('lili_code','readwrite',s=>{ for(const [k,v] of pares) s.add(v,k).onerror=e=>{e.preventDefault();e.stopPropagation();}; return {}; });
    indexedDB.deleteDatabase(antes);
  } catch { /* se queda donde está y se reintenta al volver a abrir */ }
}
const almacen=async (modo,accion)=>{ await (traido??=traer()); return conBase('lili_code',modo,accion); };
function conBase(nombre, modo, accion) {
  return new Promise((resolve,reject)=>{
    const abrir=indexedDB.open(nombre,1);
    abrir.onupgradeneeded=()=>abrir.result.createObjectStore('sesion');
    abrir.onerror=()=>reject(abrir.error);
    abrir.onsuccess=()=>{
      const bd=abrir.result;
      const t=bd.transaction('sesion',modo);
      const r=accion(t.objectStore('sesion'));
      t.oncomplete=()=>{bd.close(); resolve(r.result);};
      t.onerror=t.onabort=()=>{bd.close(); reject(t.error);};
    };
  });
}
const claves=()=>almacen('readonly',s=>s.getAllKeys());
const leer=async clave=>(await almacen('readonly',s=>s.get(clave))) ?? null;
const escribir=async (clave,texto)=>{
  await almacen('readwrite',s=>texto==null ? s.delete(clave) : s.put(texto,clave));
  return true;
};
// Vista previa: ver `vista()` en web/coi_sw.js.
let turnoVista = 0;
async function montarVista(marco, html, politica, avisar) {
  const c = navigator.serviceWorker?.controller;
  if (!c || !/coi_sw\.js/.test(c.scriptURL)) throw Error('Recarga la página una vez para activar la vista previa.');
  const url = new URL('vista/' + Date.now() + '-' + ++turnoVista, document.baseURI).href;
  const cache = await caches.open('lili-vista');
  await cache.put(url, new Response(html, {headers: {
    'content-type': 'text/html; charset=utf-8', 'content-security-policy': politica}}));
  if (!marco.oyente) {
    marco.oyente = e => {
      if (e.source !== marco.contentWindow || e.data?.lili !== 1) return;
      const {nivel, texto, ir} = e.data;
      avisar(String(nivel ?? ''), String(texto ?? '').slice(0, 20000), String(ir ?? ''));
    };
    addEventListener('message', marco.oyente);
  }
  marco.onload = () => cache.delete(url);
  marco.src = url;
}
function cerrarVista(marco) {
  if (marco.oyente) removeEventListener('message', marco.oyente);
  marco.oyente = null;
  marco.src = 'about:blank';
}

globalThis.liliWorkspace={montarVista,cerrarVista,claves,leer,escribir,guardar,open,test,download,stop:()=>cancel?.()};
