# 22 · Benchmark por sustrato (Fase 0)

> Medido el 21/12/2026. Primer dato propio para la «independencia del
> sustrato» de `docs/19`. Solo lo que se pudo ejecutar en el entorno de
> desarrollo (un contenedor Linux sin GPU); **todo lo demás está marcado «no
> medido»**. No extrapoles estas cifras a otros equipos.

## Herramientas

| Qué | Dónde |
|---|---|
| Nativo (`vierordt_llm`, el motor de Android/Linux/Windows) | `tool/benchmark/bench.dart` |
| Web (wllama 4.1.0 en Chromium, el mismo `wllama_glue.js` y la CSP de producción, con COOP/COEP) | `tool/benchmark/bench_web.sh` (+ `web/bench.js`, `bench_web.cjs`) |
| Concordancia a T = 0 entre backends | `tool/benchmark/comparar.dart` |

```bash
VIERORDT_LLM_LIB=…/libvierordt_llm.so dart run tool/benchmark/bench.dart \
  --model modelo.gguf --runs 3 --n-predict 128 \
  --tokenize …/llama-tokenize --device "descripción" --out nativo.json
bash tool/benchmark/bench_web.sh modelo.gguf 3 128 > web.json
dart run tool/benchmark/comparar.dart --tokenize …/llama-tokenize \
  --model modelo.gguf nativo.json web.json
```

Método:
- 3 prompts fijos (ChatML) × 3 repeticiones, 128 tokens máx., **muestreo de
  la app** (`lib/services/engine/sampling_defaults.dart`: temperatura 0,3,
  top_k 40, top_p 0,95, min_p 0,05, penalización 1,1 sobre 256, semilla
  0xC0FFEE). En web el puente solo pasa temperatura y penalización: top_k,
  top_p, min_p y semilla son los de wllama. Se da la **mediana**.
- **Prefill** = ms hasta el primer token (incluye muestrear ese token).
  Prefill tok/s = tokens del prompt **evaluados** (los no reutilizados de la
  caché KV, `vllm_last_reused`) ÷ ese tiempo. El nº de tokens del prompt lo da
  `llama-tokenize` del mismo commit de llama.cpp, porque la ABI de
  `vierordt_llm` no lo expone. En web no se puede contar: «no medido».
- **Decode** tok/s = (tokens generados − 1) ÷ tiempo desde el primer token. En
  nativo, el nº de tokens lo devuelve `vllm_generate`; en web se cuentan los
  fragmentos que emite wllama (≈ tokens; no verificado para todo modelo).
- **RAM** = `VmHWM` del proceso (pico de RSS, Linux). Incluye la VM de Dart
  (~186 MB antes de cargar nada) y es acumulativo: el segundo modelo de cada
  ejecución hereda el pico del primero. En web: no medido.
- Hilos: `vierordt_llm` usa `n_threads = 0` → **mitad de los núcleos**
  (`vierordt_llm.cpp:293-296`), aquí 2 de 4.
- Variantes de CPU: se forzó cada una dejando solo su `libggml-cpu-*.so` junto
  a la librería (la app carga la mejor disponible; aquí, `sapphirerapids`).

Comprobación del arnés: `llama-bench` (mismo commit `f6d944f`, 2 hilos) da
171,5 tok/s de prefill (pp50) y 27,4 tok/s de decode (tg128) con Qwen2.5 0.5B
Q4_K_M; el arnés mide 161,9 y 25,8 a través de `vierordt_llm`. Con 4 hilos,
`llama-bench` da 356 y 51,3.

## Resultados

Dispositivo: contenedor Linux x86-64, Intel Xeon @ 2,10 GHz (AVX2, AVX-512,
AVX-VNNI), 4 vCPU, 15 GiB, sin GPU. llama.cpp `f6d944f` (nativo); wllama
4.1.0 (web, Chromium 158 headless, 4 hilos, `crossOriginIsolated`).

| Modelo | Cuant. | Backend | Carga (ms) | Prefill (ms) | Prefill (tok/s) | Decode (tok/s) | RSS pico (MB) |
|---|---|---|---|---|---|---|---|
| SmolLM2 135M Instruct | Q8_0 | vierordt_llm CPU · sapphirerapids (AVX-512) | 170 | 38 | 993 | 180,6 | 588 |
| SmolLM2 135M Instruct | Q8_0 | vierordt_llm CPU · haswell (AVX2) | 133 | 103 | 399 | 69,3 | 440 |
| SmolLM2 135M Instruct | Q8_0 | vierordt_llm CPU · x64 (sin SIMD) | 178 | 521 | 77 | 24,1 | 438 |
| SmolLM2 135M Instruct | Q8_0 | wllama WASM · Chromium | 2219 | 160 | no medido | 74,9 | no medido |
| Qwen2.5 0.5B Instruct | Q4_K_M | vierordt_llm CPU · sapphirerapids (AVX-512) | 277 | 186 | 162 | 25,8 | ≤ 939 |
| Qwen2.5 0.5B Instruct | Q4_K_M | vierordt_llm CPU · haswell (AVX2) | 242 | 305 | 108 | 21,2 | ≤ 787 |
| Qwen2.5 0.5B Instruct | Q4_K_M | vierordt_llm CPU · x64 (sin SIMD) | 247 | 3707 | 8,8 | 6,1 | ≤ 773 |
| Qwen2.5 0.5B Instruct | Q4_K_M | wllama WASM · Chromium | 5605 | 573 | no medido | 20,6 | no medido |

Prompts de 30–48 tokens evaluados; algunas respuestas terminan antes de 128
tokens (fin de turno), por eso se da la mediana.

## Concordancia a T = 0

Salida voraz de 64 tokens, modelo **recién cargado** para cada prompt (sin
caché KV). Prefijo común en tokens respecto a `sapphirerapids`:

| Modelo | Backend | Prompt 1 | Prompt 2 | Prompt 3 |
|---|---|---|---|---|
| SmolLM2 135M | sapphirerapids (2.ª ejecución) | 64/64 | 64/64 | 64/64 |
| SmolLM2 135M | haswell | 64/64 | 20/64 | 31/64 |
| SmolLM2 135M | x64 | 35/64 | 8/64 | 64/64 |
| SmolLM2 135M | wllama | 8/64 | 8/64 | **0/64** |
| Qwen2.5 0.5B | sapphirerapids (2.ª ejecución) | 64/64 | 64/64 | 64/64 |
| Qwen2.5 0.5B | haswell | 20/64 | 45/64 | 21/64 |
| Qwen2.5 0.5B | x64 | 16/64 | 45/64 | 16/64 |
| Qwen2.5 0.5B | wllama | 17/64 | **0/64** | 21/64 |

Repetido sin penalización por repetición (1,0) en ambos lados: wllama sigue
divergiendo **en el primer token** en los mismos dos prompts (SmolLM2 p3,
Qwen p2).

Lectura:
- **Confirmado:** cada backend es determinista consigo mismo (64/64 al
  repetir), pero el «mismo modelo» **no da el mismo texto** en distintos
  sustratos ni siquiera a T = 0: las variantes SIMD de ggml redondean distinto
  y, al cambiar un token, el resto diverge. La independencia del sustrato hoy
  es de **ejecución**, no de **salida**.
- **Hipótesis (sin verificar):** la divergencia de wllama en el primer token
  no es solo numérica; apunta a una diferencia en cómo se tokeniza o prepara
  el prompt (p. ej. el salto de línea final o los tokens especiales) o a la
  versión de llama.cpp que trae wllama. Ejemplo: SmolLM2 empieza con `"Resume…`
  en nativo y `Resume…` en wllama. Para confirmarlo hace falta comparar los
  tokens del prompt dentro de wllama.
- La variante `x64` (sin SIMD) es 10–20× más lenta en prefill que la
  AVX-512. Una CPU sin AVX2 usará `sse42`/`sandybridge` (no medidas aquí).

## No medido

| Sustrato | Motivo |
|---|---|
| Android (S22 u otros) | Requiere dispositivo |
| Windows | Requiere equipo Windows |
| macOS / iOS | Sin motor en macOS (D1); iOS requiere Mac |
| GPU (Vulkan real, Metal, WebGPU) | Sin GPU en el entorno |
| Navegadores distintos de Chromium | No disponibles aquí |
| Modelos > 0,5 B y otras cuantizaciones | No ejecutados (tiempo); el arnés los admite |
| RAM en web | El puente no la expone |
| Prefill tok/s en web | El puente no da el nº de tokens del prompt |
