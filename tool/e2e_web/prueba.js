// Prueba de extremo a extremo del motor web: se ejecuta en Chromium sobre el
// MISMO puente que la app (`wllama_glue.js`) y la misma CSP. La lanza
// scripts/e2e_web.sh. Deja el resultado en `window.E2E` = { ok, fallos, log }.

const log = [];
const fallos = [];
const nota = (m) => { log.push(m); console.log('[e2e] ' + m); };
const exigir = (cond, m) => { if (!cond) fallos.push(m); nota((cond ? 'OK   ' : 'FALLA ') + m); };

const STOPS = ['<|im_end|>', '<|im_start|>', '<|endoftext|>', '<|eot_id|>',
  '<|end_of_text|>', '<end_of_turn>', '<|end|>', '<|user|>', '</s>', '[INST]'];
const prompt = (q) =>
  '<|im_start|>system\nResponde en español.<|im_end|>\n' +
  `<|im_start|>user\n${q}<|im_end|>\n<|im_start|>assistant\n`;

async function responder(v, q) {
  let emitido = '';
  // Temperatura 0: la misma pregunta debe dar la misma respuesta.
  const completo = await v.complete(prompt(q), 48, 0, 1.1, 64, STOPS, (t) => { emitido += t; });
  return { completo, emitido };
}

async function chat(v) {
  await v.load(new URL('modelo-chat.gguf', location.href).href, 1024);
  nota('modelo de chat cargado');
  const a = await responder(v, '¿Qué es un sustrato?');
  const b = await responder(v, '¿Por qué se cortó el mensaje?');
  const c = await responder(v, '¿Qué es un sustrato?');
  for (const [n, r] of [['1', a], ['2', b], ['3', c]]) {
    exigir(r.completo.trim().length > 0, `respuesta ${n} no vacía`);
    exigir(r.completo === r.emitido, `respuesta ${n}: el texto devuelto es el emitido en streaming`);
  }
  // Regresión de la 1.3.10: wllama 3.5.1 dejaba el final de una respuesta en
  // su cola y lo pegaba al principio de la siguiente. Si pasa, la 3.ª (igual a
  // la 1.ª) empieza con el final de la 2.ª y deja de coincidir.
  exigir(c.completo === a.completo, 'la misma pregunta da la misma respuesta (sin arrastre de la anterior)');
  nota('respuesta 1: ' + JSON.stringify(a.completo.slice(0, 120)));
  // Gramática GBNF: sin ella este modelo contesta con una frase.
  const g = await v.complete(prompt('¿Qué es un sustrato?'), 48, 0, 1, 64, STOPS, () => {},
    'root ::= "{\\"tool\\":\\"" ("read" | "search") "\\"}"');
  exigir(/^\{"tool":"(read|search)"\}$/.test(g), 'la gramática obliga al formato: ' + JSON.stringify(g));
  // Las de Code, tal como las usa la app: que el motor las admita y las cumpla.
  for (const [n, { gramatica, empieza, tokens }] of Object.entries(await (await fetch('gramaticas.json')).json())) {
    const t = await v.complete(prompt('Haz una suma'), tokens, 0, 1, 64, STOPS, () => {}, gramatica);
    exigir(new RegExp(empieza).test(t), `gramática de Code «${n}»: ` + JSON.stringify(t.slice(0, 80)));
  }
  // Mismo prefijo y distinto final. La gramática fija la respuesta correcta
  // para que una diferencia de redondeo no altere el caso de rendimiento.
  const prefijo = 'Comprueba la suma de dos enteros. '.repeat(12);
  const tiempos = [];
  for (const [modo, cache] of [['frío', false], ['base', null], ['reutilizar', true]]) {
    const inicio = performance.now();
    let espera, salida = '';
    const r = await v.complete(prompt(prefijo + modo), 12, 0, 1, 64, STOPS,
      t => { espera ??= performance.now() - inicio; salida += t; }, 'root ::= "42"', cache);
    exigir(r === '42' && salida === r, 'prefijo y salida válidos: ' + modo);
    tiempos.push(modo + '=' + Math.round(espera) + 'ms');
  }
  nota('Primer fragmento: ' + tiempos.join(', '));
  let recibidos = 0;
  await v.complete(prompt('Explica las estaciones del año.'), 64, 0, 1, 64, STOPS, () => {
    recibidos++;
    v.stop();
  });
  exigir(recibidos === 1, 'cancelar detiene la entrega de fragmentos');
  const d = await responder(v, '¿Qué es un sustrato?');
  exigir(d.completo === a.completo, 'la gramática no se queda puesta en la respuesta siguiente');
  await v.unload();
}

const coseno = (x, y) => {
  let p = 0, nx = 0, ny = 0;
  for (let i = 0; i < x.length; i++) { p += x[i] * y[i]; nx += x[i] * x[i]; ny += y[i] * y[i]; }
  return p / Math.sqrt(nx * ny);
};

async function embeddings(v) {
  const dim = await v.embedLoad(new URL('modelo-embed.gguf', location.href).href);
  exigir(dim > 0, `modelo de embeddings cargado (dimensión ${dim})`);
  const vec = async (t) => Array.from(await v.embed(t));
  const gato = await vec('query: el gato duerme en el sofá');
  const felino = await vec('query: un felino descansa sobre el sillón');
  const factura = await vec('query: la factura electrónica vence el martes');
  exigir(gato.length === dim, 'el vector tiene la dimensión del modelo');
  exigir(gato.every(Number.isFinite), 'el vector no tiene NaN ni infinitos');
  const s1 = coseno(gato, felino), s2 = coseno(gato, factura);
  nota(`similitud parecidas=${s1.toFixed(3)} distintas=${s2.toFixed(3)}`);
  exigir(s1 > s2, 'dos frases parecidas se parecen más que dos distintas');
}

async function imagenes(v) {
  const u = (n) => new URL(n, location.href).href;
  const modelo = u('PaddleOCR-VL-1.8.Q8_0.gguf');
  const mmproj = u('PaddleOCR-VL-1.8.mmproj-q8_0.gguf');
  exigir(!(await v.visionCached(modelo, mmproj)), 'el modelo de imágenes empieza sin instalar');
  await v.visionInstall(modelo, mmproj, () => {});
  exigir(await v.visionCached(modelo, mmproj), 'queda instalado');
  exigir((await v.listStored()).every((m) => !m.locator.includes('PaddleOCR')),
    'no aparece entre los modelos de chat');
  const t = performance.now();
  await v.visionLoad(modelo, mmproj);
  nota(`modelo de imágenes cargado en ${Math.round(performance.now() - t)} ms`);
  const png = new Uint8Array(await (await fetch('horario_trenes.png')).arrayBuffer());
  const r = await v.visionRead(png, 'OCR:', 300);
  nota(`leído en ${Math.round(performance.now() - t)} ms: ${JSON.stringify(r)}`);
  for (const x of ['Villarreal', '08:15', '11:25', '18:48']) {
    exigir(r.includes(x), `lee «${x}» en la imagen`);
  }
  await v.visionFree();
}

(async () => {
  try {
    while (!globalThis.vierordt) await new Promise((r) => setTimeout(r, 50));
    const q = new URLSearchParams(location.search);
    if (q.has('vision')) await imagenes(globalThis.vierordt);
    if (!q.has('solo-vision')) await chat(globalThis.vierordt);
    if (q.has('sin-embed') || q.has('solo-vision')) nota('embeddings omitidos');
    else await embeddings(globalThis.vierordt);
  } catch (e) {
    fallos.push('excepción: ' + (e?.stack ?? e));
    nota('FALLA excepción: ' + (e?.message ?? e));
  }
  window.E2E = { ok: fallos.length === 0, fallos, log };
})();
