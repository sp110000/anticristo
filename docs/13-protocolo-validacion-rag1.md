# 13 · Protocolo de validación — Fase RAG-1 (recuperación BM25)

> Procedimiento reproducible de principio a fin para validar en un teléfono
> Android que el pipeline de IA recupera correctamente, cita las fuentes y es
> estable ante múltiples consultas. Todo se apoya en el trazado `[PIPE]` que
> imprime la app en debug.

## 0. Requisitos

- Flutter **3.38.10** (tu entorno), Android SDK, un teléfono con depuración USB.
- Git LFS instalado (para materializar el modelo ONNX de 470 MB).

## 1. Rama a usar

```bash
git fetch origin
git checkout claude/lili-architecture-analysis-s8rw99
git pull origin claude/lili-architecture-analysis-s8rw99
```

## 2. Materializar los assets grandes (ONNX / librerías nativas)

```bash
git lfs install
git lfs pull
# Verifica que el modelo NO es un puntero (debe pesar ~470 MB, no 134 bytes):
ls -la assets/models/minilm.onnx
```
> Si `minilm.onnx` pesa 134 bytes, ONNX **no** cargará y el sistema usará solo
> BM25 (que igualmente funciona). Para probar la ruta semántica, debe pesar ~470 MB.

## 3. Compilar y ejecutar en el teléfono (con logs a la vista)

```bash
flutter pub get
flutter devices                 # confirma que el teléfono aparece
flutter run --debug             # deja esta terminal abierta: aquí salen los logs [PIPE]
```
> Alternativa para capturar a fichero: `flutter run --debug 2>&1 | tee lili.log`

## 4. PDF a importar

Usa un **libro/manual médico real** (idealmente el de ~155 páginas del VIH que ya
probaste). Características que debe tener:
- Texto **seleccionable** (no escaneado; si es escaneado, el OCR igualmente lo
  procesa pero más lento).
- Que trate temas **fuera del vocabulario semilla** (VIH, diabetes, tuberculosis,
  lupus, EPOC…) — justo lo que antes fallaba.

Impórtalo en la app: pestaña **Conocimiento → (botón de importar) →** elige el PDF.
En los logs verás el progreso; al terminar, el documento aparece en la lista con su
número de fragmentos (~340).

## 5. Preguntas exactas a realizar

En una conversación nueva (pestaña **Chat → nueva consulta**), pregunta, una a una:

1. `¿Qué es el VIH?`
2. `¿Cuál es el tratamiento de la tuberculosis?`
3. `¿Qué criterios diagnósticos tiene el lupus?`
4. `¿Qué es la diabetes tipo 2?`

## 6. Respuestas esperadas

- La respuesta debe **basarse en el contenido del libro** (no una definición
  genérica ni incorrecta como *"el VIH causa hepatitis B y C"*).
- Debajo de cada respuesta debe aparecer la sección plegable **"Fuentes: …"**.
- Al **expandirla**, debe mostrar el/los **fragmento(s)** con su **documento** y un
  **id de chunk**, y poder desplegar el **texto fuente**.

## 7. Logs a revisar (trazado `[PIPE]`)

Para la pregunta *"¿Qué es el VIH?"* deberías ver, en orden:

```
[INFO] AppState: [PIPE] sendMessage query="¿Qué es el VIH?" intent="general"
[INFO] RagService: [PIPE] retrieve query="¿Qué es el VIH?" onnxReady=true topK=3 category=general
[INFO] DatabaseService: [PIPE] searchCandidateChunksFTS: FTS candidatos=NN category=general
[INFO] RagService: [PIPE] onnx: queryDim=384 candidatosFTS=NN
[FINE] RagService: [PIPE] onnx cand id=abc12345 dim=384 score=0.6xx
[INFO] RagService: [PIPE] onnx: N chunk(s) superaron el umbral 0.25
[INFO] DatabaseService: [PIPE] searchRelevantChunks: BM25 candidatos=NN category=general
[INFO] DatabaseService: [PIPE] searchRelevantChunks -> N chunk(s) por BM25
[INFO] RagService: [PIPE] retrieve hibrido: semantico=N keyword=N
[INFO] RagService: [PIPE] retrieve final -> N chunks: [abc12345, ...]
[INFO] AppState: [PIPE] sendMessage: RAG devolvió N chunk(s); fuentes=[Nombre del PDF]
[INFO] LLMEngine: [PIPE] LLM intent="general" modelo=general ragContext=N chunk(s)
[INFO] LLMEngine: [PIPE] LLM: motor NATIVO general, promptLen=XXXX, contextoIncluido=true
[INFO] AppState: [PIPE] audit: messageId=... ragChunksIds="id1,id2,..." (N chunk(s))
```

## 8. Confirmar que ONNX está funcionando

- Al arrancar: `[INFO] RagService: ONNX embedder listo. Dim=384`.
  - Si en su lugar ves `[WARNING] RagService: ONNX no disponible, usando
    recuperación léxica BM25 (FTS5).` → ONNX **no** cargó (revisa el paso 2).
- En cada consulta: `[PIPE] retrieve ... onnxReady=true`.
- **Clave de dimensiones:** en `[PIPE] onnx cand ... dim=384` los candidatos deben
  ser **384**. Si ves `dim=0`, ese chunk se importó sin ONNX; abre **Ajustes** y
  lanza la re-indexación (migrateEmbeddings) o reimporta con ONNX activo.

## 9. Confirmar que el RAG recuperó los chunks correctos

- `[PIPE] retrieve final -> N chunks: [...]` con **N ≥ 1** (antes era 0).
- `[PIPE] searchRelevantChunks: BM25 candidatos=NN` con **NN ≥ 1**.
- Cruza el `id` de `retrieve final` con el que muestra la cita en la UI: deben
  coincidir. El fragmento expandido debe hablar **del tema preguntado**.

## 10. Confirmar que las citas aparecen

- En la UI: sección **"Fuentes: <PDF>"** bajo la respuesta; al expandir, fragmento
  + id + texto.
- En logs: `[PIPE] audit: ... ragChunksIds="id1,id2,..."` **no vacío**. Si es `""`,
  es que `retrieve` devolvió 0 (revisa pasos 8–9).

## 11. Verificar que no hay regresiones

- **Semilla:** sin importar nada, pregunta `¿Cómo manejo una sepsis en el campo?`
  → debe recuperar el chunk de sepsis de la guía semilla (`[PIPE] retrieve final ->
  1..3 chunks`) y citarla.
- **Borrado:** borra el documento del libro en **Conocimiento**; vuelve a abrir la
  conversación previa y expande "Fuentes": debe **degradar** (mostrar solo el
  nombre del documento) **sin crash** (comportamiento verificado en Fase 4A).
- **Herramientas / navegación:** las 4 pestañas y las calculadoras siguen operando.
- `flutter analyze` en el repo: **0 issues** fuera de código generado.

## 12. Estabilidad ante múltiples consultas (`context is busy`)

1. Haz **6–8 preguntas seguidas** en la misma conversación. No debe aparecer
   `PlatformException(500) ... context is busy`.
2. Prueba el caso de **cancelación**: envía una pregunta y, **mientras responde**,
   sal del chat (flecha atrás) y entra de nuevo; repite 3–4 veces y vuelve a
   preguntar. Prueba también: cambiar de conversación, cerrar y reabrir la
   pantalla, y preguntar de inmediato tras cancelar.
   - **Esperado (BUG 2 corregido):** **nunca** debe aparecer
     `PlatformException(500, context is busy)`. En los logs, al cancelar verás
     `[PIPE] generateStream cancelado -> stopCompletion(general)`; la siguiente
     consulta arranca sin error. La generación se **serializa por contexto** y se
     **aborta** con `stopCompletion` (ver `GenerationCoordinator`).

---

## Resultado esperado (criterio de éxito de RAG-1)

Para las 4 preguntas del paso 5: `retrieve final -> N≥1`, la respuesta usa el
contexto del libro, y las **fuentes aparecen** con su fragmento. Antes de RAG-1,
esas mismas preguntas daban `retrieve final -> 0`, respuesta alucinada y sin citas.
