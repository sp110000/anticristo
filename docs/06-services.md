# 06 · Servicios

> Fuente: `lib/services/`. Todos los servicios son *singletons* o clases con métodos estáticos.

## Inventario

| Servicio | Tipo | Archivo |
|----------|------|---------|
| `DatabaseService` | Singleton (`.instance`) | `database_service.dart` |
| `RagService` | Singleton (`.instance`) | `rag_service.dart` |
| `OnnxEmbedder` | Singleton (`.instance` / `create()`) | `onnx_embedder.dart` |
| `OnnxTokenizer` | Singleton (`.instance` / `create()`) | `onnx_tokenizer.dart` |
| `UnigramTokenizer` | Clase Dart puro (sin Flutter) | `unigram_tokenizer.dart` |
| `IntentClassifier` | Clasificación de intención/categoría (fuente única, Dart puro) | `intent_classifier.dart` |
| `VectorMath` | Similitud de coseno (rama semántica ONNX, Dart puro) | `vector_math.dart` |
| `orderByIds` | Preserva el orden BM25 al cargar chunks (Dart puro) | `ranking_util.dart` |
| `buildFtsMatchQuery` | Construye el `MATCH` de FTS5 (`OR` + sanitización) | `database/fts_query.dart` |
| `ModelManager` | Singleton + `ChangeNotifier` | `model_manager.dart` |
| `GenerationCoordinator` | Serializa/aborta generaciones por contexto (evita "context is busy"); Dart puro | `generation_coordinator.dart` |
| `ConversationExporter` | Exporta una consulta a PDF/texto (Fase 4C) | `conversation_exporter.dart` |
| `FavoritesStore` | Favoritos de consultas en JSON propio (Fase 4D, sin esquema) | `favorites_store.dart` |
| `ModelDownloader` | Descarga reanudable + checksum | `model_downloader.dart` |
| `LLMEngine` | Clase con miembros `static` | `llm_engine.dart` |
| `PDFProcessor` | Clase con miembros `static` | `pdf_processor.dart` |
| `TrabajoEnCurso` | Singleton; Android: mantiene viva una tarea larga | `platform/trabajo_en_curso.dart` |

## Responsabilidades

### `DatabaseService`
Fachada sobre Drift. Métodos principales:
- Conversaciones: `getConversations`, `createConversation`, `updateConversationTitle`, `deleteConversation`.
- Mensajes: `getMessages`, `saveMessage`, `saveAuditLog`.
- Conocimiento: `searchRelevantChunks`, `searchCandidateChunksFTS`, `getDocuments`, `createDocument`, `saveChunk`, `getAllChunks`, `updateChunkEmbedding`, `deleteDocument`.
- Citas (Fase 4A): `getMessageCitations(messageId)` → `List<SourceCitation>` reutilizando `AuditLogs.ragChunksIds` + `knowledge_chunks` (sin duplicar datos; ver `citation_util.dart` para la lógica pura de parseo/orden).
- Recuperación léxica **BM25** (`searchRelevantChunks`, `searchCandidateChunksFTS` vía FTS5); estático `cosineSimilarity` (rama semántica). *(Se eliminó `generateEmbedding`/TF-IDF de vocabulario fijo — fase RAG-1.)*
- `initialize` + `_seedMedicalKnowledge` (semilla de 15 fragmentos).

### `RagService`
- `init` (carga ONNX), `retrieve` (híbrido + RRF), `_retrieveOnnx`, `encodeText`, `migrateEmbeddings`, `buildContext`, `getSources`, `engineLabel`, `isOnnxActive`.

### `TrabajoEnCurso`
Al salir de la app se suelta el modelo (`main.dart`, `didChangeAppLifecycleState`) para que
Android no la cierre por memoria. Mientras hay una tarea de Code, una respuesta o la descarga
del modelo, `TrabajoService.kt` (servicio en primer plano) la mantiene viva con un aviso y el
modelo no se suelta. El aviso no lleva texto de la persona: se ve con el teléfono bloqueado.
Sin permiso de avisos o sin servicio, funciona como antes. Pruebas en
`test/trabajo_en_curso_test.dart`; **sin verificar en un teléfono**.

### `OnnxEmbedder` / `OnnxTokenizer` / `UnigramTokenizer`
- `OnnxEmbedder.encode(text)` → 384-dim (mean pooling + L2).
- `OnnxTokenizer.create()` carga `tokenizer_spm.json` y delega en `UnigramTokenizer`.
- `UnigramTokenizer.encode(text)` → `input_ids`, `attention_mask`, `token_type_ids`
  con tokenización **SentencePiece/Unigram** (NFKC + Viterbi).

### `ModelDownloader`
- `download(...)` descarga reanudable (HTTP Range) + verificación SHA-256 +
  escritura atómica (`.part` → destino). Errores tipificados (`DownloadException`).
  Usado por `ModelManager.downloadModel`. Ver `docs/05-llm-system.md`.

### `ModelManager`
- Descarga/carga/unload de GGUF; auto-unload; `generateStream`. Ver `docs/05-llm-system.md`.

### `LLMEngine`
- `chat(history, userMessage, ragContext, intent)`; selección de motor; *system prompt*; heurístico.

### `PDFProcessor`
- `processFile(file, fileName)` → `ProcessingResult` (chunks).
- Sub-pasos: extracción (`syncfusion_flutter_pdf`), OCR condicional (`pdfx` rasteriza a PNG + ML Kit vía `InputImage.fromFilePath`), detección de tablas/secciones, limpieza con RegExp, chunking recursivo (`_createChunks` / `_recursiveSplit`), categorización (`IntentClassifier`).

## Dependencias entre servicios

```mermaid
flowchart LR
    AS[AppState] --> DBS[DatabaseService]
    AS --> RAG[RagService]
    AS --> LLM[LLMEngine]
    AS --> PDF[PDFProcessor]
    RAG --> DBS
    RAG --> OE[OnnxEmbedder]
    OE --> OT[OnnxTokenizer]
    LLM --> MM[ModelManager]
    PDF --> DBS
    DBS --> DRIFT[(Drift)]
    MM --> FLLAMA[fllama]
    OE --> ORT[onnxruntime]
```

## Acoplamientos a tener en cuenta

- `RagService` usa métodos **estáticos** de `DatabaseService` (`cosineSimilarity`, `generateEmbedding`) — la lógica de similitud/embedding TF-IDF vive en el servicio de BD (`rag_service.dart:144,172`).
- La clasificación por palabras clave está **duplicada** en `AppState._classifyIntent`, `PDFProcessor._inferCategory` y `DatabaseService._seedMedicalKnowledge.inferCategory` (ver `docs/09-known-issues.md`).
- Todos los consumidores acceden a los servicios por `.instance` (no hay inyección de dependencias).

## Flujo típico de un servicio (importar PDF)

```mermaid
sequenceDiagram
    participant KS as KnowledgeScreen
    participant AS as AppState
    participant PDF as PDFProcessor
    participant RAG as RagService
    participant DBS as DatabaseService

    KS->>AS: pickAndProcessDocument()
    AS->>DBS: createDocument(fileName)
    AS->>PDF: processFile(file, fileName)
    PDF-->>AS: ProcessingResult(chunks)
    loop por cada chunk
        AS->>RAG: encodeText(chunk.content)
        RAG-->>AS: embedding
        AS->>DBS: saveChunk(chunk + embedding)
    end
    AS->>DBS: loadDocuments()
```
