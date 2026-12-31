# 03 · Base de datos

> Fuente: `lib/services/database/tables.dart`, `daos.dart`, `database.dart`, `lib/services/database_service.dart`.

## Motor

- **ORM:** `drift` (^2.15.0) con generación de código (`build_runner` + `drift_dev`).
- **Backend:** SQLite nativo (`NativeDatabase`, `sqlite3_flutter_libs`).
- **Búsqueda de texto completo:** FTS5.
- **Fichero:** `lili.db` (`vierordt_v2.db` hasta la 1.26.0; se le cambia el nombre al abrir) en `getApplicationDocumentsDirectory()` (`database.dart:79-85`).
- **Versión de esquema:** `schemaVersion = 4` (`onCreate` + `onUpgrade`).

## Tablas

Definidas en `tables.dart`. Todas usan `id` de tipo `TEXT` como clave primaria (UUID generado con `uuid`).

### `Conversations` (`ConversationEntry`)
| Columna | Tipo | Notas |
|---------|------|-------|
| id | TEXT | PK |
| title | TEXT | |
| createdAt | DateTime | |
| updatedAt | DateTime | |
| messageCount | INTEGER | default 0 |
| cuadernoId | TEXT? | FK → Cuadernos.id (v3) |

### `Messages` (`MessageEntry`)
| Columna | Tipo | Notas |
|---------|------|-------|
| id | TEXT | PK |
| conversationId | TEXT | FK → Conversations.id |
| role | TEXT | `user` / `assistant` / `system` |
| content | TEXT | |
| timestamp | DateTime | |
| sources | TEXT? | JSON con nombres de documentos fuente |

### `Documents` (`DocumentEntry`)
| Columna | Tipo | Notas |
|---------|------|-------|
| id | TEXT | PK |
| name | TEXT | |
| path | TEXT | ruta física o `internal://seed` |
| chunkCount | INTEGER | default 0 |
| addedAt | DateTime | |
| sizeKb | INTEGER | default 0 |

### `KnowledgeChunks` (`KnowledgeChunkEntry`)
| Columna | Tipo | Notas |
|---------|------|-------|
| id | TEXT | PK |
| documentId | TEXT | FK → Documents.id |
| documentName | TEXT | desnormalizado |
| content | TEXT | texto del fragmento, tal como se leyó |
| searchText | TEXT | claves de búsqueda en cualquier alfabeto (v3, `documentos/claves.dart`) |
| chunkIndex | INTEGER | |
| vector | BLOB? | vector: sus números de 32 bits seguidos (v4, `vector_math.dart`); nulo si no se ha calculado |
| categoria | TEXT? | `tratamiento` / `diagnostico` / `protocolo` / `general` |
| metadata | TEXT? | JSON (p. ej. `{"section": ...}`) |

### `Cuadernos` y `CuadernoDocumentos` (v3)
Un cuaderno agrupa documentos y conversaciones. `CuadernoDocumentos` une los dos
y guarda en `activa` si esa fuente cuenta al preguntar. Un documento puede estar
en varios cuadernos; borrar un cuaderno no borra sus documentos.

### `AuditLogs` (`AuditLogEntry`)
| Columna | Tipo | Notas |
|---------|------|-------|
| id | TEXT | PK |
| messageId | TEXT | FK → Messages.id |
| userQuery | TEXT | consulta del usuario |
| aiResponse | TEXT | respuesta generada |
| modelUsed | TEXT | etiqueta del motor |
| ragChunksIds | TEXT? | IDs de chunks usados (CSV) |
| timestamp | DateTime | |

## Relaciones

```mermaid
erDiagram
    Conversations ||--o{ Messages : contiene
    Documents ||--o{ KnowledgeChunks : contiene
    Messages ||--o| AuditLogs : audita
    KnowledgeChunks ||..|| knowledge_chunks_fts : "indexado por trigger"
```

- `Messages.conversationId → Conversations.id`
- `KnowledgeChunks.documentId → Documents.id`
- `AuditLogs.messageId → Messages.id`

## Índices y FTS5

Definidos en `database.dart` (`_createKnowledgeFts`, invocado desde `onCreate` y `onUpgrade`):

- Tabla virtual `knowledge_chunks_fts` sobre `search_text`, con `tokenize="unicode61 remove_diacritics 2"`.
- **Triggers de sincronización** (usan el `rowid` **entero** de `knowledge_chunks`):
  - `knowledge_chunks_ai` (AFTER INSERT) → `INSERT ... VALUES (new.rowid, new.search_text)`.
  - `knowledge_chunks_ad` (AFTER DELETE) → `DELETE FROM ... WHERE rowid = old.rowid`.
  - `knowledge_chunks_au` (AFTER UPDATE) → `DELETE` + `INSERT` por `rowid`.

> ✅ **Corregido (F1):** antes se insertaba `new.id` (UUID de texto) en el `rowid` de
> FTS5 (entero), lo que provocaba `datatype mismatch`. Ahora se indexa por el
> `rowid` entero de `knowledge_chunks`. Ver `docs/09-known-issues.md`.

La búsqueda por palabras clave se hace vía `KnowledgeDao.searchFts`, que mapea el
`rowid` de FTS de vuelta al `id` (UUID) con un `JOIN`:
```sql
SELECT kc.id AS id
FROM knowledge_chunks_fts
JOIN knowledge_chunks kc ON kc.rowid = knowledge_chunks_fts.rowid
WHERE knowledge_chunks_fts MATCH ? ORDER BY knowledge_chunks_fts.rank
```
`buildFtsMatchQuery` (`services/database/fts_query.dart`) convierte la pregunta en
claves con las mismas reglas que el texto y las une con `OR`; decide el orden de
BM25. Cada clave va entrecomillada, así que la puntuación y los operadores de FTS5
no rompen el `MATCH` (**F18**). Si FTS5 falla, `searchFts` devuelve una lista vacía.

## Embeddings y similitud

Los vectores se guardan en binario en `KnowledgeChunks.vector` y se cargan en
memoria (`documentos/indice_vectores.dart`) para compararlos con la pregunta. Ver
`docs/04-rag-pipeline.md`.

## Migraciones

**v2 → v3** (`database.dart`): solo añade columnas y tablas, calcula `search_text`
de los fragmentos que ya había y rehace el índice FTS5 con `unicode61`. Probada con
una base creada por la 1.9.0 (`test/migracion/v2_test.dart`): se conservan
conversaciones, documentos, fragmentos y vectores.

- El fichero de base de datos es `lili.db` (el nombre no cambia con el esquema).
- **v3 → v4**: los vectores pasan de texto JSON (`embedding`) a binario (`vector`), en una
  sola transacción. Probada con una base creada por la 1.26.1 (`test/migracion/v3_test.dart`).
- Cualquier cambio de esquema futuro exige incrementar `schemaVersion` y añadir el
  bloque `onUpgrade` correspondiente.

La base arranca vacía: no hay contenido de ejemplo.

## Flujo de persistencia

```mermaid
flowchart TD
    A[AppState] -->|createDocument / saveChunk| DBS[DatabaseService]
    A -->|saveMessage / saveAuditLog| DBS
    DBS -->|DAO| DAO[ConversationsDao / KnowledgeDao / AuditDao]
    DAO --> DB[(SQLite)]
    DB -->|trigger AFTER INSERT/UPDATE/DELETE| FTS[(knowledge_chunks_fts)]
    RAG[RagService] -->|searchFts / searchCandidateChunksFTS| DBS
```

Puntos de escritura relevantes:
- `saveMessage` recalcula `messageCount` de la conversación por conteo real (`database_service.dart:192-204`).
- `saveChunk` actualiza `chunkCount` del documento (`database_service.dart:300-310`).
- `deleteDocument` borra chunks (FK) y, si el `path` no es `internal://`, intenta borrar el fichero físico (`database_service.dart:160-184`).
