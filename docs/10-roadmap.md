# 10 · Roadmap

> Las tablas «Quick Wins» y siguientes son **históricas** (del producto clínico
> anterior); muchas filas citan componentes retirados (ONNX, `fllama` en
> Android, `jniLibs`). El estado vigente está en `docs/09` y en el README.

> Prioridades derivadas de `docs/09-known-issues.md`. Los identificadores `Fx` referencian ese documento.

## Estado (tras Fase 1 de estabilización)

**✅ Completado y verificado:**
- Fase 1: F1 (FTS5 `rowid`), F2 (descarga reanudable + checksum + URLs
  configurables), F3 (`assert`), F6/F17 (tokenizer SentencePiece/Unigram), F10,
  F11, build en Flutter stable y limpieza de avisos.
- Fase 2: unificación de `IntentClassifier`, F5+F14 (re-indexado ONNX), F7
  (persistencia de PDFs), F8 (contador), extracción de TF-IDF/coseno a módulo
  puro testeable. `flutter analyze` → 0 issues.

**⏳ Pendiente (Fase 3 en adelante):** F4 (`IV`/`IM`), F9 (streaming real),
F12 (binarios `llama-*`), F15 (cifrado de auditoría), versionado incoherente,
refactors de `AppState`/`ModelManager` (DI), isolates para embeddings/inferencia,
saneo ejecutable de `widget_test.dart`.

## Estado por plataforma

> **Corregido el 21/12/2026 (Fase 0).** Esta sección decía que la web estaba
> «⛔ RETIRADA» y que Android usaba `fllama`/`onnxruntime`/`jniLibs`. El código
> lo desmiente: `web/` existe, se compila y publica con
> `.github/workflows/pages.yml`, y Android usa `packages/vierordt_llm`
> (`engine_factory_io.dart`). La tabla vigente es **la del README**
> («Estado por sustrato»); no se duplica aquí para que no vuelva a divergir.

**Fase 0 (medir antes de afirmar), 21/12/2026:** documentación coherente, CI de
análisis y tests por PR, API local más fiel a OpenAI, evaluación del RAG
(`docs/21-evaluacion-rag.md`), benchmark por sustrato
(`docs/22-benchmark-sustratos.md`) y finalidad prevista
(`docs/20-finalidad-prevista.md`).

## Estrategia de inferencia · mediano plazo (modelo propio en centro de datos)

> **Posibilidad estratégica declarada.** En el mediano plazo se contempla alojar
> un **modelo de IA propio de frontera** en un centro de datos propio y que
> Vierordt pueda **acceder a él de forma remota**, además (no en lugar) del motor
> on-device.

**Sí es viable, y la arquitectura ya está preparada para ello.** La coordinación
de inferencia se hace contra la interfaz **`InferenceEngine`**
(`generation_coordinator.dart`), no contra el binding nativo directamente; hoy la
implementa `_FllamaEngine` (llama.cpp on-device). Un modelo remoto sería
**otra implementación** de esa misma interfaz (p. ej. `RemoteInferenceEngine`
sobre HTTPS/streaming) seleccionada por `ModelManager` — sin reescribir el chat,
el RAG ni la UI.

**Modelo de despliegue previsto (híbrido, no excluyente):**
- **On-device** como base offline garantizada (zonas sin conectividad).
- **Remoto (centro de datos propio)** cuando haya red y el usuario/consultorio lo
  habilite: mayor calidad (modelo de frontera) con el mismo pipeline RAG.
- Selección por **capacidad + conectividad + configuración**, con *fallback*
  automático a on-device si no hay red.

**Condiciones de habilitación (bloqueantes, deben resolverse ANTES):**
1. **Seguridad y PHI (Fase 4F, hoy diferida):** enviar consultas a un servidor
   saca datos clínicos del dispositivo. Exige TLS, autenticación, minimización de
   PHI y política de retención. Choca con el principio "offline por diseño" de
   `CLAUDE.md`, por lo que debe ser una **decisión de producto explícita** y
   opcional (opt-in), no un cambio silencioso.
2. **Abstracción de red:** nueva implementación de `InferenceEngine` + gestión de
   errores/timeout/reconexión (el watchdog de inactividad ya existente aplica).
3. **Infraestructura propia:** el centro de datos, el modelo y su servido
   (throughput, disponibilidad) son prerequisito externo al repositorio.

> Mientras tanto, **no** se añade red nueva al proyecto (sigue offline). Esta
> sección solo **deja constancia** de la dirección estratégica; su implementación
> se planifica cuando exista la infraestructura y se aborde la Fase 4F.

## Prioridad global

```mermaid
flowchart LR
    QW[Quick Wins] --> SMALL[Mejoras pequeñas]
    SMALL --> MED[Mejoras medianas]
    MED --> REFAC[Refactor grande]
    REFAC --> FUTURE[Mejoras futuras]
```

## Quick Wins (&lt; 1 hora)

| Acción | Referencia |
|--------|-----------|
| ✅ Reemplazar `assert(results.isNotEmpty…)` por un log | F3 |
| ⏳ Corregir `'IV'`/`'IM'` (mayúsculas) en `medTerms` | F4 · `database_service.dart` |
| ✅ Eliminar código muerto: `home_screen.dart`, `simple_markdown.dart` | F11 |
| ✅ Quitar dependencias sin uso: `shared_preferences`, `syncfusion_flutter_pdfviewer` | F11 |
| ✅ Mover `flutter_launcher_icons` / `flutter_native_splash` a `dev_dependencies` | F11 |
| ⏳ Unificar el versionado (pubspec / UI) | Versionado incoherente |
| ✅ Retirar el receiver `flutter_downloader` del manifest | F10 |

## Mejoras pequeñas (1–4 horas)

| Acción | Referencia |
|--------|-----------|
| ❌ **Purgar ficheros de `jniLibs` — REVERTIDO**: el borrado rompía el arranque (probado en A24). Directorio intacto (252 MB). Requiere prueba en dispositivo antes de reintentar | F12 |
| ✅ Corregir URL/nombre del modelo general (descarga reanudable + checksum) | F2 |
| ✅ Persistir el `path` real de los PDFs y copiarlos a almacenamiento propio | F7 |
| ✅ Unificar la clasificación de intención en un único `IntentClassifier` | (Fase 2) |

## Mejoras medianas (1–3 días)

| Acción | Referencia |
|--------|-----------|
| ✅ Resolver el bug FTS5 `rowid`/UUID (verificado a nivel SQL) | F1 |
| ✅ Tokenizer SentencePiece/Unigram correcto (paridad 140/140) | F6 |
| ✅ Invocar `migrateEmbeddings` al activar ONNX y re-indexar la semilla a 384-dim | F5, F14 |
| 🟡 Inferencia ONNX descargada a **isolate** (`OrtRunIsolate`) — sesión creada en el principal (patrón `OrtIsolateSession`), `run` por dirección; *fallback* en-hilo; **validar rendimiento en dispositivo (A24)** | Rendimiento (Fase 4E) |
| ✅ Verificación por checksum (SHA-256) de los modelos descargados | F2 |
| ⏳ Evaluar cifrado de la base de auditoría | F15 |
| ⏳ **Inferencia adaptativa por gama de dispositivo** (cobertura "todas las gamas" ↔ "frontera en PC"): detectar RAM/plataforma y escalar `_maxContextChars`, `nCtx`, `nThreads`, `topK` y el modelo por defecto. Hoy son constantes fijas conservadoras para gama baja (`llm_engine.dart:_maxContextChars=2000`, `model_manager.dart:nCtx=2048/nThreads=4`). Palancas: presupuesto de contexto ↑ y modelo mayor (Qwen2.5-7B/14B, Llama) en PC; ↓ en gama baja. Considerar *offload* GPU (`nGpuLayers`) donde el backend lo soporte. | Rendimiento / F9 |
| ⏳ **Watchdog consciente del *prefill***: hoy el temporizador de inactividad (120 s) incluye la evaluación del prompt; en gama baja un prompt grande puede agotar los 120 s antes del primer token. Alternativa: presupuesto de *primer token* separado del inter-token, o barra "procesando prompt…". Mitigado de raíz acotando el contexto, pero conviene formalizarlo. | Rendimiento / F9 |

## Refactor grande (1–2 semanas)

| Acción | Referencia |
|--------|-----------|
| Introducir inyección de dependencias (get_it/Riverpod), eliminar singletons y `AppState.testMode` | Arquitectura |
| Descomponer `AppState` (397 líneas) y `ModelManager` (492 líneas) por responsabilidad | SRP |
| Suite de tests unitarios (tokenizer, chunking, RRF, máquina de estados) + integración | `docs/09` §Testing |
| Migrar navegación a `go_router` | `docs/08` |

## Mejoras futuras

| Acción | Referencia |
|--------|-----------|
| Streaming real token a token si `fllama` lo soporta | F9 |
| Índice vectorial nativo (p. ej. sqlite-vec) en lugar de coseno en Dart | Rendimiento |
| Soporte multi-ABI (`armeabi-v7a`, `x86_64`) y verificación de compatibilidad | `jniLibs` solo arm64 |
| ⚠️ **Decisión de cobertura pendiente:** `jniLibs/` solo trae `arm64-v8a`, pero `android/app/build.gradle:56` declara `abiFilters "arm64-v8a", "x86_64"`. Un APK x86_64 se generaría **sin** las `.so` nativas de llama.cpp → fallo al cargar el LLM en emuladores/dispositivos x86_64. Decidir: (a) quitar `x86_64` de `abiFilters` para reflejar la realidad, o (b) añadir las `.so` x86_64. No corre en 32 bits (`armeabi-v7a`) por diseño. | `jniLibs` solo arm64 |
| ✅ `notifyListeners` de grano fino / `Selector` para el streaming (canal `streamingText` + `Selector` en `ChatScreen`) — validar en dispositivo | Rendimiento (Fase 4E) |
| Objetivo estratégico declarado: fine-tuning de modelos médicos latinoamericanos | `settings_screen.dart:213` |
| Motor remoto opcional: modelo propio de frontera en centro de datos (nueva impl. de `InferenceEngine`, híbrido con fallback on-device) — requiere Fase 4F | Ver §"Estrategia de inferencia · mediano plazo" |
