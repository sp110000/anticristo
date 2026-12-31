# 02 · Carpetas

Cada fichero empieza con un comentario que dice para qué sirve; aquí solo va el mapa.

| Carpeta | Contenido |
|---|---|
| `lib/` | La app |
| `bin/lili_code.dart` | La orden `lili-code` |
| `packages/lili_llm/` | Motor nativo: llama.cpp (sin tocar), nuestra capa en C++ y su puente a Dart. También imágenes |
| `packages/lili_js/` | QuickJS para ejecutar JavaScript aislado |
| `packages/lili_pdf/` | Lector de PDF en Rust |
| `packages/lili_cuerpo/` | Robots y vehículos en simulador, fuera de la app |
| `third_party/fllama/` | Motor de iOS, con un arreglo nuestro |
| `web/` | Página, wllama, pdf.js, lector de imágenes y herramientas de Code para el navegador |
| `test/` | Pruebas de lógica y de pantallas |
| `tool/` | Medidas (`banco_code.py`, `banco_real.py`), iconos y generadores |
| `scripts/` | Compilar web y macOS, prueba del motor web, actualizar llama.cpp |
| `catalog/models.json` | Catálogo de modelos que la app puede volver a leer |
| `.github/workflows/` | Comprobaciones, medidas y publicación |
| `docs/` | Documentación |

## `lib/services/`

| Carpeta | Contenido |
|---|---|
| `biblioteca/`, `catalog/`, `storage/` | Modelos que tiene la persona, los que puede descargar y dónde se guardan |
| `code/` | LILI Code. `tarea/` es el motor de encargos, `texto/` las diferencias y ediciones, `consola/` la terminal |
| `database/` | Tablas, consultas y migraciones |
| `documentos/`, `import/`, `pdf/`, `vision/` | Leer, trocear, buscar y citar documentos |
| `embedding/` | Búsqueda por significado |
| `engine/` | Los motores de cada plataforma |
| `enlace/` | Usar el modelo de otro equipo. Apagado |
| `gpu/` | Permiso y vigilancia de la tarjeta gráfica |
| `imagenes/` | Crear y retocar imágenes |
| `crear/` | Documentos (DOCX), hojas de cálculo (XLSX), diapositivas (PPTX) y objetos 3D (GLB, STL) |
| `internet/` | Búsquedas que aprueba la persona |
| `memoria/`, `tools/`, `voz/` | Lo que recuerda de la persona, cuentas exactas y lectura en voz alta |
| `seguridad/` | Revisión de seguridad del código propio |
| `server/` | API local |

No se editan a mano: `*.g.dart`, `packages/lili_llm/src/llama.cpp/` y
`lib/services/code/suite_js.dart`.
