// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// web/ocr_glue.js — OCR de PDFs escaneados en el navegador.
//
// Expone `globalThis.vierordtOcr`, que usan `pdf_rasterizer_web.dart` y
// `ocr_service_web.dart`:
//   · pdf.js (ya vendorizado en web/pdfjs/) pinta cada página en un canvas;
//   · tesseract.js 5.1.1 (vendorizado en web/tesseract/, Apache-2.0) reconoce
//     el texto, en español e inglés (datos `4.0.0_best_int`).
//
// Todo se sirve desde este origen: nada de CDN (rompería COEP y el uso sin
// conexión). tesseract se carga PEREZOSAMENTE, solo la primera vez que un PDF
// trae páginas sin texto: ~13 MB que el resto de usuarios no descarga.

const BASE = new URL('tesseract/', document.baseURI).href;
const docs = new Map();
let nextId = 1;
let workerPromise = null;

function loadScript(src) {
  return new Promise((resolve, reject) => {
    const s = document.createElement('script');
    s.src = src;
    s.onload = resolve;
    s.onerror = () => reject(new Error(`no se pudo cargar ${src}`));
    document.head.appendChild(s);
  });
}

async function worker() {
  if (!workerPromise) {
    workerPromise = (async () => {
      if (!globalThis.Tesseract) await loadScript(BASE + 'tesseract.min.js');
      return globalThis.Tesseract.createWorker(['spa', 'eng'], 1 /* LSTM */, {
        workerPath: BASE + 'worker.min.js',
        corePath: BASE + 'core/',
        langPath: BASE + 'lang/',
        gzip: true,
        // Worker desde URL del propio origen (no blob:), compatible con COEP.
        workerBlobURL: false,
        // Los datos de idioma se guardan en IndexedDB: sin conexión después.
        cacheMethod: 'write',
      });
    })();
    workerPromise.catch(() => {
      workerPromise = null;
    });
  }
  return workerPromise;
}

/// Abre un PDF (bytes). Resuelve a `{ id, pages }`.
async function pdfOpen(bytes) {
  const pdfjs = globalThis.pdfjsLib;
  if (!pdfjs) throw new Error('pdf.js no está cargado');
  const doc = await pdfjs.getDocument({ data: bytes.slice() }).promise;
  const id = nextId++;
  docs.set(id, doc);
  return { id, pages: doc.numPages };
}

/// Página [index] (desde 0) como PNG. Escala 2 ≈ 150 ppp en A4: suficiente
/// para tesseract sin disparar la memoria.
async function pdfRenderPng(id, index, cita = "") {
  const doc = docs.get(id);
  if (!doc) throw new Error(`PDF ${id} no abierto`);
  const page = await doc.getPage(index + 1);
  const viewport = page.getViewport({ scale: 2 });
  const canvas = document.createElement('canvas');
  canvas.width = Math.ceil(viewport.width);
  canvas.height = Math.ceil(viewport.height);
  const ctx = canvas.getContext('2d');
  ctx.fillStyle = '#fff';
  ctx.fillRect(0, 0, canvas.width, canvas.height);
  await page.render({ canvasContext: ctx, viewport }).promise;
  // Marca únicamente líneas que aparecen en el fragmento recuperado.
  if (cita && page.rotate === 0) {
    const normalizar = t => t.normalize('NFKC').replace(/\s+/g, ' ').trim().toLowerCase();
    const texto = normalizar(cita);
    const contenido = await page.getTextContent();
    ctx.fillStyle = 'rgba(115, 115, 115, .29)';
    ctx.globalCompositeOperation = 'multiply';
    for (const it of contenido.items) {
      if (!it.str || !it.transform || !it.width) continue;
      const linea = normalizar(it.str);
      if (linea.length < 12 || !texto.includes(linea)) continue;
      const m = globalThis.pdfjsLib.Util.transform(viewport.transform, it.transform);
      if (Math.abs(m[1]) > 0.01) continue;
      const h = Math.hypot(m[2], m[3]);
      ctx.fillRect(m[4]-2, m[5]-h*.86, it.width*viewport.scale+4, h*1.14);
    }
  }
  page.cleanup();
  const blob = await new Promise((r) => canvas.toBlob(r, 'image/png'));
  canvas.width = canvas.height = 0; // liberar memoria del canvas
  return new Uint8Array(await blob.arrayBuffer());
}

/// Palabras de la página [index] (desde 0) con su posición, en JSON. Lo usa la
/// importación en web (la maquetación la hace `pdf_maquetacion.dart`, igual que
/// en nativo): pdf.js trabaja en su worker, así que la interfaz no se congela.
async function pdfPageWords(id, index) {
  const doc = docs.get(id);
  if (!doc) throw new Error(`PDF ${id} no abierto`);
  const page = await doc.getPage(index + 1);
  const vista = page.getViewport({ scale: 1 });
  const content = await page.getTextContent();
  const negritas = new Map();
  const negrita = (f) => {
    if (!negritas.has(f)) {
      let n = '';
      try {
        n = page.commonObjs.has(f) ? page.commonObjs.get(f)?.name ?? '' : '';
      } catch (_) { /* fuente sin cargar */ }
      negritas.set(f, /bold|black|heavy|semib|demi/i.test(n) ? 1 : 0);
    }
    return negritas.get(f);
  };
  // Los nombres de las fuentes solo se conocen tras leer los operadores.
  try { await page.getOperatorList(); } catch (_) { /* sin negritas */ }
  const p = [];
  for (const it of content.items) {
    if (typeof it.str !== 'string' || !it.str.trim()) continue;
    const m = globalThis.pdfjsLib.Util.transform(vista.transform, it.transform);
    const cuerpo = Math.hypot(m[2], m[3]) || it.height || 10;
    const n = negrita(it.fontName);
    // Un item es un trozo de línea: se reparte su ancho entre sus palabras.
    const total = it.str.length;
    for (const w of it.str.matchAll(/\S+/g)) {
      p.push([
        w[0], m[4] + it.width * w.index / total, m[5] - cuerpo * 0.8,
        it.width * w[0].length / total, cuerpo, cuerpo, n,
      ]);
    }
  }
  page.cleanup();
  return JSON.stringify({ w: vista.width, h: vista.height, p });
}

async function pdfClose(id) {
  const doc = docs.get(id);
  docs.delete(id);
  if (doc) await doc.destroy();
}

/// Texto reconocido en una imagen PNG.
async function recognize(pngBytes) {
  const w = await worker();
  const blob = new Blob([pngBytes], { type: 'image/png' });
  const { data } = await w.recognize(blob);
  return data?.text ?? '';
}

globalThis.vierordtOcr = { pdfOpen, pdfRenderPng, pdfPageWords, pdfClose, recognize };

// Las copias no se mezclan con modelos ni usan nombres aportados por los documentos.
async function originales(create) {
  return (await navigator.storage.getDirectory()).getDirectoryHandle('lili-pdf', {create});
}
function clave(id) {
  if (!/^[0-9a-f-]{36}$/.test(id)) throw new Error('Identificador de PDF inválido');
  return id;
}
globalThis.liliPdf = {
  async guardar(bytes) {
    const dir = await originales(true);
    const id = crypto.randomUUID();
    const f = await dir.getFileHandle(id, {create:true});
    try {
      const writer = await f.createWritable();
      await writer.write(bytes);
      await writer.close();
      return id;
    } catch (error) {
      await dir.removeEntry(id).catch(()=>{});
      throw error;
    }
  },
  async leer(id) {
    const f = await (await originales(false)).getFileHandle(clave(id));
    return new Uint8Array(await (await f.getFile()).arrayBuffer());
  },
  async borrar(id) {
    try { await (await originales(false)).removeEntry(clave(id)); }
    catch (error) { if (error.name !== 'NotFoundError') throw error; }
  },
};
