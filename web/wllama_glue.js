// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// web/wllama_glue.js
//
// Puente JS entre Vierordt (Flutter web) y **wllama** (llama.cpp compilado a
// WebAssembly, que lee el MISMO fichero GGUF que el motor nativo). Expone una
// API mínima y estable en `globalThis.vierordt` a la que se enlaza
// `web_llama_engine.dart` con `dart:js_interop`.
//
// TODO lo específico de la versión de wllama vive AQUÍ, para que ajustarlo no
// toque el código Dart.
//
// ── Versión ────────────────────────────────────────────────────────────────
// Escrito contra **@wllama/wllama 4.1.0**, la versión vendorizada en
// `web/wllama/` (idéntica byte a byte a la de `node_modules`). La versión
// anterior de este fichero estaba escrita contra la API de wllama **2.x** y era
// incompatible en los tres puntos que usaba (ver `docs/17-plan-dropgguf.md` §4):
//
//   1. `pathConfig` sin la clave `default`, que `loadModel` EXIGE
//      (`src/wllama.ts:471-476` lanza `'"default" is missing from pathConfig'`),
//      y apuntando a `single-thread/`/`multi-thread/`: rutas que en 3.x ya no
//      existen, porque hay un único `.wasm` unificado.
//   2. `createCompletion(prompt, opts)` con dos argumentos. En 3.x la API es
//      compatible con OpenAI y toma UN objeto:
//      `{ prompt, stream: true, onData, max_tokens, temperature, stop, … }`.
//   3. `stop()` como no-op "porque wllama no expone abort". Sí lo expone:
//      `RawCompletionParams.abortSignal?: AbortSignal`.
//
// ── Memoria (requisito duro) ───────────────────────────────────────────────
// Los bytes de un GGUF (2–8 GB) **nunca** deben cruzar el heap de JS/Dart. Por
// eso este puente:
//   - guarda los `File` del drag & drop en un registro JS y entrega a Dart solo
//     un token (`registerFile`), y
//   - escribe a OPFS desde `file.stream()` (un `ReadableStream`), sin
//     materializar el fichero (`importFile`).
// `Blob`/`File` son handles perezosos: pasarlos a `wllama.loadModel([blob])` no
// copia el contenido.
//
// ── Multihilo ──────────────────────────────────────────────────────────────
// wllama 3.x detecta el soporte en runtime (`isSupportMultiThread()`, sonda de
// `SharedArrayBuffer`) y **degrada a un hilo** si no hay aislamiento
// cross-origin, en vez de fallar. Con COOP/COEP (ver `web/_headers`) usa varios
// hilos; sin ellas funciona, más lento. `n_threads` se fija en `loadNow` (todos
// los núcleos menos uno): la heurística de wllama (la mitad) dejaba el prefill
// al doble de tiempo.

import { CacheManager, Wllama } from './wllama/esm/index.js';

// ── Almacén de modelos: SOLO OPFS ───────────────────────────────────────────
// wllama (3.5.1 y 4.x) guarda los ficheros de Hugging Face (con sha256) en el almacén
// «Cross-Origin Storage» del navegador cuando existe (Chrome Android reciente),
// pero al listarlos solo mira OPFS: la descarga terminaba y la carga fallaba
// siempre con «Model file not found» (visto en un móvil real; Chromium de
// escritorio no tiene esa API y no lo reproduce). Se desactiva esa vía: todo
// se guarda y se busca en OPFS. Una sola instancia para todo el puente.
function crearAlmacen() {
  const cm = new CacheManager();
  if (cm.sb && cm.sb.cos) cm.sb.cos = { isSupported: () => false };
  return cm;
}
const ALMACEN = crearAlmacen();
const OPCIONES_WLLAMA = { allowOffline: true, cacheManager: ALMACEN };

/// Ruta del único `.wasm` vendorizado. La clave `default` es obligatoria en 3.x.
const CONFIG_PATHS = {
  default: './wllama/esm/wasm/wllama.wasm',
};

/// Build «compat» de wllama 4 (Asyncify, sin relaxed SIMD): la necesitan Safari
/// y iOS, que no tienen JSPI. wllama la descargaría de jsDelivr; aquí se sirve
/// junto a la app (`web/wllama/compat/`, paquete @wllama/wllama-compat) para
/// que funcione sin conexión y dentro de la CSP.
const CONFIG_COMPAT = { wasm: './wllama/compat/wllama.wasm' };

/// Única forma de crear el motor: misma ruta del `.wasm`, mismo almacén y la
/// build compat local.
function crearWllama() {
  const w = new Wllama(CONFIG_PATHS, OPCIONES_WLLAMA);
  w.setCompat(CONFIG_COMPAT);
  return w;
}

/// Prefijo de las URL sintéticas con las que se identifica en OPFS un modelo que
/// el usuario aportó desde su disco. wllama identifica cada modelo cacheado por
/// `metadata.originalURL`, así que necesita una URL estable; al no ser una URL
/// real, nunca se invoca `Model.refresh()` sobre estos modelos.
const LOCAL_URL_PREFIX = 'local://';

let wllama = null;
/// AbortController de la generación en curso (`null` si no hay ninguna).
let currentAbort = null;
/// Registro de `File` pendientes: token -> File. Los bytes se quedan aquí.
const fileRegistry = new Map();
let nextToken = 1;

// ───────────────────────────── Ficheros ─────────────────────────────────────

/// Registra un `File` y devuelve el descriptor que ve Dart. Los bytes NO se
/// leen: solo se retiene la referencia.
function registerFile(file) {
  const token = `f${nextToken++}`;
  fileRegistry.set(token, file);
  return { token, name: file.name, size: file.size };
}

/// Contenido de un documento soltado (no de un modelo: esos van a OPFS por
/// streaming). Libera la referencia.
async function leerFichero(token) {
  const file = fileRegistry.get(token);
  if (!file) throw new Error('Fichero no encontrado');
  fileRegistry.delete(token);
  return new Uint8Array(await file.arrayBuffer());
}

/// Firma de un fichero GGUF: los cuatro primeros bytes son 'GGUF'.
const GGUF_MAGIC = [0x47, 0x47, 0x55, 0x46];

/// Comprueba que [blob] empieza por la firma GGUF y lanza un error legible si no.
///
/// ⚠️ Esta comprobación **no es defensiva de más**: wllama 3.5.1 acepta un
/// fichero inválido sin rechazar. Verificado en Chromium con un fichero de bytes
/// aleatorios: llama.cpp registra en consola
///
///   gguf_init_from_reader: invalid magic characters: '?TL?', expected 'GGUF'
///   llama_model_load: error loading model
///
/// pero `loadModel()` **resuelve** y `isModelLoaded()` devuelve `true`. El fallo
/// solo aparece en la primera generación, como un
/// `RangeError: Invalid typed array length: 1163217991` (basura interpretada como
/// longitud) que no dice nada al usuario. Peor aún: sin esta comprobación se
/// copiarían varios GB a OPFS antes de descubrirlo.
///
/// Leer 4 bytes de un `Blob`/`File` es gratis: no materializa el fichero.
async function assertGgufMagic(blob, nombre) {
  const head = new Uint8Array(await blob.slice(0, 4).arrayBuffer());
  const ok =
    head.length === 4 && GGUF_MAGIC.every((b, i) => head[i] === b);
  if (!ok) {
    const visto = Array.from(head)
      .map((b) => b.toString(16).padStart(2, '0'))
      .join(' ');
    throw new Error(
      `"${nombre}" no es un archivo GGUF: sus primeros bytes son [${visto}] ` +
        `en lugar de la firma "GGUF". Comprueba que el fichero está completo y ` +
        `que no es otro formato (safetensors, PyTorch…).`
    );
  }
}

/// Abre el selector de ficheros del navegador y registra lo elegido.
/// Devuelve `null` si el usuario cancela.
async function pickFile(accept) {
  // `<input type=file>` funciona en todos los navegadores y entrega el objeto
  // `File` tal cual, que es lo único que necesitamos (nunca sus bytes).
  const input = document.createElement('input');
  input.type = 'file';
  input.accept = accept;
  input.style.display = 'none';
  document.body.appendChild(input);
  try {
    const file = await new Promise((resolve) => {
      input.addEventListener('change', () => resolve(input.files?.[0] ?? null), {
        once: true,
      });
      // `cancel` no se dispara en todos los navegadores. Como respaldo, el
      // regreso del foco a la ventana sin selección se trata como cancelación.
      input.addEventListener('cancel', () => resolve(null), { once: true });
      window.addEventListener(
        'focus',
        () => setTimeout(() => resolve(input.files?.[0] ?? null), 300),
        { once: true }
      );
      input.click();
    });
    return file ? registerFile(file) : null;
  } finally {
    input.remove();
  }
}

/// Instala los listeners de drag & drop en la ventana. Cada fichero soltado cuya
/// extensión esté en [extensions] se registra y se notifica a [onDrop] con su
/// descriptor. Se llama una sola vez desde Dart.
function installDropTarget(extensions, onDrop) {
  const exts = extensions.map((e) => e.toLowerCase());
  const matches = (name) => exts.some((e) => name.toLowerCase().endsWith(e));

  // `dragover` DEBE cancelarse: si no, el navegador abre el fichero soltado en
  // la pestaña y descarta la aplicación.
  const prevent = (ev) => {
    ev.preventDefault();
    ev.stopPropagation();
  };
  window.addEventListener('dragover', prevent);
  window.addEventListener('drop', (ev) => {
    prevent(ev);
    const files = Array.from(ev.dataTransfer?.files ?? []);
    for (const file of files) {
      if (matches(file.name)) onDrop(registerFile(file));
    }
  });
}

// ─────────────────────── Almacén OPFS (vía wllama) ──────────────────────────
//
// No se reimplementa OPFS: wllama ya trae `CacheManager` sobre
// `OPFSBackend`, con escritura por `ReadableStream` y listado de lo cacheado.
// Envolverlo es menos código y es el único camino que escala a varios GB.

/// Instancia auxiliar para acceder a los gestores de caché/modelos sin tener un
/// modelo cargado. Construir `Wllama` no inicializa el WASM (eso ocurre en
/// `loadModel`), así que es barato.
function managers() {
  const w = wllama ?? crearWllama();
  return { cache: w.cacheManager, models: w.modelManager };
}

/// Importa a OPFS el fichero registrado como [token], **por streaming**.
/// Devuelve `{ locator, name, size }`, con el que después se carga.
async function importFile(token, onProgress) {
  const file = fileRegistry.get(token);
  if (!file) throw new Error(`token de fichero desconocido: ${token}`);

  // Se valida ANTES de escribir: rechazar aquí evita copiar varios GB a OPFS
  // para descubrir el problema en la primera generación.
  await assertGgufMagic(file, file.name);

  const { cache } = managers();
  const url = `${LOCAL_URL_PREFIX}${file.name}-${file.size}`;
  const key = await cache.getNameFromURL(url);

  // Progreso sin bufferizar: se cuenta lo que pasa por el stream.
  let written = 0;
  const counted = file.stream().pipeThrough(
    new TransformStream({
      transform(chunk, controller) {
        written += chunk.byteLength;
        if (onProgress) onProgress(written, file.size);
        controller.enqueue(chunk);
      },
    })
  );

  // `Model.validate()` exige `metadata.originalSize === tamaño real` y la
  // identidad del modelo es `metadata.originalURL`; con estos valores el modelo
  // aparece en `listStored()` y valida como VALID.
  await cache.write(key, counted, {
    etag: `local-${file.size}`,
    originalSize: file.size,
    originalURL: url,
  });

  fileRegistry.delete(token); // ya está en OPFS: liberar la referencia
  return { locator: url, name: file.name, size: file.size };
}

/// Modelos válidos ya presentes en OPFS, para la auto-detección al arrancar.
async function listStored() {
  const { models } = managers();
  // Los de embeddings e imágenes viven en el mismo OPFS pero no son de chat.
  const found = (await models.getModels()).filter((m) => !esAuxiliar(m.url));
  return found.map((m) => ({
    locator: m.url,
    name: m.url.startsWith(LOCAL_URL_PREFIX)
      ? m.url.slice(LOCAL_URL_PREFIX.length).replace(/-\d+$/, '')
      : m.url.split('/').pop(),
    size: m.size,
  }));
}

/// Primeros [maximo] bytes de un modelo de OPFS (cabecera del GGUF).
async function cabecera(locator, maximo) {
  const { models } = managers();
  const m = (await models.getModels()).find((x) => x.url === locator);
  if (!m) throw new Error(`modelo no encontrado en OPFS: ${locator}`);
  const shards = await m.open();
  return new Uint8Array(await shards[0].slice(0, maximo).arrayBuffer());
}

/// Elimina de OPFS el modelo identificado por [locator].
async function deleteStored(locator) {
  const { cache } = managers();
  await cache.delete(locator);
}

// ───────────────────────────── Inferencia ───────────────────────────────────

async function disposeWllama() {
  if (!wllama) return;
  try {
    await wllama.exit();
  } catch (_) {
    // `exit()` no falla si no había modelo; y si falla por otro motivo, tampoco
    // debe impedir cargar el siguiente.
  }
  wllama = null;
}

// ─────────────────────────── Descargas robustas ─────────────────────────────
//
// Probado en un móvil (Chrome Android): la descarga del modelo de embeddings
// falló con «TypeError: Error in input stream» (la red o el navegador
// cortaron el flujo) y la del modelo de chat terminó con «Model file not
// found» (wllama no encontró en OPFS lo que acababa de bajar) mientras la otra
// descarga corría a la vez. Por eso:
//   · las descargas van de UNA en UNA (cola);
//   · un corte de red se reintenta hasta 3 veces;
//   · se pide almacenamiento persistente y se comprueba el espacio libre.

let colaDescargas = Promise.resolve();

function enCola(fn) {
  const r = colaDescargas.then(fn, fn);
  colaDescargas = r.catch(() => {});
  return r;
}

async function prepararAlmacen(url) {
  try {
    await navigator.storage?.persist?.();
  } catch (_) {}
  try {
    const est = await navigator.storage?.estimate?.();
    if (!est || !est.quota) return;
    const r = await fetch(url, { method: 'HEAD' });
    const tam = Number(
      r.headers.get('x-linked-size') || r.headers.get('content-length') || 0
    );
    const libre = est.quota - (est.usage || 0);
    if (tam > 0 && libre < tam * 1.05) {
      const mb = (n) => Math.round(n / 1048576);
      throw new Error(
        `No hay espacio para el modelo: necesita ${mb(tam)} MB y el ` +
          `navegador deja ${mb(libre)} MB. Libera espacio en el teléfono o ` +
          `elige un modelo más pequeño.`
      );
    }
  } catch (e) {
    if (String(e?.message ?? '').startsWith('No hay espacio')) throw e;
    // Sin HEAD o sin estimación: se intenta igual.
  }
}

// Descarga REANUDABLE a OPFS, hecha aquí y no por wllama. Visto en Firefox
// Android (diagnóstico del navegador): la descarga de wllama se cortó hacia
// los 480 MB de 1,1 GB sin avisar, sin escribir los metadatos, y la carga
// fallaba con «Model file not found». El espacio sobraba (119 GB) y la prueba
// de escritura de 2 GB pasó: era la conexión. Aquí cada corte se reanuda con
// `Range` desde el último byte escrito, y lo que ya estaba a medias en OPFS se
// aprovecha.

async function descargarAOpfs(url, onProgress) {
  const clave = await ALMACEN.getNameFromURL(url);
  const raiz = await navigator.storage.getDirectory();
  const dir = await raiz.getDirectoryHandle('cache', { create: true });
  const h = await dir.getFileHandle(clave, { create: true });

  let escritos = (await h.getFile()).size;
  let total = null;
  let fallosSeguidos = 0;
  for (;;) {
    const antes = escritos;
    let w = null;
    try {
      const r = await fetch(url, {
        headers: escritos > 0 ? { Range: `bytes=${escritos}-` } : {},
      });
      if (r.status === 416 && escritos > 0) {
        // Ya estaba entero.
        total = escritos;
        break;
      }
      if (!r.ok) throw new Error(`HTTP ${r.status} al descargar ${url}`);
      const cr = r.headers.get('content-range'); // bytes a-b/TOTAL
      if (r.status === 206 && cr) {
        total = Number(cr.split('/')[1]) || total;
      } else {
        // Sin soporte de rangos: se empieza de cero.
        escritos = 0;
        const cl = Number(r.headers.get('content-length') || 0);
        // Con compresión, content-length no es el tamaño real: no se usa.
        total = r.headers.get('content-encoding') ? null : cl || null;
      }
      w = await h.createWritable({ keepExistingData: escritos > 0 });
      if (escritos > 0) await w.seek(escritos);
      else await w.truncate(0);
      const lector = r.body.getReader();
      for (;;) {
        const { done, value } = await lector.read();
        if (done) break;
        await w.write(value);
        escritos += value.byteLength;
        if (onProgress) onProgress({ loaded: escritos, total: total || escritos });
      }
      await w.close();
      w = null;
      if (total == null || escritos >= total) break;
      throw new Error(`descarga cortada en ${escritos} de ${total} bytes`);
    } catch (e) {
      if (w) {
        // Cerrar CONFIRMA lo escrito: el siguiente intento sigue desde ahí.
        try {
          await w.close();
          escritos = (await h.getFile()).size;
        } catch (_) {}
      }
      if (String(e?.message ?? '').startsWith('HTTP 4')) throw e;
      fallosSeguidos = escritos > antes ? 1 : fallosSeguidos + 1;
      anotarError(`descarga ${url} (en ${escritos} bytes)`, e);
      if (fallosSeguidos > 5) throw e;
      await new Promise((ok) => setTimeout(ok, 1500 * fallosSeguidos));
    }
  }
  if (total != null && escritos !== total) {
    throw new Error(`descarga incompleta: ${escritos} de ${total} bytes`);
  }
  // Metadatos con el tamaño REAL: `Model.validate()` exige que coincidan.
  await ALMACEN.writeMetadata(clave, {
    originalURL: url,
    originalSize: escritos,
    etag: `vierordt-${escritos}`,
  });
}

/// Descarga (si hace falta) y carga. [crear] devuelve una instancia NUEVA de
/// wllama.
async function descargarYCargar(url, crear, params) {
  return enCola(async () => {
    const { progressCallback, ...resto } = params;
    let w = await crear();
    let modelo = (await w.modelManager.getModels()).find((m) => m.url === url);
    if (!modelo) {
      await prepararAlmacen(url);
      await descargarAOpfs(url, progressCallback);
      modelo = (await w.modelManager.getModels()).find((m) => m.url === url);
    }
    if (!modelo) {
      throw new Error(
        'El navegador no guardó el modelo descargado. Abre Ajustes → ' +
          'Diagnóstico del navegador y envía una captura.'
      );
    }
    try {
      await w.loadModel(modelo, resto);
    } catch (e) {
      try {
        await w.exit();
      } catch (_) {}
      throw e;
    }
    return w;
  });
}

/// Carga el modelo de [locator]: una URL `local://` ya importada a OPFS, o una
/// URL http servida junto a la app. Devuelve `true` si quedó cargado.
// Las cargas van EN COLA: cada una descarta el modelo anterior, así que dos a la
// vez (la autocarga del arranque y "Instalar" del catálogo) dejaban la instancia
// global sin modelo y la generación fallaba con un `RangeError` opaco
// ("Invalid typed array length: 1163217991" = cabecera GLUE). Reproducido en
// Chromium.
let loadQueue = Promise.resolve();
function load(locator, nCtx, nThreads) {
  const run = loadQueue.then(() => loadNow(locator, nCtx, nThreads));
  run.catch((e) => anotarError('cargar ' + locator, e));
  loadQueue = run.catch(() => {});
  return run;
}

/// Comprueba, ANTES de descartar el modelo actual, que una URL http(s) responde
/// y apunta a un GGUF (4 bytes por rango). Sin esto, una carga que iba a fallar
/// (p. ej. la autocarga de `models/model.gguf`, 404 en producción) destruía el
/// modelo ya cargado. Cubre además la firma GGUF en las cargas por URL
/// (`docs/17` §4.9), que antes solo se validaba al importar a OPFS.
async function assertRemoteGguf(url) {
  const res = await fetch(url, { headers: { Range: 'bytes=0-3' } });
  if (!res.ok) throw new Error(`no se pudo leer ${url}: HTTP ${res.status}`);
  const head = new Uint8Array(await res.arrayBuffer()).slice(0, 4);
  const magic = String.fromCharCode(...head);
  if (magic !== 'GGUF') {
    throw new Error(`${url} no es un modelo GGUF (firma "${magic}")`);
  }
}

async function loadNow(locator, nCtx, nThreads) {
  if (!locator.startsWith(LOCAL_URL_PREFIX)) {
    await assertRemoteGguf(new URL(locator, document.baseURI).href);
  }
  await disposeWllama();
  wllama = crearWllama();

  // Hilos: wllama usa por defecto la MITAD de los núcleos. Medido en Chromium
  // (Qwen 0.5B, prompt de ~700 tokens): 1 hilo 240 s, 2 hilos 120 s, 3 hilos
  // 80 s; el prefill escala casi lineal. Se dejan todos menos uno (para la UI),
  // con tope 8. Sin aislamiento COOP/COEP wllama ignora esto y usa 1 hilo.
  const cores = navigator.hardwareConcurrency || 2;
  const params = {
    n_ctx: nCtx,
    n_threads: nThreads > 0 ? nThreads : Math.max(1, Math.min(8, cores - 1)),
    n_batch: 512,
  };

  if (locator.startsWith(LOCAL_URL_PREFIX)) {
    // Modelo en OPFS: se abre como `Model`, cuyos shards son Blobs (handles
    // perezosos, sin copiar el contenido a memoria).
    const found = await wllama.modelManager.getModels();
    const model = found.find((m) => m.url === locator);
    if (!model) throw new Error(`modelo no encontrado en OPFS: ${locator}`);

    // Segunda comprobación de la firma: cubre lo escrito por versiones
    // anteriores del puente (cuando no se validaba al importar) y una escritura
    // interrumpida. Son 4 bytes.
    const shards = await model.open();
    if (shards.length > 0) {
      await assertGgufMagic(shards[0], locator);
    }

    await wllama.loadModel(model, params);
  } else {
    // URL remota o servida junto a la app: wllama descarga y cachea en OPFS
    // (en cola, con reintentos: ver «Descargas robustas»).
    await disposeWllama();
    wllama = await descargarYCargar(
      new URL(locator, document.baseURI).href,
      () => crearWllama(),
      {
        ...params,
        progressCallback: ({ loaded, total }) =>
          globalThis.vierordt.alDescargar?.(loaded, total),
      }
    );
  }

  return typeof wllama.isModelLoaded === 'function'
    ? wllama.isModelLoaded()
    : true;
}

/// La última respuesta se acabó por falta de sitio.
let cortada = false;

/// Genera a partir de [prompt] invocando `onToken(texto)` por cada fragmento.
/// Resuelve al texto completo. Cancelable con [stop].
async function complete(
  prompt,
  nPredict,
  temp,
  penaltyRepeat,
  penaltyLastN,
  stopSeqs,
  onToken,
  gramatica,
  reutilizar = null
) {
  if (!wllama) throw new Error('wllama: no hay modelo cargado');

  const control = new AbortController();
  currentAbort = control;
  let full = '';
  cortada = false;
  try {
    await wllama.createCompletion({
      prompt,
      stream: true,
      // El motor ya reutiliza prefijos. El ensayo de Chromium también
      // mide los dos ajustes explícitos, sin imponerlos en producción.
      ...(reutilizar === null ? {} : { cache_prompt: reutilizar }),
      // Las secuencias de parada las aplica wllama; la versión anterior las
      // buscaba a mano en el texto acumulado y luego recortaba la cola.
      stop: stopSeqs,
      max_tokens: nPredict,
      temperature: temp,
      penalty_repeat: penaltyRepeat,
      penalty_last_n: penaltyLastN,
      // GBNF: el motor no deja salir nada que no encaje.
      ...(gramatica ? { grammar: gramatica } : {}),
      abortSignal: control.signal,
      onData: (chunk) => {
        if (control.signal.aborted) return;
        if (chunk?.choices?.[0]?.finish_reason === 'length') cortada = true;
        const text = chunk?.choices?.[0]?.text ?? '';
        if (!text) return;
        full += text;
        if (onToken) onToken(text);
      },
    });
  } catch (e) {
    // Una cancelación deliberada no es un error: se devuelve lo generado hasta
    // ese punto, que la UI ya ha ido pintando.
    if (!control.signal.aborted) throw e;
  } finally {
    if (currentAbort === control) currentAbort = null;
  }
  return full;
}

/// Aborta la generación en curso. A diferencia de la versión anterior (un no-op
/// que dejaba el WASM quemando CPU hasta agotar `max_tokens`), esto detiene el
/// cómputo de verdad.
function stop() {
  currentAbort?.abort();
}

/// Plantilla de chat Jinja incrustada en el GGUF, o `null` si no la trae.
/// Permite formatear el prompt como espera CADA modelo, en vez de asumir el
/// ChatML de Qwen. Lo consume el `PromptBuilder` de la fase 2.
function chatTemplate() {
  if (!wllama) return null;
  try {
    return wllama.getChatTemplate();
  } catch (_) {
    return null;
  }
}

/// Descarga el modelo de memoria (el fichero sigue en OPFS).
async function unload() {
  stop();
  await disposeWllama();
}

// ───────────────────────────── Embeddings ───────────────────────────────────
//
// Segunda instancia de wllama, solo para el modelo de EMBEDDINGS
// (multilingual-e5-small): la búsqueda por significado en los documentos. Va
// aparte para no tocar el modelo de chat cargado. Se identifica por la URL.

const EMBED_MARKS = ['multilingual-e5', 'embeddinggemma'];
/// Modelo que lee imágenes (dos ficheros: GGUF y proyector). Tampoco es de chat.
const VISION_MARK = 'PaddleOCR-VL-1.8';
let embedder = null;
let embedLoading = null;

function esAuxiliar(url) {
  return (
    typeof url === 'string' &&
    (EMBED_MARKS.some((m) => url.includes(m)) || url.includes(VISION_MARK))
  );
}

/// ¿Está el modelo de [url] ya en OPFS? (arranque sin red)
async function embedCached(url) {
  const { models } = managers();
  const abs = new URL(url, document.baseURI).href;
  return (await models.getModels()).some((m) => m.url === abs);
}

/// Descarga (o abre desde OPFS) y carga el modelo de embeddings. Resuelve a la
/// dimensión del vector. `onProgress(recibidos, total)`.
function embedLoad(url, onProgress) {
  const abs = new URL(url, document.baseURI).href;
  if (embedder?.url === abs) return Promise.resolve(embedder.dim);
  if (embedLoading) return embedLoading;
  embedLoading = (async () => {
    const w = await descargarYCargar(abs, () => crearWllama(), {
      n_ctx: 512,
      n_batch: 512,
      n_ubatch: 512,
      embeddings: true,
      // Hasta 4 hilos (siempre uno libre para la interfaz). Medido en
      // Chromium, 32 fragmentos: 2 hilos 8,8 s, 3 hilos 5,8 s. La indexación y
      // el chat casi nunca coinciden, así que no compiten por los núcleos.
      n_threads: Math.max(1, Math.min(4, (navigator.hardwareConcurrency || 2) - 1)),
      progressCallback: ({ loaded, total }) => {
        if (onProgress) onProgress(loaded, total || loaded);
      },
    });
    const probe = await embedRaw(w, 'query: hola');
    await embedFree();
    embedder = { w, url: abs, dim: probe.length };
    return embedder.dim;
  })();
  embedLoading.catch((e) => anotarError('embeddings ' + url, e)).finally(() => {
    embedLoading = null;
  });
  return embedLoading;
}

/// Suelta el modelo de embeddings cargado.
async function embedFree() {
  const w = embedder?.w;
  embedder = null;
  try {
    await w?.exit();
  } catch (_) {}
}

// e5 tiene un contexto de 512 tokens: un texto más largo (una pregunta
// pegada entera) puede devolver un embedding vacío. ~1400 caracteres caben.
const EMBED_MAX_CHARS = 1400;

// Los embeddings van EN FILA, de uno en uno. wllama recoge el resultado
// sondeando el worker («get_result»); con dos `createEmbedding` a la vez sobre
// la misma instancia (re-indexado de PDFs + activación o pregunta) uno puede
// llevarse el resultado del otro y el segundo vuelve sin nada: «embedding
// vacío», visto en Firefox Android. Si aun así llega vacío, se reintenta.
let colaEmbed = Promise.resolve();

function embedRaw(w, text) {
  const r = colaEmbed.then(() => embedUno(w, text));
  colaEmbed = r.catch(() => {});
  return r;
}

async function embedUno(w, text) {
  const entrada = String(text).slice(0, EMBED_MAX_CHARS);
  for (let intento = 1; ; intento++) {
    const r = await w.createEmbedding({ input: entrada });
    const v = r?.data?.[0]?.embedding ?? r?.embedding ?? r;
    if (v && v.length) {
      let n = 0;
      for (const x of v) n += x * x;
      n = Math.sqrt(n) || 1;
      return Array.from(v, (x) => x / n);
    }
    if (intento >= 3) throw new Error('wllama: embedding vacío');
    await new Promise((ok) => setTimeout(ok, 150 * intento));
  }
}

/// Vector normalizado L2 de [text].
async function embed(text) {
  if (!embedder) throw new Error('modelo de embeddings no cargado');
  return embedRaw(embedder.w, text);
}

// ───────────────────────────── Leer imágenes ────────────────────────────────
//
// Otra instancia de wllama con el modelo de visión y su proyector. Ocupa más
// de 1 GB: se carga para leer y `visionFree` la suelta al acabar.

let vision = null;
let visionCargando = null;

/// ¿Están en OPFS los dos ficheros?
async function visionCached(url, mmproj) {
  const { models } = managers();
  const hay = (await models.getModels()).map((m) => m.url);
  return hay.includes(url) && hay.includes(mmproj);
}

/// Descarga los que falten, sin cargarlos. `onProgress(recibidos, total)` va
/// fichero a fichero.
async function visionInstall(url, mmproj, onProgress) {
  for (const u of [url, mmproj]) {
    await enCola(async () => {
      const { models } = managers();
      if ((await models.getModels()).some((m) => m.url === u)) return;
      await prepararAlmacen(u);
      await descargarAOpfs(u, ({ loaded, total }) => onProgress?.(loaded, total));
    });
  }
}

function visionLoad(url, mmproj) {
  if (vision) return Promise.resolve();
  if (visionCargando) return visionCargando;
  visionCargando = (async () => {
    const { models } = managers();
    const lista = await models.getModels();
    const blobs = [];
    for (const u of [url, mmproj]) {
      const m = lista.find((x) => x.url === u);
      if (!m) throw new Error('falta un fichero del modelo que lee imágenes');
      blobs.push(...(await m.open()));
    }
    const w = crearWllama();
    try {
      await w.loadModel(blobs, {
        n_ctx: 4096,
        n_batch: 512,
        n_threads: Math.max(1, Math.min(8, (navigator.hardwareConcurrency || 2) - 1)),
      });
    } catch (e) {
      try {
        await w.exit();
      } catch (_) {}
      throw e;
    }
    vision = w;
  })();
  visionCargando.catch((e) => anotarError('modelo de imágenes', e)).finally(() => {
    visionCargando = null;
  });
  return visionCargando;
}

/// Lo que dice la imagen [bytes] (PNG o JPEG). [tarea]: «OCR:», «Table
/// Recognition:»…
async function visionRead(bytes, tarea, maxTokens) {
  if (!vision) throw new Error('modelo que lee imágenes no cargado');
  const data = bytes.buffer.slice(bytes.byteOffset, bytes.byteOffset + bytes.byteLength);
  const r = await vision.createChatCompletion({
    messages: [
      { role: 'user', content: [{ type: 'image', data }, { type: 'text', text: tarea }] },
    ],
    max_tokens: maxTokens,
    temperature: 0,
  });
  return r?.choices?.[0]?.message?.content ?? '';
}

async function visionFree() {
  const w = vision;
  vision = null;
  try {
    await w?.exit();
  } catch (_) {}
}

// ──────────────────────── Diagnóstico del navegador ─────────────────────────
//
// Pantalla «Diagnóstico del navegador» (Ajustes, solo web): qué espacio da el
// navegador, si concedió almacenamiento persistente, qué hay de verdad en OPFS
// y los últimos errores de descarga/carga. Sirve para investigar fallos que
// solo pasan en un navegador concreto (Firefox Android) sin conectar el
// dispositivo: el usuario envía una captura. Nada sale del dispositivo.

const CLAVE_ERRORES = 'vierordt-errores';

function anotarError(contexto, e) {
  try {
    const lista = JSON.parse(localStorage.getItem(CLAVE_ERRORES) || '[]');
    lista.unshift({
      cuando: new Date().toISOString(),
      contexto: String(contexto).slice(0, 200),
      error: String(e?.message ?? e).slice(0, 500),
      tipo: e?.name ?? null,
    });
    localStorage.setItem(CLAVE_ERRORES, JSON.stringify(lista.slice(0, 10)));
  } catch (_) {}
}

async function listarOpfs(dir, ruta, salida) {
  for await (const [nombre, h] of dir.entries()) {
    const r = ruta ? `${ruta}/${nombre}` : nombre;
    if (h.kind === 'directory') {
      await listarOpfs(h, r, salida);
    } else {
      try {
        salida.push({ ruta: r, bytes: (await h.getFile()).size });
      } catch (e) {
        salida.push({ ruta: r, bytes: -1, error: String(e?.message ?? e) });
      }
    }
  }
}

/// Estado del almacenamiento del navegador, como JSON.
async function diagnostico() {
  const d = {
    navegador: navigator.userAgent,
    nucleos: navigator.hardwareConcurrency ?? null,
    memoriaGB: navigator.deviceMemory ?? null,
    aislado: !!globalThis.crossOriginIsolated,
    serviceWorker: navigator.serviceWorker?.controller?.scriptURL ?? null,
    cuota: null,
    usado: null,
    persistente: null,
    opfs: null,
    errorOpfs: null,
    errores: [],
  };
  try {
    const est = await navigator.storage?.estimate?.();
    d.cuota = est?.quota ?? null;
    d.usado = est?.usage ?? null;
  } catch (_) {}
  try {
    d.persistente = (await navigator.storage?.persisted?.()) ?? null;
  } catch (_) {}
  try {
    const raiz = await navigator.storage.getDirectory();
    const todos = [];
    await listarOpfs(raiz, '', todos);
    // wllama guarda junto a cada descarga un `__metadata__<nombre>` con la URL
    // de origen y el tamaño anunciado: se cruza para mostrar qué modelo es y
    // si quedó entero (bytes == esperado).
    const meta = new Map();
    for (const f of todos) {
      const m = f.ruta.match(/^(.*\/)?__metadata__(.+)$/);
      if (!m) continue;
      try {
        let dir = raiz;
        for (const parte of f.ruta.split('/').slice(0, -1)) {
          dir = await dir.getDirectoryHandle(parte);
        }
        const h = await dir.getFileHandle(f.ruta.split('/').pop());
        meta.set((m[1] || '') + m[2], JSON.parse(await (await h.getFile()).text()));
      } catch (_) {}
    }
    d.opfs = todos
      .filter((f) => !/__metadata__/.test(f.ruta))
      .map((f) => {
        const m = meta.get(f.ruta);
        if (!m) return f;
        const origen = String(m.originalURL || '').split('/').pop().split('?')[0];
        return { ...f, origen, esperado: m.originalSize ?? null };
      });
  } catch (e) {
    d.errorOpfs = String(e?.message ?? e);
  }
  try {
    d.errores = JSON.parse(localStorage.getItem(CLAVE_ERRORES) || '[]');
  } catch (_) {}
  return JSON.stringify(d);
}

/// Escribe [mb] MB en OPFS, comprueba el tamaño leído y borra el fichero.
/// Detecta escrituras que el navegador corta sin avisar.
async function probarEscritura(mb) {
  const NOMBRE = 'vierordt-prueba-escritura.bin';
  const t0 = performance.now();
  const r = { pedidos: mb * 1048576, escritos: 0, leidos: null, ms: 0, error: null };
  let raiz = null;
  try {
    raiz = await navigator.storage.getDirectory();
    const h = await raiz.getFileHandle(NOMBRE, { create: true });
    const w = await h.createWritable();
    const trozo = new Uint8Array(4 * 1048576);
    while (r.escritos < r.pedidos) {
      const n = Math.min(trozo.length, r.pedidos - r.escritos);
      await w.write(n === trozo.length ? trozo : trozo.subarray(0, n));
      r.escritos += n;
    }
    await w.close();
    r.leidos = (await h.getFile()).size;
  } catch (e) {
    r.error = `${e?.name ?? 'Error'}: ${e?.message ?? e}`;
    anotarError(`prueba de escritura de ${mb} MB`, e);
  }
  try {
    await raiz?.removeEntry(NOMBRE);
  } catch (_) {}
  r.ms = Math.round(performance.now() - t0);
  return JSON.stringify(r);
}

/// Borra la lista de errores anotados.
function borrarErrores() {
  try {
    localStorage.removeItem(CLAVE_ERRORES);
  } catch (_) {}
}

// ───────────────────────── Lectura en voz alta ─────────────────────────────
//
// speechSynthesis con voces LOCALES únicamente (`localService`): las voces de
// red (p. ej. «Google español» en Chrome de escritorio) envían el texto a un
// servidor, y Vierordt es offline por diseño. Se prefiere español.

function vocesLocales() {
  try {
    return (globalThis.speechSynthesis?.getVoices?.() || []).filter(
      (v) => v.localService
    );
  } catch (_) {
    return [];
  }
}
try {
  globalThis.speechSynthesis?.getVoices?.(); // dispara la carga perezosa
} catch (_) {}

function vozDisponible() {
  return vocesLocales().length > 0;
}

/// Quita la sintaxis Markdown más común para que no se lea en voz alta.
function textoPlano(md) {
  return String(md)
    .replace(/```[\s\S]*?```/g, ' (bloque de código) ')
    .replace(/`([^`]*)`/g, '$1')
    .replace(/[*_#>|]/g, '')
    .replace(/\[([^\]]*)\]\([^)]*\)/g, '$1');
}

function leer(texto) {
  const voces = vocesLocales();
  if (!voces.length) return;
  speechSynthesis.cancel();
  const u = new SpeechSynthesisUtterance(textoPlano(texto));
  const es = voces.find((v) => /^es/i.test(v.lang));
  u.voice = es || voces[0];
  u.lang = u.voice.lang;
  speechSynthesis.speak(u);
}

function detenerVoz() {
  try {
    speechSynthesis.cancel();
  } catch (_) {}
}

function hablando() {
  try {
    return speechSynthesis.speaking || speechSynthesis.pending;
  } catch (_) {
    return false;
  }
}

globalThis.vierordt = {
  // voz
  vozDisponible,
  leer,
  detenerVoz,
  hablando,
  // diagnóstico
  diagnostico,
  probarEscritura,
  borrarErrores,
  anotar: (contexto, mensaje) => anotarError(contexto, mensaje),
  // embeddings
  embedCached,
  embedLoad,
  embed,
  // leer imágenes
  visionCached,
  visionInstall,
  visionLoad,
  visionRead,
  visionFree,
  // ficheros
  pickFile,
  installDropTarget,
  leerFichero,
  // almacén OPFS
  importFile,
  listStored,
  deleteStored,
  cabecera,
  // inferencia
  load,
  complete,
  stop,
  chatTemplate,
  cortada: () => cortada,
  unload,
};
