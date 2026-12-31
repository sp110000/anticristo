# Rendimiento: qué va en Dart y qué en nativo

La interfaz y la lógica de Code son Flutter/Dart. Solo pasa a C/C++ lo que, medido, lo merece. Rust
queda para leer archivos ajenos, y solo si un prototipo gana: añade otra herramienta de compilación
en cada plataforma. En la web, lo nativo hay que compilarlo a WebAssembly o dejar ahí la versión Dart.

Medido el 2026-12-31 en un servidor de 4 núcleos (Xeon 2,1 GHz), Dart compilado salvo donde se dice.

| Pieza | Antes | Ahora | Cómo |
|---|---|---|---|
| Suma SHA-256 de 508 MB | 8,3 s | 0,9 s | C++ con instrucciones SHA (`packages/lili_llm/src/huella.cpp`) |
| Leer 5.000 vectores guardados | 374 ms | menos de 1 ms | binario en vez de JSON (esquema v4) |
| Buscar entre 50.000 fragmentos | 65 ms | 14 ms | de cuatro en cuatro y sin ordenarlos todos |
| Hoja de 2.000 filas con sumas acumuladas | 2.031 ms | 150 ms | cada celda se lee una vez |
| PDF de 100 páginas (modo de pruebas) | 3,6 s | sin tocar | `pdftotext` tarda 0,1 s, pero no separa columnas ni tablas |

Lo que no merece cambiar: índice de un proyecto de 842 archivos (0,9 s la primera vez), revisión de
seguridad de 363 archivos (0,35 s), comparación de 10.000 líneas (7 ms). Un mensaje entre hilos de Dart
cuesta 0,04 ms: pasar a C lo que rodea al motor no acelera las respuestas.

## Fases

1. **Hecha.** Vectores en binario, búsqueda vectorizada y hojas sin repetir lecturas.
2. **Hecha.** Suma de los modelos en C++, fuera del hilo de la interfaz. iOS y web siguen con Dart.
3. **Pendiente.** Motor: varios fragmentos por lote al indexar documentos, GPU en equipos reales, iOS con
   `lili_llm`.
4. **Pendiente.** Lector de PDF nativo: prototipos en C++ y Rust frente al actual, en velocidad y en aciertos
   (`docs/21-evaluacion-rag.md`). Solo entra si no empeora las respuestas.
