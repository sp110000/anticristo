# Anticristo — IA local, en tu dispositivo

**Anticristo** (antes Vierordt; el paquete Dart y los identificadores internos
siguen llamándose `vierordt` para no romper instalaciones) ejecuta modelos de lenguaje en formato **GGUF** de forma 100 %
offline: en el navegador o como aplicación nativa. Arrastras un `.gguf`, empiezas
a conversar y, si quieres, añades documentos PDF para que el modelo los use como
contexto. Ni el modelo ni tus documentos ni tus conversaciones salen del
dispositivo.

Construido en Flutter. Un único código para web, escritorio y Android.

## Arquitectura

El punto de diseño central es que **cada capa que depende de la plataforma vive
detrás de una interfaz Dart puro**, y la implementación se elige con *imports
condicionales* (`export … if (dart.library.js_interop) …`). No con `kIsWeb`: es
una constante de *runtime* y obligaría a que ambas ramas compilaran en las dos
plataformas (los motores nativos no compilan a web).

```
┌──────────────────────────────────────────────────────────────────┐
│                    UI  (screens/ · widgets/)                     │
└───────────────────────────────┬──────────────────────────────────┘
                                ▼
┌──────────────────────────────────────────────────────────────────┐
│                       AppState  (provider)                       │
└───────────────────────────────┬──────────────────────────────────┘
              ┌─────────────────┴──────────────────┐
              ▼ contexto                           ▼ generación
┌──────────────────────────────┐      ┌────────────────────────────┐
│         RagService           │      │        LLMEngine           │
│  BM25 (FTS5) + embeddings    │      │  prompt = sistema +        │
│  fusionados con RRF          │      │  contexto + pregunta       │
└──────────────┬───────────────┘      └─────────────┬──────────────┘
               ▼                                    ▼
┌──────────────────────────────┐      ┌────────────────────────────┐
│      DatabaseService         │      │       ModelManager         │
│  Drift · SQLite · FTS5       │      │  ciclo de vida y memoria   │
└──────────────────────────────┘      └─────────────┬──────────────┘
                                                    ▼
                                      ┌────────────────────────────┐
                                      │      InferenceEngine       │
                                      │  nativo → vierordt_llm     │
                                      │  web    → wllama (WASM)    │
                                      └────────────────────────────┘
```

Interfaces seleccionadas por plataforma: motor de inferencia
(`services/engine/`), almacén de modelos (`services/storage/`), embeddings
(`services/embedding/`), conexión de base de datos
(`services/database/connection/`), importación de documentos
(`services/import/`) y exportación (`services/conversation_exporter*.dart`).

## Componentes destacados

- **RAG híbrido**: recuperación léxica BM25 sobre FTS5 + recuperación semántica
  opcional (multilingual-e5-small en GGUF, 384-dim, con prefijos `query: ` /
  `passage: `), fusionadas con *Reciprocal Rank Fusion* (`docs/04`). Sin documentos importados, el modelo responde en modo conversacional.
- **API local compatible con OpenAI** (solo escritorio, desactivada por
  defecto): `lib/services/server/local_api_server_io.dart`.
- **Descarga de modelos GGUF** (`ModelDownloader`): reanudable (HTTP Range),
  verificación de checksum SHA-256, URLs configurables.
- **Streaming de grano fino**: durante la generación solo se reconstruye la
  burbuja activa, no la pantalla entera.
- **100 % offline**: sin telemetría. La única red posible es la descarga de un
  modelo, si el usuario la solicita.

## Estado por sustrato

Tabla **única** de referencia (las demás páginas remiten aquí). Revisada contra
el código el 21/12/2026. «Verificado» significa ejecutado por alguien en ese
sustrato, con la fuente indicada; lo demás es lectura de código.

| Sustrato | Motor (selección: `services/engine/engine_factory_io.dart`, `engine_factory_web.dart`) | Estado |
|---|---|---|
| Android arm64 | `vierordt_llm` (llama.cpp actual, submódulo) | ✅ Verificado en dispositivo (Samsung S22, `CLAUDE.md`) |
| Windows x64 | `vierordt_llm` | ✅ Verificado por el usuario (v1.1.3, CPU sin AVX2); compilado en CI (`windows.yml`) |
| Linux x64 | `vierordt_llm` | ✅ App compilada y arrancada; generación verificada con un GGUF real (Qwen2.5 0.5B, `packages/vierordt_llm/README.md:28`) |
| iOS | `fllama` vendorizado (llama.cpp antiguo, sin `gemma3`) | 🟡 Sin verificar (requiere Mac) |
| macOS | ninguno | ⛔ Sin motor (`docs/09` D1) |
| Web (navegador) | wllama 4.1.0 (WASM) | ✅ Publicada en https://anticristo.historiasclinicas.net/ por `.github/workflows/pages.yml` en cada push a `main` (despliegues en verde); e2e en Chromium en CI (`scripts/e2e_web.sh`). Solo Chromium verificado |
| GPU (Vulkan) | módulo `ggml-vulkan` opcional | 🟠 Experimental, desactivada por defecto; solo probada con Mesa llvmpipe |

Rendimiento por sustrato: `docs/22-benchmark-sustratos.md`. Problemas
abiertos: `docs/09-known-issues.md`. Historial: `CHANGELOG.md`.

## Documentación

La documentación técnica vive en [`docs/`](docs/README.md): arquitectura, base de
datos, pipeline RAG, sistema LLM, servicios, estado, navegación, problemas
conocidos, roadmap y reglas de desarrollo. Guía para Claude Code en `CLAUDE.md`.

## Desarrollo

```bash
flutter pub get                                          # dependencias
dart run build_runner build --delete-conflicting-outputs # regenerar Drift (*.g.dart)
dart format .                                            # formato
flutter analyze                                          # análisis estático
dart test test/fts_query_test.dart                       # tests de lógica pura
flutter test                                             # tests de widget (requiere sqlite3 nativo)
bash scripts/build_web.sh                                # bundle web (no `flutter build web` a secas)
git lfs pull                                             # materializar librerías nativas
```

## Licencia

Software propietario. © 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
Ver [LICENSE](LICENSE) y los componentes de terceros en [NOTICE](NOTICE). Que este repositorio sea visible no concede ningún permiso de uso.
