# lili_llm · motor llama.cpp de LILI

Plugin FFI de Flutter que expone **llama.cpp** (copia oficial, sin cambios, en
`src/llama.cpp`) a Dart.

```
Dart (lib/lili_llm.dart)  ──FFI──▶  lili_llm.h  (interfaz C ESTABLE, 8 funciones)
   isolate de trabajo                     lili_llm.cpp, candidatos.cpp, conversacion.cpp, reparto.cpp (lo único que toca llama.cpp)
                                                 │
                                                 ▼
                                    llama.cpp (copia en el repositorio)
```

**Por qué así:** la API C de llama.cpp cambia a menudo (en b12851 `llama_decode`
pasó a `llama_process` y los lotes a `llama_batch_ext`). Dart solo conoce
`lili_llm.h`; al actualizar llama.cpp, solo se adaptan esos tres.

- Generación en un **isolate** propio: la UI nunca se bloquea.
- `stop()` es inmediato también durante el prefill (callback de aborto).
- Secuencias de parada resueltas en C, sin emitir fragmentos parciales de una
  parada ni UTF-8 cortado.
- La plantilla de chat se lee del propio GGUF (`llama_model_chat_template`).

## Estado

| Plataforma | Estado |
|---|---|
| Linux | ✅ Compila dentro de `flutter build linux`, la `.so` va en el bundle, la app arranca; **generación verificada con un GGUF real** (Qwen2.5 0.5B Q4_K_M: respuesta correcta en ~0,5 s en CPU, parada inmediata, memoria conversacional) |
| Windows | ⏳ Declarado y con CMake; **sin compilar**: necesita Windows + Visual Studio |
| macOS | ⏳ Apple Silicon con Metal: `scripts/build_macos.sh` compila la librería y la copia en la app, sin podspec. Genera en la CI con un GGUF real (`macos.yml`); sin probar en el Mac de una persona |
| Android | ✅ **Verificado en dispositivo** (Samsung S22, Qwen2.5 3B Q4_K_M): genera, parada inmediata, caché KV reutilizada entre turnos. Variantes ARMv8 por CPU (8.0 · 8.2 dotprod · 8.2 dotprod+fp16 · 8.6 +i8mm) elegidas en ejecución por nombre; ARMv9 (SVE/SME) excluidas tras un cierre en el S22 |
| iOS | Usa `fllama` (vendorizado) hasta integrar este paquete con Xcode |

## Actualizar llama.cpp (mantenimiento habitual)

```bash
bash scripts/actualizar_llama.sh     # o con una versión: actualizar_llama.sh bNNNNN
flutter build linux --release        # si falla, adapta SOLO los .cpp de src/
LILI_LLM_LIB=$PWD/build/linux/x64/release/bundle/lib/liblili_llm.so \
LILI_TEST_MODEL=/ruta/qwen2.5-0.5b-instruct-q4_k_m.gguf \
  flutter test packages/lili_llm/test/llama_e2e_test.dart test/llama_cpp_engine_test.dart
git commit -m "build: llama.cpp bNNNNN"
```

El guion copia la versión oficial tal cual y la anota en `src/llama.cpp/VERSION_LILI`.
No edites nada dentro de `src/llama.cpp`: la siguiente actualización lo borraría. Si
github.com/ggml-org desapareciera, el motor se sigue compilando con lo que hay aquí.

## Velocidad (ABI 4)

- **Copia del contexto** (`vllm_set_lookup`): si los últimos tokens ya aparecieron,
  propone los que seguían y el modelo los comprueba en un paso. Activada por
  defecto; `vllm_last_drafted` y `vllm_last_accepted` dicen cuánto acertó.
- **Puntos de control**: los modelos con estado recurrente (Qwen3.5) no pueden
  retroceder en la caché. Se guarda su estado cada 512 tokens para no releer el
  prompt: hasta 256 MB de RAM (128 en Android).
- Restaurar trocea el prompt de otra forma y el redondeo puede cambiar un token
  casi empatado: el texto no siempre es idéntico al de una lectura desde cero.

## Suma de un archivo (ABI 11)

`vllm_sha256_file` (`src/huella.cpp`) usa las instrucciones SHA del procesador (x86 y
ARMv8) y, antes de fiarse de ellas, compara su resultado con el de C++ corriente. En Dart,
`sha256Nativo` de `lib/huella.dart`. Prueba: `test/huella_test.dart` con `LILI_LLM_LIB`.

## Varias respuestas a la vez (ABI 9)

`vllm_generate_many` (`src/candidatos.cpp`) da varias respuestas al mismo prompt en un solo
lote: el prompt se lee una vez y cada paso recorre los pesos una vez para todas. Usa un
contexto propio que comparte los pesos y solo existe mientras dura, así que no cambia la
memoria ni la salida de `vllm_generate`. Entre todas no ocupan más tokens que la ventana.

Medido en 4 núcleos (`test/candidatos_e2e_test.dart`): cuatro respuestas cuestan 1,8 veces
lo que una con Qwen2.5 Coder 3B y 2 con el 1.5B, lectura del prompt incluida. Con estado
recurrente (Qwen3.5 0.8B) funciona y la primera sale igual que sola. Sin probar en GPU,
Android ni macOS.

## Conversación con herramientas (ABI 10)

`vllm_chat` (`src/conversacion.cpp`) recibe la petición de la API de OpenAI en JSON y habla con
el modelo en su propio formato: plantilla, gramática y lectura de la respuesta son las de
`common/chat.cpp` de llama.cpp. Devuelve -7 sin generar nada si el modelo no puede; entonces
`LlamaModel.generate` usa el prompt normal.

De `common` se compilan solo las plantillas y sus analizadores. Las diez funciones que piden
del resto están en `src/apoyo_common.cpp`: al actualizar llama.cpp, si pide otra más, el
enlazado falla y dice cuál. La librería crece unos 3 MB.

Prueba con modelo real: `test/conversacion_e2e_test.dart`.

## Leer imágenes (ABI 5)

`vllm_vision_load/read/stop/free` usan `mtmd` de llama.cpp (`libmtmd` va en el
paquete) con un modelo de visión y su mmproj, aparte del modelo del chat. Prueba con
modelo real: `test/vision_e2e_test.dart`.

## Clonar

Con `git clone` basta. Si tu copia es de la 1.12 o anterior, llama.cpp era un submódulo:
`git submodule deinit -f packages/lili_llm/src/llama.cpp` y después `git pull`.

## GPU

Metal en Apple se activa solo. En Linux/Windows el binario por defecto es
CPU (portable, `GGML_NATIVE=OFF`); para Vulkan compila con `-DGGML_VULKAN=ON`
(requiere el SDK de Vulkan).

`nGpuLayers = -1` pone en la GPU lo que quepa y deja el resto en RAM
(`src/reparto.cpp`, con el cálculo de `common/fit.cpp` de llama.cpp, que mide sin
cargar los pesos). Deja 1 GB libre por GPU; `LILI_GPU_RESERVA_MB` lo cambia y
`LILI_GPU_TRAZA=1` cuenta por la consola qué memoria ve y cómo decide. Si no
cabe ninguna capa, `load` falla y la app carga en CPU. `LlamaModel.memoria` dice dónde
quedó: `GPU Vulkan0=14200;RAM Host=6100`. De `common` solo se compilan `fit`, `log` y
`json`; lo que piden del resto está escrito en `reparto.cpp`. Al actualizar llama.cpp,
si piden algo más, el enlazado falla. Probado solo con Mesa llvmpipe, no con una GPU real.

También se carga en CPU si la GPU no puede con los pesos. Le pasa a la GPU virtual de los
Mac de GitHub, que no multiplica matrices: la CI prueba allí ese aviso y las operaciones
sueltas de Metal (`LILI_TEST_GPU=debil`), no un modelo entero.


## Embeddings y GPU

```bash
# Embeddings (multilingual-e5-small; ver .github/workflows/modelos.yml)
LILI_LLM_LIB=… LILI_EMBED_MODEL=/ruta/multilingual-e5-small-q5_0.gguf \
  flutter test packages/lili_llm/test/embed_e2e_test.dart

# GPU: compila con VLLM_VULKAN=1 (glslc + cabeceras de Vulkan y SPIR-V). Sin GPU
# real sirve Mesa llvmpipe (apt install mesa-vulkan-drivers), que ggml-vulkan
# solo usa con GGML_VK_VISIBLE_DEVICES=0.
GGML_VK_VISIBLE_DEVICES=0 LILI_LLM_LIB=… LILI_TEST_MODEL=… LILI_TEST_GPU=1 \
  flutter test packages/lili_llm/test/gpu_e2e_test.dart
# Y que sin permiso no se abre Vulkan:
LILI_LLM_LIB=… LILI_TEST_MODEL=… LILI_TEST_GPU=0 \
  flutter test packages/lili_llm/test/gpu_e2e_test.dart
```
