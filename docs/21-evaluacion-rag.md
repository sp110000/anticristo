# 21 · Evaluación del RAG (Fase 0)

> Medido el 21/12/2026 en este repositorio, **sin cambiar el algoritmo**.
> Cifras reproducibles con el comando de abajo. Es una línea base pequeña:
> sirve para detectar regresiones y comparar ramas, no para afirmar calidad
> general del RAG.

## Qué se mide

- **Gold set:** `test/rag_eval/gold.json`, 36 preguntas (12 por documento)
  sobre 3 documentos inventados y sin datos personales
  (`test/rag_eval/corpus/*.txt`): manual de una cafetera ficticia, ordenanza
  de huertos de un municipio ficticio y un texto divulgativo sobre el ciclo del
  agua. Cada pregunta lleva una **aguja**: texto literal del fragmento
  esperado; es relevante todo fragmento del documento que la contiene (robusto
  a cambios de troceado). Aproximadamente la mitad de las preguntas son
  paráfrasis que no comparten palabras clave con el texto.
- **PDFs fijos:** `test/rag_eval/pdfs/` (generados con
  `tool/rag_eval/generar_pdfs.py`, una página por `\f`) para importarlos en la
  app y repetir la prueba a mano. El test usa el **texto fuente**, no la
  extracción del PDF: la extracción y su limpieza (`_cleanAndDetectStructure`)
  no se evalúan aquí.
- **Métricas:** recall@k (¿hay un relevante entre los k primeros?) y MRR@10,
  de `lib/services/rag_eval.dart`.
- **Ramas** (fidelidad con la app detallada en la cabecera del test):
  BM25 con la misma DDL/consulta FTS5 y el mismo filtro de términos que
  `DatabaseService.searchRelevantChunks`; denso con e5-small GGUF, prefijos
  `query:`/`passage:` y umbral 0,78 de `EmbeddingModel`; RRF con la fórmula de
  `RagService.retrieve` (k = 60, `topK × 2` por rama); y la salida final de
  `retrieve()` con `topK = 3`.
- **Citas:** `citasInvalidas` comprueba de forma determinista que cada `[n]` o
  «Fragmento n» de una respuesta existe en el contexto (1..N). Probado con
  casos fijos; **no** se ha medido sobre respuestas reales de un modelo.

## Cómo reproducir

```bash
dart test test/rag_eval/rag_eval_test.dart            # solo BM25
VIERORDT_LLM_LIB=…/libvierordt_llm.so \
VIERORDT_EMBED_MODEL=…/multilingual-e5-small-q5_0.gguf \
  dart test test/rag_eval/rag_eval_test.dart          # + denso y RRF
```

La librería se compiló aquí con `cmake -G Ninja packages/vierordt_llm/src`
(llama.cpp `f6d944f`, CPU x86-64 con AVX-512); el GGUF de e5 es el de la
release `modelos` (SHA-256 `028f03b4…` = `EmbeddingModel.sha256`).

## Resultados (36 preguntas, 12 fragmentos)

| Rama | recall@1 | recall@3 | recall@5 | MRR@10 |
|---|---|---|---|---|
| BM25 (filtro de términos de la app) | 0,556 | 0,750 | 0,778 | 0,655 |
| `retrieve()` solo BM25, topK = 3 (sin modelo semántico) | 0,556 | 0,750 | 0,750 | 0,648 |
| Denso e5, sin umbral | 0,722 | 0,944 | 0,972 | 0,830 |
| Denso e5, umbral 0,78 (app) | 0,722 | 0,917 | 0,944 | 0,817 |
| RRF (app) | 0,722 | 0,944 | 0,972 | 0,840 |
| `retrieve()` híbrido, topK = 3 | 0,722 | 0,944 | 0,944 | 0,833 |

Lectura (hechos, no recomendaciones):

- Con solo BM25, **1 de cada 4 preguntas** no recibe el fragmento correcto
  entre los 3 que llegan al prompt; con e5 + RRF, 2 de 36.
- El umbral 0,78 descarta un acierto que el denso sin umbral sí tenía en el
  top-3 (0,944 → 0,917); la fusión lo recupera.
- **Limitación importante:** 12 fragmentos es un corpus muy pequeño; un
  ordenamiento al azar ya daría recall@3 = 0,25. Para decidir cambios de
  algoritmo (tamaño de fragmento, umbral, k de RRF, reranker) hace falta un
  corpus mayor y con distractores. Esta tabla es la línea base, no un techo.

## Pendiente (no medido)

- Extracción real de los PDFs en la app (Android, escritorio, web) y su efecto
  en el troceado.
- Rama densa en web (wllama) y en Android: mismos vectores que en escritorio
  no está comprobado.
- Validez de las citas en respuestas reales de modelos.
