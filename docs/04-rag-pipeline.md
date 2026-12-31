# 04 · Documentos y búsqueda (RAG)

> Fuente: `lib/services/documentos/`, `lib/services/rag_service.dart`,
> `lib/services/embedding/`, `lib/services/vision/`. Medidas: `docs/21-evaluacion-rag.md`.

## Recorrido

```mermaid
flowchart LR
    A[Archivo] --> B[Lector por formato]
    B --> C[Bloques: título, párrafo, tabla…]
    I[Imágenes y escaneados] --> V[Modelo de visión u OCR] --> C
    C --> D[Troceador] --> E[Claves de búsqueda + vector] --> F[(SQLite)]
    P[Pregunta] --> G{¿Caben enteras las fuentes?}
    G -->|Sí| M[Modelo]
    G -->|No| H[Palabras + significado, RRF] --> M
    M --> K[Citador: comprueba cada frase]
```

## 1. Leer el archivo

`ProcesadorDocumentos.extraer` elige el lector según la extensión (`formatos.dart`):

| Formatos | Lector |
|---|---|
| PDF | `pdf_maquetacion.dart`: columnas, títulos, tablas; quita cabeceras repetidas |
| DOCX, XLSX, PPTX, OpenDocument, EPUB | `lector_office.dart` |
| HTML | `lector_html.dart` |
| Texto, Markdown, CSV, JSON, RTF, correo, subtítulos, cuadernos Jupyter, código | `lector_texto.dart` |
| PNG, JPEG, WebP, BMP, GIF | lector de imágenes |

Todos devuelven bloques (`bloque.dart`) con su página o lugar. `pdf_imagenes.dart`
saca las imágenes de un PDF sin rasterizarlo.

Las palabras de un PDF, con su posición, cuerpo y negrita, las da `lib/services/pdf/`:
`packages/lili_pdf` (Rust) en Android, Windows, Linux y macOS; pdf.js en web; syncfusion en
iOS y de reserva. Por qué ese lector: `docs/33-rendimiento.md`.

### Imágenes y páginas escaneadas

`ProcesadorDocumentos.lectorImagenes` decide quién las lee:

- **Con «Leer imágenes» instalado** (Gestión de modelos): PaddleOCR-VL 1.8 en GGUF
  (`vision_model.dart`). En nativo lo ejecuta mtmd de llama.cpp (`vllm_vision_*`, ABI
  5); en web, otra instancia de wllama.
- **Sin él:** ML Kit en Android e iOS, tesseract.js en web. En Linux y Windows se
  avisa de que falta.

`LectorVision.leer` pide primero el texto. Si parecen celdas sueltas pide la tabla, y
si es una figura con cifras pide los datos del gráfico. **Solo acepta una tabla si al
menos el 90 % de sus palabras y cifras salen también en el texto leído.** El modelo
ocupa más de 1 GB y se libera a los 45 s sin usarlo.

## 2. Trocear

`troceador.dart`: hasta 1000 letras con solape de 150 (450/60 en chino, japonés y
coreano), sin partir frases y con la ruta de títulos en los metadatos.

## 3. Buscar

`RagService.retrieve(pregunta, documentos:)` une dos listas de 20 con RRF (`k = 60`):

- **Palabras** (`fts_query.dart`, FTS5/BM25 sobre `search_text`). Las claves
  (`claves.dart`) pliegan acentos y mayúsculas, reducen terminaciones en español,
  portugués, francés e inglés, y usan pares de letras en chino, japonés, coreano y
  tailandés. En ruso, griego y árabe se busca por prefijo.
- **Significado** (`indice_vectores.dart`): compara la pregunta con todos los
  fragmentos. Es opcional y tiene dos modelos (`embedding_model.dart`):

| Modelo | Descarga | Umbral | Para qué |
|---|---|---|---|
| multilingual-e5-small | 92 MB | 0,78 | cualquier equipo |
| EmbeddingGemma 300M (licencia Gemma) | 334 MB | 0,26 | más precisión; importa unas cuatro veces más lento |

El vector se calcula sobre documento + títulos + texto. El fichero `embedding_index`
guarda el SHA-256 del modelo y la versión de ese formato (`:c2`): si cambia
cualquiera de los dos, se re-indexa.

## 4. Elegir qué lee el modelo

`ContextoDocumentos.para` (`contexto_documentos.dart`):

- las fuentes del cuaderno, **enteras** si caben (hasta 12 000 letras);
- «resume», «de qué trata»: una muestra repartida por todo el documento;
- lo demás: la búsqueda.

**Leer a fondo** (`investigador.dart`): el modelo busca, abre lo contiguo y vuelve a
buscar con los nombres que encuentra, hasta 4 pasos. **Guías** (`guias.dart`): resumen,
preguntas frecuentes, cronología… por partes si no cabe.

**LILI Code** consulta los documentos si se activa «Consultar mis documentos»
(apagado por defecto): recibe los fragmentos de la tarea y, al preguntar o planificar,
puede pedir más con la acción `document`.

## 5. Citar

`citador.dart` busca, para cada frase, el fragmento que la respalda. Exige que las
cifras coincidan. Las frases sin respaldo se marcan. La cita abre el documento por su
página (`documento_screen.dart`).

## Límites conocidos

- Una página escaneada que mezcla texto y tabla se lee como texto: se pierden las
  columnas de la tabla.
- PDF con imágenes CCITT, JBIG2 o JPEG 2000: se dibuja la página entera y se lee como
  escaneada. En Linux la dibuja `lili_pdf`; en las demás, `pdfx`.
- En árabe y hebreo cada palabra sale bien, pero las de un renglón van de izquierda a
  derecha (`pdf_maquetacion.dart` las ordena por posición). Para buscar no importa.
- `.doc`, `.xls` y `.ppt` antiguos: se pide guardarlos en el formato nuevo.
