// Benchmark del sustrato web (wllama/WASM) sobre el MISMO puente que la app
// (`wllama_glue.js`). Lo lanza tool/benchmark/bench_web.sh. Mismos prompts y
// muestreo que tool/benchmark/bench.dart. Deja el resultado en window.BENCH.
//
// Limitaciones (documentadas en docs/22): el puente no expone el nº de tokens
// generados ni el del prompt; «decode» cuenta los fragmentos que emite
// wllama (uno por token en la práctica, no verificado para todos los
// modelos). La RAM del WASM no se mide.
const PROMPTS = [
  'Explica en cinco frases qué es el ciclo del agua.',
  'Escribe una lista de diez frutas y su color.',
  'Resume en un párrafo para qué sirve una cafetera de goteo.',
];
const STOPS = ['<|im_end|>', '<|im_start|>', '<|endoftext|>'];
const chatml = (q, prefijo = '') =>
  `<|im_start|>system\n${prefijo}Responde en español.<|im_end|>\n` +
  `<|im_start|>user\n${q}<|im_end|>\n<|im_start|>assistant\n`;
// appSampling (lib/services/engine/sampling_defaults.dart). El puente solo
// admite temperatura y penalización por repetición: top_k/top_p/min_p/semilla
// quedan en los valores por defecto de wllama.
const TEMP = 0.3, PEN = 1.1, PEN_N = 256;

const params = new URLSearchParams(location.search);
const RUNS = Number(params.get('runs') || 3);
const N_PREDICT = Number(params.get('n') || 128);
// ?pen=1: salida voraz sin penalización (como --sin-penalizacion de bench.dart).
const PEN_VORAZ = Number(params.get('pen') || PEN);

async function medir(v, prompt, nPredict, temp, pen = PEN) {
  let primero = null, trozos = 0;
  const t0 = performance.now();
  const texto = await v.complete(prompt, nPredict, temp, pen, PEN_N, STOPS, () => {
    trozos++;
    if (primero === null) primero = performance.now();
  });
  const fin = performance.now();
  return {
    texto,
    prefillMs: (primero ?? fin) - t0,
    trozos,
    decodeTokS: trozos > 1 ? (trozos - 1) / ((fin - primero) / 1000) : null,
  };
}

(async () => {
  const r = { backend: 'wllama WASM (Chromium)', medidas: [], voraz: [], repeatPenaltyVoraz: PEN_VORAZ };
  try {
    while (!globalThis.vierordt) await new Promise((x) => setTimeout(x, 50));
    const v = globalThis.vierordt;
    const t0 = performance.now();
    await v.load(new URL('modelo-chat.gguf', location.href).href, 4096);
    r.cargaMs = performance.now() - t0;
    r.hilos = navigator.hardwareConcurrency;
    r.aislado = self.crossOriginIsolated;
    for (let k = 0; k < RUNS; k++) {
      for (let i = 0; i < PROMPTS.length; i++) {
        const m = await medir(v, chatml(PROMPTS[i], `[medida ${k}.${i}] `), N_PREDICT, TEMP);
        delete m.texto;
        r.medidas.push({ prompt: i, ...m });
      }
    }
    await v.unload();
    // Concordancia: voraz (T = 0) con el modelo recién cargado por prompt
    // (sin caché KV de peticiones anteriores), como bench.dart.
    for (const q of PROMPTS) {
      await v.load(new URL('modelo-chat.gguf', location.href).href, 4096);
      r.voraz.push((await medir(v, chatml(q), 64, 0, PEN_VORAZ)).texto);
      await v.unload();
    }
    const med = (k) => {
      const x = r.medidas.map((m) => m[k]).filter((y) => y != null).sort((a, b) => a - b);
      return x.length ? x[Math.floor(x.length / 2)] : null;
    };
    r.prefillMsMediana = med('prefillMs');
    r.decodeTokSMediana = med('decodeTokS');
    r.ok = true;
  } catch (e) {
    r.ok = false;
    r.error = String(e?.stack ?? e);
  }
  window.BENCH = r;
})();
