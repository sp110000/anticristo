# Vierordt — IA local, en tu dispositivo

**Vierordt** ejecuta modelos de lenguaje en formato **GGUF** de forma 100 %
offline: en el navegador o como aplicación nativa. Arrastras un `.gguf`, empiezas
a conversar y, si quieres, añades documentos PDF para que el modelo los use como
contexto. Ni el modelo ni tus documentos ni tus conversaciones salen del
dispositivo.

Construido en Flutter. Un único código para web, escritorio y Android.

## Arquitectura

El punto de diseño central es que **cada capa que depende de la plataforma vive
detrás de una interfaz Dart puro**, y la implementación se elige con *imports
condicionales* (`export … if (dart.library.js_interop) …`). No con `kIsWeb`: es
una constante de *runtime*, obligaría a que ambas ramas compilaran en las dos
plataformas, y ni `fllama` ni `onnxruntime` compilan a web.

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
                                      │  nativo → fllama           │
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
  (embeddings ONNX MiniLM, 384-dim, en nativo), fusionadas con *Reciprocal Rank
  Fusion*. Sin documentos importados, el modelo responde en modo conversacional.
- **Tokenizer SentencePiece/Unigram** (`UnigramTokenizer`): normalización NFKC +
  segmentación por Viterbi con los *scores* del modelo. Validado idéntico a la
  referencia de SentencePiece.
- **Descarga de modelos GGUF** (`ModelDownloader`): reanudable (HTTP Range),
  verificación de checksum SHA-256, URLs configurables.
- **Streaming de grano fino**: durante la generación solo se reconstruye la
  burbuja activa, no la pantalla entera.
- **Anticristo Code**: agente de programación local sobre copias de tu proyecto
  (ver [`docs/anticristo-code.md`](docs/anticristo-code.md)).
- **Búsqueda en internet opcional**: apagada por defecto y con permiso en cada
  consulta (Wikipedia, OpenAlex y Stack Overflow).
- **100 % offline** salvo esa búsqueda: sin telemetría. La única red posible es la descarga de un
  modelo, si el usuario la solicita.

## Estado

En refactorización hacia Vierordt. El plan por fases, el análisis de acoplamiento
y los defectos ya verificados de la ruta web están en
[`docs/17-plan-dropgguf.md`](docs/17-plan-dropgguf.md).

Qué funciona y qué no, por plataforma:

| | Escritorio / Android | Web |
|---|---|---|
| Inferencia GGUF | `fllama` — ver **T4** en `docs/09` | `wllama`; en reescritura (fase 1) |
| Base de datos | SQLite nativo | sqlite3 WASM + OPFS |
| Embeddings semánticos | ONNX MiniLM | no disponible → solo BM25 |
| Texto de PDF | sí | sí |
| OCR de PDF escaneado | sí | no |
| Exportar a fichero | sí | no |

Estado detallado en `CHANGELOG.md` y `docs/09-known-issues.md`.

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
dart test test/unigram_tokenizer_test.dart               # tests de lógica pura
flutter test                                             # tests de widget (requiere sqlite3 nativo)
flutter build web --release                              # bundle web
git lfs pull                                             # materializar modelos .onnx y librerías .so
```

Regeneración de assets del modelo/tokenizer (opcional, en PC con Python):

```bash
pip install transformers torch sentencepiece onnx onnxruntime
python scripts/export_minilm_to_onnx.py
```

## Licencia

Software propietario. © 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
Ver [LICENSE](LICENSE) y los componentes de terceros en [NOTICE](NOTICE). Que este repositorio sea visible no concede ningún permiso de uso.
