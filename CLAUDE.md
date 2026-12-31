# CLAUDE.md

Guía para Claude Code al trabajar en el repositorio **LILI** (`sp110000/lili`, antes `sp110000/intelligence` y `sp110000/anticristo`; antes Anticristo y Vierordt): IA de propósito general, offline y local (modelos GGUF + RAG sobre documentos del usuario), una sola app Flutter para Android, iOS, web, macOS, Windows y Linux.

> Historia: Vierordt nació como asistente médico clínico; pasó por una fase
> llamada **dropGGUF** (port multiplataforma y retirada del dominio clínico, ver
> `docs/17-plan-dropgguf.md`) y vuelve a llamarse **Vierordt** como IA general.
> El código clínico sigue en el historial de git; podrá volver como **paquete de
> dominio opcional**, nunca acoplado al núcleo.
> Desde la unificación hay **una sola rama: `main`**.

## Qué es este proyecto

- App Flutter offline y multiplataforma (web, escritorio, Android): chat con un modelo **GGUF** que aporta el usuario, más RAG local opcional sobre sus PDFs (Drift/SQLite + FTS5/BM25 y, si el usuario lo activa, búsqueda por significado con **multilingual-e5-small en GGUF**, ejecutado por el mismo llama.cpp/wllama que el chat).
- Motor de inferencia **por plataforma**: `fllama` (llama.cpp) en nativo, `wllama` (WebAssembly) en el navegador.
- Documentación técnica completa en `docs/` (léela antes de cambios no triviales):
  - `docs/00-project-overview.md` · visión general y dependencias
  - `docs/01-architecture.md` · arquitectura, módulos, patrones
  - `docs/02-folder-structure.md` · mapa de carpetas/archivos
  - `docs/03-database.md` · Drift, tablas, FTS5, migraciones
  - `docs/04-rag-pipeline.md` · embeddings, recuperación híbrida, RRF
  - `docs/05-llm-system.md` · ModelManager, LLMEngine, GGUF
  - `docs/06-services.md` · servicios y dependencias
  - `docs/07-state-management.md` · Provider / AppState
  - `docs/08-navigation.md` · pantallas y flujo
  - `docs/09-known-issues.md` · problemas conocidos (IDs `Fx`)
  - `docs/10-roadmap.md` · lo que falta y lo que necesita al propietario
  - `docs/11-development-rules.md` · convenciones y plantillas
  - `docs/12-analisis-smhea.md` · análisis/comparativa de la propuesta SMHEA y hoja de ruta por gamas (histórico, del producto clínico)
  - `docs/14-informe-timeout-generacion.md` · **investigación del `TimeoutException` de generación**: mapa del pipeline extremo a extremo, causas T1–T4 con evidencia, instrumentación `[GEN]`, protocolo de reproducción en dispositivo, auditoría técnica y arquitectura de próxima generación
  - `docs/16-motor-web-wllama.md` · motor web (wllama/WASM): contrato, memoria y lo que no está verificado
  - `docs/18-despliegue-web.md` · build web, assets obligatorios, COOP/COEP, Cloudflare/GitHub Pages
  - `docs/19-vision.md` · **visión del proyecto**: LILI como sustrato de la inteligencia electrónica (léela antes de decisiones de arquitectura)
  - `docs/21-evaluacion-rag.md` · medidas de la búsqueda en documentos y cómo repetirlas
  - `docs/25-mejora-recursiva.md` · cómo LILI Code propone y mide cambios de su propio código
  - `docs/lili-code.md` y `docs/23-continuar-code.md` · **LILI Code**: uso, mapa de archivos, medidas y pendientes
  - `docs/24-api-local.md` · API local compatible con OpenAI y `lili-code serve`
  - `docs/26-enlace-y-servidor.md` · usar el modelo de otro equipo (**apagado**): cómo probarlo y qué falta
  - `docs/28-seguridad.md` · revisión de seguridad: cómo se demuestra y se arregla un fallo
  - `docs/30-plan-code.md` · **plan de LILI Code** frente a Codex y OpenCode: problemas, orden y cómo se cierra cada uno
  - `docs/33-rendimiento.md` · **qué va en Dart y qué en nativo**, con medidas y fases
  - `docs/17-plan-dropgguf.md` · **léelo primero**: análisis de acoplamiento, defectos verificados de la ruta web, diseño de interfaces y plan por fases de la transición a dropGGUF

## Pruebas

- `flutter analyze` y `flutter test` (lógica y widgets).
- `bash scripts/e2e_web.sh`: motor web de extremo a extremo (el `wllama_glue.js` real con modelos reales en Chromium y la CSP de producción; ~15 s con los modelos ya descargados en `.e2e-modelos/`). Ejecútalo si tocas `web/wllama_glue.js` o `web/wllama/`.
- El workflow `.github/workflows/ci.yml` corre las tres cosas en cada pull request.

## Reglas de comportamiento

### Fuente de verdad
- **Basa toda afirmación en el código.** No inventes comportamiento, dependencias ni rutas de archivo.
- Al describir un hallazgo, **cita `archivo:línea`**.
- Si algo no se puede verificar leyendo el código (depende de runtime, de red o de un asset LFS no materializado), **dilo explícitamente** y no lo presentes como confirmado.
- Distingue entre "confirmado por lectura", "muy probable (requiere ejecución)", "hipótesis" y "falso positivo" (mismo criterio que `docs/09-known-issues.md`).

### Alcance de los cambios
- No hagas cambios fuera de lo pedido. Prefiere ediciones mínimas y localizadas.
- Antes de "arreglar" algo, comprueba si ya está catalogado en `docs/09-known-issues.md` y respeta su categoría/confianza.
- La base de datos arranca **vacía**. Ya no se siembra ninguna guía: sin documentos importados, el modelo responde en modo conversacional (comportamiento correcto del producto). No reintroduzcas contenido semilla.
- No añadas telemetría ni llamadas de red nuevas: el proyecto es offline por diseño; la única red esperada es la descarga de modelos y la búsqueda de «Investigar» (`lib/services/internet/`), apagada por defecto y aprobada por la persona en cada consulta.
- **Lo hablado se guarda cifrado** (`docs/03` «Cifrado»). Si guardas conversaciones en un sitio nuevo, pásalas por `Boveda`. No hagas `VACUUM`.
- `AuditLogs` guarda la traza de cada generación (pregunta, respuesta, modelo y fragmentos citados) y es lo que alimenta las **citas** de la UI. Contiene datos personales del usuario: no los exfiltres ni los envíes a servicios externos.

### Código generado (Drift)
- **No edites** `*.g.dart` (`database.g.dart`, `daos.g.dart`) a mano.
- Tras tocar `services/database/tables.dart|daos.dart|database.dart`, regenera:
  ```bash
  dart run build_runner build --delete-conflicting-outputs
  ```
- ⚠️ **El código generado está acoplado de forma dura a la versión de drift.**
  `database.g.dart` está versionado y usa la API de referencias del manager
  (`BaseReferences`, `MultiTypedResultKey`, `PrefetchHooks`, `$_itemColumn`,
  `sqlEquals`), que fue apareciendo entre drift 2.20 y 2.24. Con una versión de
  drift por debajo del suelo, ese único archivo produce **cientos** de errores en
  cascada (medido: 2.23.1 → 12, 2.20.3 → 392, 2.19.2 → **479**) y **ninguno** en
  código escrito a mano. Por eso:
  - `pubspec.lock` **se versiona** (es una app, no un paquete). No lo añadas al
    `.gitignore` otra vez.
  - el suelo de `drift`/`drift_dev` en `pubspec.yaml` refleja el mínimo **medido**
    que compila el `.g.dart` actual; si regeneras con un `drift_dev` más nuevo,
    comprueba si hay que subirlo.
  - **Si al cambiar de rama aparecen cientos de errores todos en `*.g.dart`**, no
    es el código: es la resolución de dependencias. Ejecuta
    `flutter pub get` (con el lock versionado se corrige solo) y, si hace falta,
    `dart run build_runner build --delete-conflicting-outputs`.
- Cualquier cambio de esquema exige incrementar `schemaVersion` y añadir un bloque `onUpgrade` (esquema actual: **v4**; prueba la migración con una base real, como `test/migracion/`).

### Convenciones (ver `docs/11-development-rules.md`)
- Comentarios y UI en **español**; `Logger` por clase (no `print`).
- Servicios como singletons (`static final instance` + `._()`).
- Estado observable en `AppState` con `notifyListeners()`.
- Colores desde `AppColors`; navegación con `Navigator.push(MaterialPageRoute(...))`.
- No hay clasificación de intención. `IntentClassifier` se retiró con el dominio clínico: la relevancia la decide el ranking del RAG (BM25 + reranking semántico), no una categoría adivinada.
- Una sola vía de escucha del estado por widget (evita `context.watch` + `ListenableBuilder` sobre el mismo objeto).

### Calidad
- Ejecuta análisis estático cuando modifiques Dart:
  ```bash
  flutter analyze
  ```
- Añade o actualiza pruebas para lógica pura (tokenizer, chunking, RRF, descargas). Los tests están en `test/`. La lógica sin Flutter corre con `dart test` (p. ej. `unigram_tokenizer_test.dart`, `model_downloader_test.dart`); `flutter test` (widgets/DB) requiere que el backend nativo de `sqlite3` se pueda construir.
- No introduzcas `assert` para controlar flujo de runtime (ver `docs/09` F3).

### Diagnosticar un fallo de generación

La ruta de generación está instrumentada con una traza estructurada por
petición. Para aislar una consulta basta un `grep`:

```bash
adb logcat | grep -E "GEN|MODEL|MEMORY|local reference"
# [GEN#7] first-token t=48231ms prefillMs=48231   ← tiempo hasta el primer token
# [GEN#7] done t=91004ms tokens=387 tokPerSec=9.05  ← tokens/s SIN contar el prefill
```

Claves para leer la traza (detalle y árbol de decisión en `docs/14` §6.2):
- **el primer token no llega hasta evaluar el prompt entero** (`fllama.hpp:363-385`),
  así que `prefillMs` mide el prefill, no un cuelgue;
- el volcado `bus=…` dice si el motor nativo emitía: `sinSink>0` con la
  generación muerta significa problema de **enrutado**, no de modelo;
- mide en **release**: en debug el modelo se carga desde almacenamiento externo
  (FUSE) y los tiempos no son representativos.

### Estado de las correcciones (Fase 1 cerrada)
- Resueltos y verificados: **F1** (FTS5 `rowid` — verificado a nivel SQL), **F2** (descarga reanudable + checksum — tests en verde), **F3**, **F6/F17** (tokenizer SentencePiece/Unigram — paridad 140/140 con la referencia), **F10**, **F11**. El proyecto pasa `flutter analyze` con **0 issues**.
- **F9 cerrado:** la hipótesis de que el streaming de `fllama` era one-shot es **falsa**. El nativo emite token a token (`jni.cpp:409-414`); el fallo estaba en el enrutado en Dart (**T1**, ver `docs/14`).
- **T4 aplicado, sin verificar en dispositivo** — fuga de referencias locales JNI en `fllama` que abortaba el proceso hacia el token ~128. `fllama` está **vendorizado** en `third_party/fllama/src` (dependencia `path:`) con el parche en `jni.cpp` (`[LILI · T4]`). Si actualizas fllama, reaplícalo (`third_party/fllama/README.md`).
- **Motores:** **Android/Linux/Windows/macOS → `packages/lili_llm`** (llama.cpp dentro del repositorio); iOS → `fllama` (vendorizado, ya **no** se compila en Android); web → wllama. Selección en `lib/services/engine/engine_factory_io.dart`. macOS (Apple Silicon, GPU Metal): `scripts/build_macos.sh`; probado solo en la CI (`macos.yml`), cuya GPU virtual no puede con los pesos: Metal con un modelo entero está **sin probar**. Sin publicar. Windows: compilado en CI y verificado por el usuario (v1.1.3, CPU sin AVX2) con variantes x86 de ggml en DLLs.
- **Android: verificado en dispositivo** (Samsung S22, Qwen2.5 3B Q4_K_M, APK release de `26068a6`): la app arranca, el motor llama.cpp genera, el botón ⏹ detiene y la respuesta parcial se conserva. Para compilar en un entorno limpio hacen falta JDK 17 (AGP 8.2.0 falla con JDK 21) y el NDK **28.2.13676358** (r28c; el anterior 28.0.12433566 era una beta). `jniLibs/` **ya no existe** (F12 resuelto: se retiró y la app arranca en el S22).
- **Variantes de CPU en Android:** `lili_llm` compila las variantes ARMv8 de ggml (armv8.0, 8.2 dotprod, 8.2 dotprod+fp16, 8.6 +i8mm) y `lili_llm.cpp` carga **por nombre** la de mayor puntuación que admite la CPU (las `.so` no se extraen del APK: `ggml_backend_load_all` no las vería). Las ARMv9 (SVE/SME) están **excluidas**: con ellas la app se cerraba al responder en el S22. No las reactives sin una prueba en dispositivo.
- `lili_llm`: Dart solo conoce `src/lili_llm.h`. Al actualizar llama.cpp, adapta **solo** `src/lili_llm.cpp` y pasa los tests con modelo real (procedimiento en `packages/lili_llm/README.md`). llama.cpp está copiado en `src/llama.cpp` sin cambios: no lo edites, tráelo con `scripts/actualizar_llama.sh`.
- **Marca:** el logo es código (`lib/widgets/logo_lili.dart`), sin imágenes; los iconos de cada plataforma se regeneran con `flutter test tool/iconos.dart`. `CaraViva` decide el gesto según lo que hace la IA. Los colores de `AppColors` cambian con el tema: no los uses dentro de un `const`, y para texto naranja usa `teal` (el de marca no llega al contraste mínimo).
- **Publicación web:** el cambio de dominio está en `docs/29-mudanza-dominio.md`. La web vive en **https://lili.historiasclinicas.net/** (subdominio propio desde la v1.3.4: otro origen que el consultorio, ver `docs/09` S1). La publica `.github/workflows/pages.yml` de este repo en cada push a `main`, con la CSP de `scripts/csp_web.py` (si añades un `<script>` en línea o una conexión a otro host, revisa ese script). `historiasclinicas.net/vierordt/` queda como aviso de mudanza y sigue sirviendo `catalog/models.json` para las apps ≤ 1.3.3.
- **Versión de Flutter: 3.38.10** (es con la que se resolvió `pubspec.lock`; la usan los workflows de Windows y de historiasclinicas.net). Con un Flutter más nuevo, `--enforce-lockfile` falla.
- **GPU (Vulkan, experimental):** `GpuSettings` (`lib/services/gpu/`), desactivada por defecto; se decide al arrancar con `llamaConfigure` ANTES de cargar nada (solo cuenta la primera inicialización del proceso). Marca `gpu_pending` contra cierres del driver. El módulo `ggml-vulkan` se compila con `VLLM_VULKAN=1` en el entorno (workflows de release y Windows) y **no se abre** si la GPU no está permitida. Lo que no cabe se queda en RAM (`src/reparto.cpp`). Solo verificado con Mesa llvmpipe: no lo presentes como probado en GPUs reales. Test: `packages/lili_llm/test/gpu_e2e_test.dart` (`GGML_VK_VISIBLE_DEVICES=0` para llvmpipe).
- **Variantes de CPU x86 (Windows y Linux):** módulos `ggml-cpu-*` que `lili_llm.cpp` puntúa y carga desde la carpeta de la propia librería. En Linux se quitan las versiones del nombre (`libllama.so`) y el RUNPATH es `$ORIGIN`: Flutter copia los ficheros sin los enlaces de versión.
- **Documentos (RAG):** `lib/services/documentos/` lee, trocea, busca y cita; léelo en `docs/04-rag-pipeline.md`. Si tocas algo de ahí, mide antes y después con `test/rag_eval/rag_eval_test.dart` (`docs/21-evaluacion-rag.md`): solo se queda lo que suba la cifra.
- **PDF:** `packages/lili_pdf` (Rust, `docs/33`) da las palabras con su posición; `pdf_maquetacion.dart` hace el resto. Para compilarlo hace falta Rust; sin él la app compila y usa syncfusion, salvo con `LILI_PDF_OBLIGATORIO=1` (workflows). `rust/vendor/hayro-font` es una copia con un añadido (`LILI.md`). Prueba: `LILI_PDF_LIB=… flutter test test/documentos/lector_pdf_test.dart`. Al cambiar `Cargo.lock`, `python3 -I tool/licencias_pdf.py`.
- **Embeddings (búsqueda por significado):** dos modelos en `EmbeddingModel`: e5 (92 MB, por defecto) y EmbeddingGemma (334 MB, más preciso). Cada uno con sus prefijos y su umbral. En web, segunda instancia de wllama. Los vectores se marcan con el SHA del modelo y la versión del formato (`:c2`): al cambiar uno u otro se re-indexan. ⚠️ Los GGUF de e5 de Hugging Face traen el tokenizador mal: conviértelo con `modelos.yml`.
- **Leer imágenes:** PaddleOCR-VL 1.8 (`lib/services/vision/`), opcional. Nativo: mtmd (`vllm_vision_*` de `lili_llm`; `libmtmd` va en el paquete). Web: otra instancia de wllama. iOS no lo tiene; en macOS compila, sin probar con modelo. Prueba con modelo real: `test/documentos/vision_test.dart` con `LILI_VISION_DIR`.
- **Crear (documento, hoja, diapositivas, 3D):** `docs/32-crear.md`. El modelo escribe un guion con gramática y nuestro código lo dibuja, lo calcula y lo guarda. Se llaman Documentos, Hojas de cálculo, Diapositivas y 3D Make: no nombres programas de otras empresas ni en la app ni en los textos; el formato, por su extensión. No le pidas coordenadas, referencias de celda ni cuentas: los modelos pequeños no saben. Los tres editores comparten texto, letras y lienzo (`docs/32` «Cómo está hecho»): lo que se dibuje, por `Lienzo`, para que el PDF salga igual que la pantalla.
- **Crear imágenes:** `docs/31-imagenes.md`. `lili_imagen` (stable-diffusion.cpp sobre nuestro ggml), solo si se compila con `VLLM_IMAGENES=1`. Prueba con modelo real: `packages/lili_llm/test/imagen_e2e_test.dart`. Ninguna API de imágenes de fuera sin permiso del propietario.
- **T5 resuelto:** memoria conversacional. `PromptBuilder` (`lib/services/prompt_builder.dart`) mete el historial en el prompt ChatML, recortado por presupuesto (2400 chars, los turnos más antiguos salen primero); tests en `test/prompt_builder_test.dart`.
- El prompt de sistema (`LLMEngine.systemPrompt`) son solo reglas de uso: no le da nombre al modelo.
- **Multi-familia:** no asumas ChatML. El formato lo decide `ModelManager.activeTemplate` (detectado al cargar: Jinja del GGUF → nombre → ChatML) y lo aplica `formatChat` en `lib/services/chat_template.dart`. Para una familia nueva: añade el valor a `ChatTemplate`, su rama en `formatChat`, su detección y sus fines de turno en `allStopSequences`, con tests.
- **Herramientas en la API local:** `vllm_chat` (`src/conversacion.cpp`) usa el formato propio de cada modelo; `GenerationOptions.nativa` lo pide y el motor que no sabe lo ignora. El formato de Hermes de `api_openai.dart` es la reserva: no lo quites (iOS y plantillas sin herramientas).
- **Lenguajes de Code:** la tabla está en `lib/services/code/lenguajes.dart`. Cada lenguaje con `prueba` necesita su caso real en `test/lenguajes_test.dart` y su paquete en `.github/workflows/lenguajes.yml`.
- **LILI Code:** la app y `bin/lili_code.dart` comparten `TareaCode` (`lib/services/code/tarea_code.dart`). El modelo solo propone archivos: las órdenes de prueba son fijas (`herramientas_proyecto.dart`) y las pruebas existentes están protegidas. Sus instrucciones internas conservan el nombre anterior a propósito (`docs/23`). Si tocas el agente, mide con `tool/banco_code.py` antes y después: varias ideas razonables empeoraron los modelos pequeños (están anotadas en el código).
- **Seguridad:** `lib/services/seguridad/` busca, demuestra y arregla fallos del código propio (`docs/28-seguridad.md`). Sin ataque autónomo ni pruebas contra terceros. Antes de cada versión, `python3 tool/paquete_cve.py`.
- ⚠️ **El enlace con otros equipos está hecho y apagado** (`lib/services/enlace/`, `LILI_ENLACE`, `docs/26`). No lo enciendas en una versión publicada, ni lo enseñes en la app, sin permiso expreso del propietario.
- **Cuerpo (robots, autos, drones, planeadores):** `packages/lili_cuerpo`, fuera de la app y solo en simulador (`docs/27-cuerpo.md`). No subas `nivelMaximo` (`lib/src/ficha.dart`) ni conectes una máquina real sin instrucción expresa. El modelo nunca da órdenes: escribe un plan que se comprueba y aprueba una persona.
- ⚠️ **Fusionar un cambio de `lib/app_version.dart` en `main` publica** la release y la web.
- **Catálogo:** `ModelCatalog.bundled` (`lib/services/catalog/model_catalog.dart`). Toda entrada nueva lleva URL, tamaño y SHA-256 verificados y una arquitectura que el llama.cpp de **ambos** motores soporte (hoy `fllama` 0.0.1 no tiene `gemma3`).
- Fuente de verdad del estado: `CHANGELOG.md` y la tabla en `docs/09-known-issues.md`.

### Estado de la transición (fase dropGGUF → Vierordt IA general)
- Plan, análisis de acoplamiento y decisiones: `docs/17-plan-dropgguf.md`.
- **Fase 0 cerrada:** higiene del repositorio, rebranding y retirada del dominio
  clínico. `flutter analyze` → 0 issues; 13 tests de lógica pura en verde;
  `flutter build web --release` en verde.
- **Fase 1 cerrada y verificada en Chromium:** puente reescrito contra la API
  real de wllama 3.5.1, almacén OPFS por streaming, drag & drop sin materializar
  bytes, auto-detección del modelo y cabeceras COOP/COEP. Cifras en `docs/17` §4.7.
  Sin verificar: modelos de varios GB y navegadores distintos de Chromium.
- ⚠️ **Para construir web usa `scripts/build_web.sh`, no `flutter build web`.**
  Sin `--no-web-resources-cdn` el runtime pide CanvasKit a gstatic.com y la app
  **no pinta nada** bajo COEP o sin conexión (`docs/17` §4.8).
- ⚠️ **No quites la comprobación de la firma `GGUF`** de `web/wllama_glue.js`:
  wllama acepta un fichero inválido sin rechazar y el fallo aparece después como
  un `RangeError` opaco (`docs/17` §4.9).
- ⚠️ **No quites las etiquetas de pdf.js de `web/index.html`, ni ejecutes
  `pdfx:install_web`.** `pdfx` declara un plugin de web, así que Flutter registra
  `PdfxWeb` al arrancar aunque nada nuestro use pdfx, y su constructor hace
  `assert(globalThis.pdfjsLib != null)`. Sin esas etiquetas la app **no arranca en
  debug**; en release no se nota porque los `assert` se eliminan. pdf.js está
  vendorizado en `web/pdfjs/` (no CDN: rompería COEP). Historia y evidencia en
  `docs/17` §4.5; procedimiento de actualización en `web/pdfjs/README.md`.
- ⚠️ **Verifica web en DEBUG, no solo en release.** Los `assert` solo se ejecutan
  en debug: es lo que dejó pasar la regresión anterior. Para probar el bundle:
  `flutter build web --debug --no-web-resources-cdn` y servirlo con COOP/COEP.
- ⚠️ **No uses `withData: true` / `readAsBytes` para modelos.** Es lo que hacía
  imposible el rango de 2–8 GB; la ruta correcta es `ModelSourcePicker` →
  `ModelStore.importFile` (streaming).
- **Todo se llama LILI**, por fuera y por dentro: textos, descargas, ejecutables, librerías, carpetas,
  variables (`LILI_…`), paquetes, canales y bases de datos. Lo comprueba `test/nombre_visible_test.dart`.
  Los datos de versiones anteriores se pasan solos (`lib/services/platform/nombres_anteriores.dart`,
  `connection_web.dart` y `tool/code_web/code_workspace.js`): no quites esos pasos. Quedan las dos
  frases medidas de Code. El identificador (`net.historiasclinicas.lili`) no se
  vuelve a cambiar: en el teléfono sería otra app, sin los datos de esta.

## Comandos útiles

```bash
flutter pub get                                          # dependencias
dart run build_runner build --delete-conflicting-outputs # regenerar Drift (*.g.dart)
dart format .                                            # formato consistente
flutter analyze                                          # lints/estático
# Objetivo real: 0 issues, INCLUIDOS los *.g.dart (estado actual verificado).
# OJO: el formato es `severidad • mensaje • archivo • regla`; un patrón como
# '• (error|warning|info) •' NO casa nunca y da un falso 0. Contar así:
flutter analyze 2>&1 | grep -vE '\.g\.dart' | grep -cE '^\s*(error|warning|info) •'
dart test test/fts_query_test.dart                       # tests de lógica pura (sin Flutter)
flutter test                                             # tests de widget (requiere backend nativo sqlite3)
git lfs pull                                             # materializar librerías .so
```

Modelo de embeddings (`multilingual-e5-small-q5_0.gguf`): lo genera el workflow
**Modelos** (`.github/workflows/modelos.yml`) en la release `modelos`. Tras
regenerarlo, pásale `packages/lili_llm/test/embed_e2e_test.dart` y copia su
SHA-256 a `lib/services/embedding/embedding_model.dart`.

## Git

- Rama única: `main` (las ramas `develop` y `claude/*` se unificaron en ella). No crees ramas nuevas en el remoto sin permiso.
- Commits claros y descriptivos. No abras Pull Requests salvo que se pida explícitamente.
- Assets grandes van por Git LFS (`*.so`, `*.dll`, `*.dylib`). Los modelos no van en el repositorio: se descargan bajo demanda.

## Límites

- El modelo lo elige el usuario y puede alucinar: no presentes su salida como verificada, y no añadas contenido de dominio (médico, legal, financiero) al prompt de sistema ni a ningún "motor de respaldo". Si no hay modelo cargado, la app lo dice; no simula respuestas.
- Si una petición es ambigua o implica un cambio arquitectónico grande, pregunta antes de proceder.
