# 09 · Problemas conocidos

> Cada hallazgo procede de la lectura del código (y, cuando se indica, de verificación empírica de datos). Categorías:
> **Confirmado por lectura** · **Muy probable (requiere ejecución)** · **Hipótesis** · **Falso positivo**.
> La app Flutter no se ejecutó en este análisis; los ítems que dependen de runtime están marcados.

## Estado actual (v1.3.3, 01/12/2026)

> Revisado contra el código el 01/12/2026. `flutter analyze` → 0 issues;
> `flutter test` → **169 en verde** (incluidos los tests de widget V1–V9, que
> eran T8). Lo de más abajo («Detalle») es el **historial** de cada hallazgo:
> sus cifras y rutas son las de su momento y pueden no coincidir con el código
> de hoy. La fuente de verdad del estado es esta sección y `CHANGELOG.md`.

### Abiertos

| ID | Problema | Estado | Prioridad |
|----|----------|--------|-----------|
| S1 | La versión web vivía en `historiasclinicas.net/vierordt/`: **mismo origen** que el consultorio y **sin CSP propia** | 🟡 **Resuelto en código (v1.3.4), pendiente de verificar publicado**: subdominio `vierordt.historiasclinicas.net` (`.github/workflows/pages.yml`) y CSP de `scripts/csp_web.py`, probada en Chromium (generación, embeddings, pdf.js y descarga desde Hugging Face; bloquea cualquier otro host) | 🟠 Alta |
| S2 | Instaladores sin firmar (SmartScreen y Android avisan; el usuario no puede comprobar el origen) | Confirmado (`release.yml`) | 🟡 Media |
| S3 | **Android no se actualiza encima:** cada release va firmada con la clave de depuración de su máquina de CI. Medido: v1.3.10, v1.3.11, v1.5.0 y v1.6.0 llevan cuatro certificados distintos. Hay que desinstalar, y eso borra los datos | Confirmado. `release.yml` y `build.gradle` ya usan una clave propia si existen los secretos `ANDROID_KEYSTORE_BASE64` y `ANDROID_KEYSTORE_PASSWORD`; falta crearlos (`docs/23`) | 🔴 Alta |
| F15 | `AuditLogs` guarda preguntas, respuestas y fragmentos **sin cifrar** (`services/database/tables.dart:61`) | Confirmado por lectura | 🟡 Media |
| T7 | `isDownloaded` valida por tamaño mínimo, no por la firma GGUF (`model_manager.dart:527-531`) | Confirmado por lectura. Mitigado: la descarga verifica SHA-256 y la importación web exige la firma `GGUF` | 🟢 Baja |
| D1 | macOS sin motor de inferencia | Abierto (Android, Windows y Linux usan `packages/vierordt_llm`; iOS, `fllama`; web, wllama) | 🟡 Media |
| V1 | **Sin verificar en dispositivo:** voz en Android y Windows (v1.3.2), «Ver y aplicar», servidor local, importar carpeta de código, GPU Vulkan en GPUs reales, «Null check» en Firefox (tablet) | Requiere dispositivo | 🟡 Media |
| A4 | Descarga cancelada al salir de la pantalla de modelos | No reproducido en el S22; la traza `[MODEL] … CANCELADA` dice quién la cancela | 🟢 Baja |

### Cerrados

| ID | Resolución |
|----|------------|
| T1, T2, T3 | Enrutado de tokens, reserva del contexto y watchdogs: corregidos y verificados por ejecución |
| T5 | Memoria conversacional (`PromptBuilder`) |
| T8 | Tests de widget reescritos (V1–V9) y en verde |
| P1, P2 | Reutilización de la caché KV y variantes de CPU ARMv8: verificados en el S22 |
| A1, A2, A3 | Manifest, botón de parar y modelo reconocido sin reiniciar: verificados en el S22 |
| F1, F18, F19, F21, F22 | FTS5 (`rowid`, sanitización), partición, siembra atómica y Drift: verificados |
| F2, F3, F7, F8, F10, F11, F12 | Corregidos (descarga reanudable con checksum, assert, ruta de PDFs, contador, manifest, código muerto, `jniLibs`) |
| F9 | Hipótesis falsa: el nativo emite token a token (era T1) |
| F4 | Obsoleto: TF-IDF retirado |
| T4 | No aplica: `fllama` solo se compila para iOS |
| F5, F6, F14, F16, F17, F20, T6 | Obsoletos: ONNX/MiniLM se retiró; los embeddings son multilingual-e5-small en GGUF (`services/embedding/`) |
| D1 (Linux, Windows) | Motor `vierordt_llm`; Windows verificado por el usuario (v1.1.3) |

---

## Detalle (historial)

### 🔴 F22 · `database.g.dart` obsoleto: el repo no compila desde un clon limpio — *Confirmado por ejecución*

**Se creía** que los ~295 errores de `flutter analyze` dentro de
`lib/services/database/database.g.dart` eran una "diferencia de toolchain"
esperada. **Es falso.** Instalando el toolchain **exacto** del proyecto
(Flutter 3.38.10 / Dart 3.10.9) los 295 errores **persisten**.

- **Causa real:** desajuste de versión de **Drift**. El `database.g.dart`
  commiteado usa la **API antigua de composers** (`$state`, `ComposerState`,
  `joinBuilders` — 172 apariciones), pero `pubspec.yaml` declara `drift: ^2.15.0`
  y una resolución nueva trae **drift 2.31.0**, que usa la API nueva. El código
  generado y la librería resuelta son incompatibles.
- **Amplificador:** **`pubspec.lock` está en `.gitignore`** (`.gitignore:17`). Al no
  versionar el lock, cada máquina resuelve una versión distinta dentro del rango
  `^2.15.0`: la máquina del autor conserva un lock antiguo que **sí** casa con el
  `.g.dart`, mientras que un clon limpio resuelve 2.31.0 y **no compila**.
- **Impacto confirmado:** `flutter test` falla al compilar `test/widget_test.dart`
  (87 de 88 tests pasan; el que falla lo hace por **compilación**, no por lógica).
  El bloqueo **no** es el "gate nativo de sqlite3" que se documentaba: con
  `clang`/`cmake`/`ninja` presentes, el error real son los `$state` del `.g.dart`.
- **`flutter pub downgrade drift drift_dev` no lo resuelve:** el suelo alcanzable con
  Dart 3.10.9 es **drift 2.28.0**, que ya usa la API nueva. Es decir, **ninguna**
  versión resoluble hoy compila el `.g.dart` commiteado.
- **Regeneración bloqueada:** `dart run build_runner build` falla con
  `'dart compile' does not support build hooks, use 'dart build' instead`
  (incompatibilidad del `build_runner` resuelto con los *build hooks* de Dart 3.10.9);
  ejecutar el entrypoint en JIT sale con código 0 **sin** ejecutar los builders.
- **Verificado (esta sesión):** `flutter analyze` → **295 issues, todos dentro de
  `database.g.dart`, 0 fuera**. `dart test` (excluyendo `widget_test.dart`) →
  **87/87 en verde**.
- **Opciones (decisión del responsable del proyecto, no aplicada aquí):**
  1. **Versionar `pubspec.lock`** (práctica estándar en aplicaciones) para fijar la
     versión de drift que sí casa con el `.g.dart` → builds reproducibles.
  2. **Acotar el rango** en `pubspec.yaml` a la serie que generó el `.g.dart`.
  3. **Regenerar** el `.g.dart` con la versión actual (exige desbloquear
     `build_runner`) y asumir que las máquinas con lock antiguo deben re-resolver.
  No se aplicó ninguna: la 3 podría **romper la máquina del autor** (que hoy compila)
  y las 1–2 tocan la política de dependencias. Requiere decisión explícita.
- **Archivos:** `lib/services/database/database.g.dart`, `pubspec.yaml:38`,
  `.gitignore:17`.

### 🟠 F21 · Siembra de conocimiento no atómica — *Confirmado por ejecución*
`_seedMedicalKnowledge` insertaba el documento semilla (`chunkCount: 15`) y luego
sus 15 fragmentos en un bucle sin transacción. Un cierre de la app a mitad dejaba
el documento en la BD (`docCount > 0`), y como `initialize()` sólo siembra si
`docCount == 0`, **la semilla nunca se reintentaba**: quedaba un documento que
declara 15 fragmentos con menos fragmentos reales, de forma permanente.
- **Corrección:** documento + fragmentos en una única `_db.transaction(...)`;
  si no se confirma, se revierte entera y la semilla se reintenta completa.
- **Verificación:** demostrado con SQLite — sin transacción `docCount = 1` tras un
  corte (bloquea re-siembra); con transacción, el `ROLLBACK` deja `docCount = 0`.
- **Archivos:** `services/database_service.dart:39-104`.

### 🟠 F20 · Fuga de recursos nativos en `OnnxEmbedder.encode` — *Confirmado por lectura (API verificada)*
`encode` construía `OrtRunOptions()` en línea sin liberarlo nunca → fuga nativa en
**cada** inferencia (cada consulta RAG y cada fragmento indexado con ONNX). Los
`OrtValue` de salida solo se liberaban al final de la ruta feliz; el retorno
anticipado (`validTokens == 0`), un `last_hidden_state` nulo, los `as List` fallidos
o una excepción de `run()` (que además filtraba los tensores de entrada) saltaban
la liberación.
- **Corrección:** toda la inferencia y post-proceso van en `try/finally` que libera
  siempre entradas, salidas y `OrtRunOptions`. Comportamiento idéntico.
- **Verificación:** API de `onnxruntime` 1.4.1 comprobada — `OrtRunOptions()`
  llama a `CreateRunOptions` (nativo) y `release()` a `ReleaseRunOptions`;
  `OrtValue.release()` existe; `OrtSession.run` retorna `List<OrtValue?>`.
- **Archivos:** `services/onnx_embedder.dart:96-153`.

### 🔴 F18 · `searchFts` construye el `MATCH` sin sanitizar — *Confirmado por ejecución*
`searchFts` unía los términos del usuario con ` AND ` y los pasaba tal cual a
`knowledge_chunks_fts MATCH ?`. Los caracteres con significado especial en FTS5
(`?`, `:`, `*`, `"`, `(`, `AND/OR/NOT`…) rompen la sintaxis: una pregunta clínica
habitual (`¿… sepsis?`) lanza `SqliteException: fts5: syntax error near "?"`. Esa
excepción se propagaba por `retrieve` → `sendMessage`, donde el `catch` general
reseteaba el estado **sin respuesta ni aviso** (el usuario escribía y "no pasaba
nada"). Verificado a nivel de motor SQLite/FTS5 con consultas reales.
- **Corrección:** `buildFtsMatchQuery` entrecomilla cada término como frase
  (escapando comillas internas) y `searchFts` añade una guarda `try/catch` que
  degrada a "sin candidatos". La semántica AND se preserva.
- **Archivos:** `services/database/fts_query.dart` (nuevo),
  `services/database/daos.dart:68-96`. Tests: `test/fts_query_test.dart` (6, en verde).

### 🟢 F19 · `_recursiveSplit` lanza `StateError` — *Confirmado por ejecución*
Al recurrir hasta el último separador (`" "`), `nextSeparators` queda vacío; si un
token seguía superando `chunkSize` (p. ej. una cadena larguísima sin espacios), la
llamada recursiva ejecutaba `separators.first` sobre una lista vacía →
`StateError: No element`. El `catch` de `processFile` lo convertía en un error
genérico que abortaba **todo** el PDF. Reproducido y corregido en Dart.
- **Corrección:** guarda `if (separators.isEmpty)` que parte el texto de forma dura
  por tamaño. El chunking normal no cambia.
- **Archivos:** `services/pdf_processor.dart:281-297`.

### 🔴 F1 · FTS5 `rowid` recibe un UUID de texto — *Muy probable (requiere ejecución)*
Los triggers insertan `new.id` (UUID de texto) en el `rowid` (entero) de `knowledge_chunks_fts`. SQLite exige `rowid` entero → un UUID provoca `datatype mismatch`, lo que abortaría el `INSERT` en `knowledge_chunks` (semilla y PDFs). Además `searchFts` lee `row.read<String>('rowid')` sobre columna entera.
- **Archivos:** `services/database/database.dart:47-73`, `services/database/daos.dart:50-57`, `services/database/tables.dart:42-54`, `services/database_service.dart:80`.
- **Caso correcto:** ninguno con el esquema actual. Requiere ejecutar la cadena insert→trigger→search para confirmar.

### 🔴 F2 · Auto-descarga del modelo general apunta a un fichero inexistente — *Muy probable (requiere ejecución)*
`_baseUrl` es el repo de Phi-3, pero `remoteFileName` del motor general es de TinyLlama; la URL concatenada no existe → 404.
- **Archivos:** `services/model_manager.dart:45,53,212-221`.
- **Caso correcto:** el comentario del código sugiere *sideload manual* de `general.gguf`; si el fichero existe, `isDownloaded` devuelve `true` y no se intenta la URL. Es decir, la **auto-descarga** está rota, pero el uso con modelo colocado a mano funciona.

### 🔴 F6 · Tokenizer WordPiece incompatible con el vocab — *Confirmado por lectura + datos*
El vocab es SentencePiece/XLM-R (250.002 tokens; 154.629 con prefijo `▁`; tokens `<s>/</s>/<pad>/<unk>`), pero `OnnxTokenizer._wordPiece` implementa WordPiece BERT con continuación `##`. Al reproducir el algoritmo sobre el vocab real, frases médicas típicas producen **60–67 % de `[UNK]`** → embeddings degradados.
- **Archivos:** `services/onnx_tokenizer.dart:130-171`, `assets/models/tokenizer_vocab.json`, `assets/models/tokenizer_config.json`, `services/onnx_embedder.dart:68-74`.
- **Caso correcto:** los tokens especiales sí coinciden; sería correcto solo si el vocab fuera BERT (`##`), cosa que los datos descartan.

### 🟠 F3 · `assert` sobre condición de runtime normal — *Confirmado por lectura*
Si ningún candidato supera el umbral 0.25, `results` queda vacío y el `assert` lanza `AssertionError` en debug.
- **Archivos:** `services/rag_service.dart:148-156`.
- **Caso correcto:** en release los `assert` se eliminan; la rama solo se ejecuta con ONNX activo y con candidatos previos.

### 🟠 F5 · Incompatibilidad 46-dim vs 384-dim — *Confirmado por lectura (latente)*
La semilla se embebe con TF-IDF (46-dim); las queries ONNX son 384-dim; `cosineSimilarity` retorna 0 si difieren longitudes → los chunks semilla puntúan 0 en la rama semántica.
- **Archivos:** `database_service.dart:78,115`, `onnx_embedder.dart:32`, `rag_service.dart:144`.
- **Caso correcto:** la rama léxica + RRF recupera los chunks semilla; y con ONNX inactivo no hay mezcla (bug **latente**, se manifiesta con ONNX activo y datos mixtos).

### 🟢 F14 · `migrateEmbeddings` nunca se invoca — *Resuelto (confirmado por lectura)*
~~Único remedio para F5, pero no está conectado a UI ni arranque.~~ **Corregido:**
`AppState.init()` lanza `_migrateEmbeddingsInBackground()` (`app_state.dart:95`),
que invoca `RagService.instance.migrateEmbeddings()` (`app_state.dart:114`) en
segundo plano al activar el motor semántico ONNX. Re-indexa los embeddings legacy
(46-dim) a 384-dim, cerrando también F5.
- **Archivos:** `services/rag_service.dart:217` (definición), `app_state.dart:95,112-114` (invocación).

### 🟡 F7 · `path` de PDFs no persistido — *Confirmado por lectura*
`createDocument(fileName)` usa `path=''`; el PDF nunca se copia. No es un crash: los chunks viven en la DB y el borrado físico simplemente no aplica.
- **Archivos:** `app_state.dart:98`, `database_service.dart:283,167-175`.

### ✅ F9 · `generateStream` no es token a token — *CERRADO (resuelto: era T1)*

**Resolución.** La hipótesis de partida («`fllama.completion` es one-shot») es
**falsa**: `jni.cpp:409-414` invoca `onPartialCompletion` **por token** dentro del
bucle de generación y `LlamaContext.kt:31-37` lo reenvía al `EventChannel` cuando
`emit_realtime_completion` es `true`, que es lo que la app envía
(`model_manager.dart:718`). El motor nativo **sí** emite token a token.

Lo que fallaba era el **enrutado en el lado Dart** (hallazgo **T1**): la
suscripción por generación al `EventChannel` hacía que el `cancel` tardío de una
generación desmontase el manejador —global por nombre de canal— de la siguiente.
Corregido con `TokenBus`; ver `docs/14-informe-timeout-generacion.md` §3.1 y
`test/token_bus_test.dart`.

<details><summary>Análisis histórico (previo al cierre)</summary>

### 🟡 F9 · `generateStream` no es token a token — *Muy probable (requiere ejecución) · sigue pendiente*
`fllama.completion` devuelve el texto completo; el "stream" emite un único chunk.
- **Archivos:** `model_manager.dart:402-417`.
- **Caso correcto:** el modo heurístico sí simula tipeo. No se descarta que `fllama` ofrezca un callback de tokens no usado aquí.
- **Aclaración (no cierra F9):** la Fase 4E introdujo *streaming de grano fino en la
  **UI*** (canal `ValueNotifier`/`Selector` en `ChatScreen`) para no reconstruir toda
  la lista en cada actualización. Eso es independiente de F9: la fuente nativa
  (`fllama.completion`) sigue siendo *one-shot* según lo verificable por lectura, y
  su comportamiento real token-a-token solo puede confirmarse **ejecutando en
  dispositivo**. F9 permanece abierto hasta esa verificación.
- **Hipótesis reforzada (por síntoma en dispositivo, A24):** una consulta con Qwen2.5
  1.5B (~1.1 GB) devolvió `TimeoutException` a los **120 s "sin producir tokens"** (el
  watchdog de `GenerationCoordinator`). Como el watchdog se **reinicia con cada
  token**, saltar "sin tokens" implica que `onToken` no recibió **ni un** token
  incremental en 120 s → el streaming no fluyó y la generación se comportó como
  one-shot; al superar 512 tokens los 120 s, se abortó. Causa candidata (confirmada
  por lectura): el filtro del evento en `_FllamaEngine.complete` comparaba el
  `contextId` como **string** (`'${event['contextId']}' != idStr`), inconsistente con
  la comparación **numérica** usada en `_modelIdForContext` (`model_manager.dart:174`);
  un `contextId` emitido como `double` no casaba con el id entero. **Corregido** a
  comparación numérica + log de diagnóstico (`[STREAM] evento completion con
  contextId=…`). **Pendiente de confirmar en dispositivo:** que ahora el texto aparezca
  incrementalmente (o que los logs revelen otra causa: p. ej. paginación de memoria si
  el modelo es demasiado pesado para el A24, que sería un one-shot nativo real sin
  tokens).

</details>

### 🟡 F15 · PHI sin cifrar — *Confirmado por lectura*
`AuditLogs` guarda consulta y respuesta clínicas en SQLite sin cifrado.
- **Archivos:** `services/database/tables.dart:56-67`, `app_state.dart:324-340`.

### 🟢 F8 · Descuadre del contador de mensajes — *Confirmado por lectura (menor)*
`conv.messageCount += 2` en memoria solo ocurre en la rama de auto-título; desde el 2.º mensaje, el valor en memoria no se refresca hasta un `loadConversations`.
- **Archivos:** `app_state.dart:200-207`, `database_service.dart:196-203`.

### 🟢 F4 · `'IV'`/`'IM'` nunca casan — *Resuelto / obsoleto (confirmado por lectura)*
~~El texto se pasa a minúsculas pero los términos están en mayúsculas → dos dimensiones muertas.~~
**Desaparecido:** el embedder TF-IDF de vocabulario fijo (que contenía esas
dimensiones `'IV'`/`'IM'`) fue retirado. La siembra ya no genera embeddings
léxicos de vocabulario fijo: los chunks semilla se guardan con vector vacío
(`embedding: jsonEncode(const <double>[])`, `database_service.dart:97`) y la
recuperación por palabras clave usa FTS5/BM25 (que no depende de mayúsculas/vocab
fijo). Sin vocabulario fijo no hay dimensiones muertas → el hallazgo ya no aplica.
- **Archivos:** `database_service.dart:97` (siembra sin embedding fijo).

### 🟢 F10 · `flutter_downloader` fantasma — *Confirmado por lectura*
Declarado en `AndroidManifest.xml` (receiver) pero ausente de `pubspec.yaml`.
- **Archivos:** `android/app/src/main/AndroidManifest.xml`, `pubspec.yaml`.

### 🟢 F11 · Código muerto — *Confirmado por lectura*
Sin referencias externas: `home_screen.dart`, `widgets/simple_markdown.dart`; dependencias sin uso en `lib/`: `shared_preferences`, `syncfusion_flutter_pdfviewer`.

### 🔴 F12 · Ficheros de `jniLibs` — *REVERTIDO: el borrado rompe el arranque (confirmado por ejecución en dispositivo)*

> ✅ **Actualización (nov-2026): `jniLibs/` retirado y verificado en un Samsung S22.**
> Con el motor llama.cpp nuevo (`packages/vierordt_llm`) ningún código cargaba
> esas librerías, y además sus nombres chocaban con las variantes de CPU que ahora
> compila el proyecto. Se probó primero en dispositivo con un APK fuera de `main`
> (arranca y responde) y solo después se subió. Lo de abajo queda como registro.
>
> ~~Estado anterior: `jniLibs/` intacto (36 ficheros, 252 MB); no borrar sin prueba en dispositivo.~~
>
> **Qué pasó.** El análisis estático concluyó que los 22 ejecutables CLI y las 13
> `.so` eran peso muerto (razonamiento abajo). Se borraron en dos commits
> (`b138e17`, `aff0568`). **En el dispositivo real (Samsung A24, macOS host)
> `flutter run` dejó de arrancar**: se quedaba colgado en la fase de
> descubrimiento de dispositivo (`adb shell getprop`). Un A/B limpio lo demostró:
> `git checkout 370c9dc` (con los binarios) → **funciona**; con ellos borrados →
> **no**. Se restauró el directorio completo.
>
> **Lección metodológica.** El análisis estático era coherente y aun así **falso en
> la práctica**: leer `CMakeLists.txt`/`System.loadLibrary` de `fllama` **no basta**
> para concluir que un binario del APK es prescindible. Cualquier cambio sobre
> `jniLibs/` exige **verificación en dispositivo antes de commitear**, no después.
> El mecanismo exacto del fallo **no está determinado**; no se debe presentar
> ninguna explicación como confirmada hasta reproducirlo y aislarlo.

<details>
<summary>Análisis estático original (resultó insuficiente — conservado como registro)</summary>


`jniLibs/arm64-v8a` incluía 22 binarios CLI (`llama-server`, `llama-cli`, `llama-bench`, …) que `fllama` no usa: carga las librerías `.so` vía JNI, no ejecutables.
- **Resuelto (verificado por lectura):** eliminados los 22 ejecutables CLI (~85.8 MiB / ≈90 MB de peso de repo). Evidencia:
  - Son ELF ejecutables sin prefijo `lib`/sin extensión `.so`; el empaquetador de Android (`MergeNativeLibsTask`) solo incluye en el APK ficheros que casan `**/*.so`, así que **nunca estaban en el APK** → 0 MB de ahorro de APK, pero ~90 MB menos de peso de repo/clon.
  - `grep` sobre `android/` y `lib/` no arroja ninguna referencia a esos nombres; no hay `Process.run/start` que los invoque.
- **Resuelto del todo (verificado sobre el código fuente de `fllama`):** las **13 `.so`**
  (166 MB) también eran peso muerto y se eliminaron. `fllama` **no consume** librerías
  precompiladas: **compila llama.cpp desde sus propias fuentes**
  (`fllama-0.0.1/android/src/main/CMakeLists.txt` → `ios/Cpp/*.cpp`: `ggml.c`,
  `llama.cpp`, `common.cpp`, `sampling.cpp`, …) y genera `.so` **autocontenidas** por
  microarquitectura. Evidencia triple:
  1. `LlamaContext.kt:200-222` hace `System.loadLibrary()` **solo** de `fllama*`
     (`fllama_v8_4_fp16_dotprod_i8mm`, `fllama_v8_2_fp16`, `fllama_v8`, `fllama`, …).
     **Nunca** carga `llama`, `ggml`, `mtmd` ni `llama-common`.
  2. `CMakeLists.txt:61` — `target_link_libraries` solo enlaza `LOG_LIB` y `android`:
     `libfllama*.so` **no** depende de las `.so` de `jniLibs/`.
  3. Sin `dlopen`/`System.load` de esos nombres en `fllama`, ni referencias en
     `lib/` o `android/` del proyecto.
  A diferencia de los CLI, estas **sí** se empaquetaban en el APK (`**/*.so`), así que
  el ahorro es **real en el APK**: −166 MB.
- **Archivos:** `android/app/src/main/jniLibs/arm64-v8a/`.

</details>

**Estado final:** borrado **revertido** (`git checkout 370c9dc -- android/app/src/main/jniLibs/`).
El directorio vuelve a tener sus **36 ficheros / 252 MB** originales. La reducción de
tamaño del APK queda **descartada** hasta que exista una prueba en dispositivo que
identifique qué ficheros son realmente prescindibles.

### ⚪ F16 · `token_type_ids` y XLM-R — *Hipótesis (no demostrable por lectura)*
Depende de las entradas que declare el grafo del `.onnx` (aquí un puntero LFS). Explícitamente **no demostrado**.

### 🟢 Versionado incoherente — *Resuelto (confirmado por lectura)*
~~`pubspec.yaml:4` = `1.1.0`; `conversations_screen.dart:44` = `v1.5`; `settings_screen.dart:201` = `v1.2`.~~
**Corregido:** se introdujo una fuente única de verdad `kAppVersion` en
`lib/app_version.dart` (alineada con `pubspec.yaml` = `1.1.0`). Los puntos visibles
la consumen: `settings_screen.dart:203` (`'Vierordt v$kAppVersion (Offline)'`) y
`conversations_screen.dart:57` (`'v$kAppVersion'`). Se retiró además la etiqueta
estancada `'(v1.3 pendiente)'` de la lista de arquitectura. Los `v1.x` restantes en
`lib/` son comentarios de historia de implementación (no visibles), no versiones de
app.

---

## Falso positivo registrado

### F13 · "El `.onnx` de 134 B impide cargar ONNX" — **Falso positivo**
El fichero es un **puntero Git LFS** (`size 470852069`); los 134 B son un artefacto de un checkout sin `git lfs pull`, no un defecto del proyecto. En un build real con LFS materializado el modelo está presente.

---

## Rendimiento (observaciones, no bugs)

- `notifyListeners()` por token reconstruye todos los `watch<AppState>()` (`app_state.dart:271`).
- `MarkdownBody` se re-parsea en cada token durante el streaming (`message_bubble.dart:51`).
- Embeddings/inferencia y coseno corren en el **isolate principal** (posible jank con PDFs grandes).
- Doble suscripción (`watch` + `ListenableBuilder`/`addListener`) en varias pantallas.

## Auditoría Fase 3 · módulos revisados sin bugs demostrables

Revisión enfocada en bugs reproducibles, condiciones de carrera, fugas de memoria,
bloqueos de UI, fugas de recursos y concurrencia (criterio conservador):

- **`LLMEngine`:** selección de modelo con *fallback* correcta; si `getContext`
  devuelve null o lanza, el `try/catch` degrada al motor heurístico sin crash.
- **`ModelManager`:** `dispose` libera contextos y cancela el timer; descargas con
  guarda de estado y cancelación cooperativa; `_waitForState` empareja
  `addListener`/`removeListener` y timer. `getContext` en estado `loading` solo es
  alcanzable con dos generaciones simultáneas del mismo modelo, algo que el guard
  `isLoading` de `AppState.sendMessage` impide; los errores tardíos del doble
  *timeout* los consume `Future.any` (no quedan sin manejar).
- **Streaming (`generateStream` + `sendMessage`):** un solo suscriptor;
  `onCancel`/`onDone`/`onError` limpian estado; cancelación al salir del chat vía
  `resetGeneration`.
- **Memoria de conversación:** el historial se acota a los últimos 10 mensajes no
  *streaming*; sincronización del contador vía `saveMessage` (F8).
- **UI (`chat_screen`, `model_management_screen`, `streaming_dots`):** listeners
  emparejados y con guarda `mounted`; `AnimationController` y `TextEditingController`
  liberados en `dispose`.

## Auditoría Fase 3 (2.ª ronda) · persistencia, concurrencia, cancelación, datos

Revisión enfocada en persistencia (Drift), concurrencia, cancelación, condiciones
de carrera, manejo de errores, pérdida de datos y corrupción de BD:

- **Conexión Drift:** `NativeDatabase` de conexión única en el isolate principal →
  Drift **serializa** todas las sentencias, sin escrituras concurrentes ni
  corrupción por multi-conexión. `LazyDatabase` abre una sola vez.
- **Claves foráneas:** hay `.references(...)` pero **no** `PRAGMA foreign_keys=ON`;
  las cascadas son manuales (`deleteConversation`/`deleteDocument` borran hijos
  primero). Es coherente y **no debe activarse**: con FK ON, borrar una conversación
  fallaría por los `AuditLogs` que referencian sus `Messages` (RESTRICT).
- **Migración v1→v2:** idempotente (`DROP … IF EXISTS` + recreación + reconstrucción
  del índice); un fallo a mitad no confirma `schemaVersion`, así que se reintenta.
- **`model_downloader`:** cancelación coopera (flush+close, conserva `.part`);
  checksum fallido borra el parcial; publicación atómica por `rename`; el 200 que
  ignora `Range` trunca con `writeOnly`. La reanudación sin checksum es una
  limitación documentada (no un defecto).
- **Cancelación de generación:** `resetGeneration`/`onCancel` limpian estado; una
  respuesta a medias cancelada no se persiste (comportamiento esperado).
- **`InsertMode.replace`** en mensajes/auditoría evita duplicados por reintento; el
  contador se recomputa con `COUNT(*)` (autoritativo).

## Deuda técnica menor (observaciones, no bugs)

- **Importación de PDF no transaccional:** `pickAndProcessDocument` inserta el
  documento y luego cada fragmento con `saveChunk` (que **recomputa** `chunkCount`
  con `COUNT(*)`). Un corte a mitad deja una importación parcial pero **coherente**
  (el contador refleja los fragmentos reales), no un desajuste como F21. No se
  envuelve en transacción a propósito: el bucle llama a `encodeText` (inferencia
  ONNX), y mantener abierta una transacción durante inferencias largas bloquearía
  todas las lecturas de BD (peor que el síntoma). Se deja como está.
- **`deleteDocument` borra el fichero físico antes que las filas de BD:** si el
  borrado en BD fallara, el PDF ya no estaría pero el documento seguiría listado
  (apuntando a un fichero inexistente, que la siguiente llamada maneja con
  `file.exists()`). Baja probabilidad; no altera datos clínicos. Observado, no
  corregido (evitar refactor de código que funciona).
- **`.firebaserc` inerte:** el repo incluye `.firebaserc` (proyecto `vierordt`),
  pero **no hay integración real de Firebase** (sin `firebase_core` ni otras deps
  en `pubspec.yaml`, sin `google-services.json`, `firebase.json` ni
  `firebase_options.dart`, sin uso en `lib/`). Es configuración huérfana; siendo
  la app offline por diseño, puede eliminarse sin efecto, pero se deja intacta a
  la espera de confirmación del propietario.
- **Recall de FTS con AND:** `searchFts` exige que **todas** las palabras (incluidas
  vacías como "de/el/la") aparezcan en el fragmento; en preguntas largas esto puede
  devolver 0 candidatos. No es un crash y es comportamiento previo (precisión sobre
  cobertura); cambiarlo a OR afectaría la calidad clínica de la recuperación, así
  que se deja como decisión de *tuning* pendiente.
