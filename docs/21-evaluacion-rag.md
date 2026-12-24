# 21 · Medidas de la búsqueda en documentos

Banco: `test/rag_eval/` (139 preguntas en varios idiomas y alfabetos sobre 25 archivos y
tres manuales inventados). Recorre el camino real de la app: lee cada archivo, lo
trocea, lo indexa y busca. Una pregunta acierta si el fragmento con la respuesta sale
entre los N primeros.

```bash
VIERORDT_LLM_LIB=… VIERORDT_EMBED_MODEL=e5.gguf VIERORDT_VISION_DIR=carpeta FALLOS=1 \
  flutter test test/rag_eval/rag_eval_test.dart
```

Sin las variables mide solo la búsqueda por palabras. `VIERORDT_VISION_DIR` lleva los
dos ficheros de PaddleOCR-VL con sus nombres de descarga.

## Resultado

| Versión | 1.º | 3 primeros | 6 primeros | MRR |
|---|---|---|---|---|
| 1.9.0, palabras | 0,460 | 0,532 | 0,532 | 0,493 |
| 1.9.0, con e5 | 0,576 | 0,683 | 0,691 | 0,627 |
| Ahora, palabras | 0,719 | 0,820 | 0,820 | 0,769 |
| Ahora, con e5 | 0,849 | 0,935 | 0,957 | 0,891 |
| Ahora, con e5 y «Leer imágenes» | 0,878 | 0,964 | 0,986 | 0,920 |
| Ahora, con EmbeddingGemma y «Leer imágenes» | 0,914 | 0,957 | 0,986 | 0,942 |

Las 4 preguntas cuya respuesta está en una imagen pasan de 0 a 4 aciertos con «Leer
imágenes». Son pocas: demuestran que funciona, no cuánto acierta con fotos difíciles.

## Modelos de búsqueda

`tool/rag_eval/comparar_modelos.py`, con los mismos fragmentos más otros de relleno
hasta 1500 y 135 preguntas:

| Modelo | 1.º | 3 primeros | 5 primeros | MRR | Por fragmento |
|---|---|---|---|---|---|
| Palabras | 0,711 | 0,793 | 0,822 | 0,759 | |
| e5 + palabras | 0,844 | 0,941 | 0,948 | 0,894 | 107 ms |
| EmbeddingGemma + palabras | 0,859 | 0,956 | 0,978 | 0,910 | 493 ms |

Tiempos en 4 núcleos compartidos con otras tareas: valen para comparar, no como cifra
absoluta. EmbeddingGemma se ofrece como opción y e5 sigue por defecto porque pesa la
cuarta parte. Con 8 preguntas ajenas a los documentos, el umbral de EmbeddingGemma
(0,26) descarta 7; el de e5 (0,78) descarta 2.

**Descartados**
- **Reordenador** (bge-reranker-v2-m3): más de 6 s de CPU por pregunta para 20
  candidatos. Inviable en un móvil. Se paró la medida, así que no hay cifra de acierto.
- **bge-m3**: con 95 fragmentos acierta parecido a EmbeddingGemma (MRR 0,930 frente a
  0,942) y tarda el triple.
- **Qwen3-Embedding 0.6B**: sin medir; ocupa casi el doble que EmbeddingGemma.

## Respuestas con un modelo real

Gemma 4 e2b Q4, mediante `AppState` (`test/documentos/fuentes_e2e_test.dart`):

| Preguntas | Normal | «Leer a fondo» |
|---|---|---|
| Comparan dos documentos (12) | 11 | 11 |
| Encadenan datos (8) | 5 | 8 |

«Leer a fondo» solo mejora las que encadenan datos. No se ha medido con otros modelos.

## Lectura de imágenes

PaddleOCR-VL 1.8 Q8 en 4 núcleos: 13–18 s por figura y unos 55 s por página. Segundas
preguntas sobre la misma imagen (tabla, gráfico) reutilizan lo ya visto.

Web: probado en Chromium con el puente y la CSP de la app (`E2E_VISION=carpeta
scripts/e2e_web.sh`). Lee bien la tabla de horarios, pero tarda 152 s con 3 hilos, unas
ocho veces más que en nativo.

**Sin verificar:** Android y Windows (solo Linux x64), Safari y Firefox.
