# 04 · Pipeline RAG

> Revisado contra el código el 21/12/2026 (Fase 0 del informe «medir antes de
> afirmar»). Sustituye a la versión anterior, que describía el embedder ONNX
> MiniLM y el filtrado por categoría: **ambos se retiraron** (ver `docs/09`,
> F5/F6/F14/F16/F17/F20/T6 obsoletos). Donde el texto antiguo y el código
> discrepaban, manda el código.

Fuentes: `lib/services/rag_service.dart`, `lib/services/embedding/`,
`lib/services/database_service.dart`, `lib/services/pdf_processor.dart`,
`lib/services/llm_engine.dart`.

## Visión general

Dos ramas de recuperación fusionadas con *Reciprocal Rank Fusion*
(`rag_service.dart:8-14`):

1. **Léxica (siempre disponible):** FTS5/BM25 en SQLite
   (`DatabaseService.searchRelevantChunks`, `database_service.dart:233`).
2. **Semántica (opcional):** embeddings de **multilingual-e5-small en GGUF**,
   384 dimensiones, ejecutados por el mismo llama.cpp que el chat
   (`GgufEmbedder`, `embedding/gguf_embedder.dart`; en web, segunda instancia
   de wllama, `embedding/web_embedder.dart`). Solo si la persona lo instala
   desde Gestión de modelos.

Sin modelo de embeddings la recuperación es solo BM25
(`rag_service.dart:100-108`). Sin documentos importados no hay contexto y el
modelo responde en modo conversacional.

## Indexado

- **Troceado:** `PdfProcessor`, partición recursiva por `\n\n`, `\n`, `. `, ` `
  con `chunkSize = 1024` caracteres y `overlap = 200`
  (`pdf_processor.dart:37-38`, `231-280`).
- **Vector de cada fragmento:** `RagService.encodeText` → `_embedder.encode(text)`
  con `query: false` por defecto (`rag_service.dart:210-212`,
  `embedding/embedder.dart:31`), es decir, con el prefijo **`passage: `**.
  Sin modelo semántico se guarda un vector vacío (`rag_service.dart:218`).
- **Re-indexado:** `migrateEmbeddings` (`rag_service.dart:227`) re-codifica
  todos los fragmentos si el marcador `embedding_index` no coincide con
  `EmbeddingModel.sha256` (los vectores quedan ligados al SHA del modelo).

## Prefijos de e5 (comprobado por lectura)

`EmbeddingModel.query` / `EmbeddingModel.passage` (`embedding_model.dart:30-31`)
y su uso en `gguf_embedder.dart:73-74` y `web_embedder.dart:69`:

| Texto | Llamada | Prefijo |
|---|---|---|
| Pregunta | `_embedder.encode(query, query: true)` (`rag_service.dart:177`) | `query: ` |
| Fragmento al indexar | `_embedder.encode(text)` (`rag_service.dart:212`, `243`) | `passage: ` |

Es el uso recomendado para la familia e5. Vector normalizado L2; dimensión
`EmbeddingModel.dimension = 384` (`embedding_model.dart:18`).

## Recuperación (`RagService.retrieve`, `rag_service.dart:92-162`)

Parámetro `topK` (por defecto 3). `category` se conserva solo por firma: **no
filtra** (`database_service.dart:227-232`).

**Rama léxica** (`database_service.dart:233-260`):
1. `knowledgeDao.searchFts(query)` → IDs ordenados por `rank` BM25 de FTS5.
2. Se cargan los `topK × 5` primeros y se **reordenan** según BM25 (SQL `IN` no
   conserva el orden).
3. Umbral: el fragmento debe contener al menos `minTermHits(n)` de los términos
   informativos de la pregunta (`informativeTerms`, sin palabras vacías).
4. Se devuelven `topK` (en la rama híbrida, `topK × 2`).

**Rama semántica** (`_retrieveOnnx`, `rag_service.dart:172-206`; el nombre es
histórico, ya no usa ONNX):
1. Embedding de la pregunta con `query: `.
2. Coseno contra **todos** los fragmentos (no se prefiltra con FTS) con vector
   de la misma dimensión.
3. Umbral `EmbeddingModel.minSimilarity = 0.78` (`embedding_model.dart:36`),
   `topK × 2` resultados.
4. Si el embedding de la pregunta falla, se sigue solo con BM25
   (`rag_service.dart:114-121`).

**Fusión RRF** (`rag_service.dart:127-157`), `k = 60`:

```
score(chunk) = Σ_listas 1 / (60 + rank_en_lista)
```

Se ordena por puntuación y se devuelven los `topK` primeros.

> `DatabaseService.searchCandidateChunksFTS` (`database_service.dart:270`) sigue
> existiendo pero `retrieve` ya no lo usa.

## Prompt final y citas

`LLMEngine._buildFullMessage` (`llm_engine.dart:163-200`):

- Acota el contexto a `_maxContextChars = 2000` caracteres en orden de RRF,
  truncando el fragmento que cruza el límite.
- Cada fragmento se numera: `Fragmento N (documento, ubicación): texto`,
  entre `CONTEXTO DE TUS DOCUMENTOS:` y `FIN DEL CONTEXTO.`.
- El historial lo añade `PromptBuilder` con presupuesto por contexto del modelo.

Las citas de la UI no se extraen del texto del modelo: salen de
`AuditLogs.ragChunksIds` (`citation_util.dart`). Que el texto del modelo no
cite un fragmento inexistente se comprueba con `citasInvalidas`
(`lib/services/rag_eval.dart`).

## Evaluación

Gold set, método y números actuales (BM25, denso, RRF): `docs/21-evaluacion-rag.md`.
