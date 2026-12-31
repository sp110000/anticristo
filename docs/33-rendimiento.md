# Rendimiento: qué va en Dart y qué en nativo

La interfaz y la lógica de Code son Flutter/Dart. Solo pasa a C/C++ lo que, medido, lo merece. Rust
se usa solo para leer PDF: son archivos ajenos y ganó al prototipo en C++. En la web, lo nativo hay que compilarlo a WebAssembly o dejar ahí la versión Dart.

Medido el 2026-12-31 en un servidor de 4 núcleos (Xeon 2,1 GHz), Dart compilado salvo donde se dice.

| Pieza | Antes | Ahora | Cómo |
|---|---|---|---|
| Suma SHA-256 de 508 MB | 8,3 s | 0,9 s | C++ con instrucciones SHA (`packages/lili_llm/src/huella.cpp`) |
| Leer 5.000 vectores guardados | 374 ms | menos de 1 ms | binario en vez de JSON (esquema v4) |
| Buscar entre 50.000 fragmentos | 65 ms | 14 ms | de cuatro en cuatro y sin ordenarlos todos |
| Hoja de 2.000 filas con sumas acumuladas | 2.031 ms | 150 ms | cada celda se lee una vez |
| PDF de 100 páginas | 3,3 s | 0,27 s | Rust (`packages/lili_pdf`) |

Lo que no merece cambiar: índice de un proyecto de 842 archivos (0,9 s la primera vez), revisión de
seguridad de 363 archivos (0,35 s), comparación de 10.000 líneas (7 ms). Un mensaje entre hilos de Dart
cuesta 0,04 ms: pasar a C lo que rodea al motor no acelera las respuestas.

## Fases

1. **Hecha.** Vectores en binario, búsqueda vectorizada y hojas sin repetir lecturas.
2. **Hecha.** Suma de los modelos en C++, fuera del hilo de la interfaz. iOS y web siguen con Dart.
3. **En curso.** Motor.
   - *Varios fragmentos por lote al indexar documentos: descartado.* Con e5 en CPU, 155-168 ms por fragmento
     de uno en uno y 171 en lotes de 4 (2 hilos); con 4 hilos, 93-103 frente a 103.
   - *Otro formato de e5: descartado.* Q8 va casi igual que el Q5 actual y ocupa un 37 % más; Q4 es un 20-25 %
     más rápido, pero pierde precisión y también ocupa más.
   - *Indexar con todos los hilos en vez de la mitad:* un 35-40 % más rápido en el servidor. Sin aplicar: en un
     teléfono metería los núcleos lentos y hay que medirlo allí.
   - *Faltan equipos reales:* GPU, e iOS con `lili_llm`.
4. **Hecha.** Lector de PDF nativo, en Rust. iOS y web siguen como estaban.

## Lector de PDF: cómo se eligió

Tres lectores sobre 1.149 PDF: los de las pruebas de pdf.js, muchos rotos a propósito, y los nuestros. Los
aciertos se miden contra `pdftotext` en los 389 con texto suficiente (letras y palabras en común, F1).

| | syncfusion (anterior) | C++ con PDFium | Rust con hayro |
|---|---|---|---|
| Archivos que no abre | 97 | 18 | 18 |
| Letras | 0,848 | 0,961 | 0,972 |
| Palabras | 0,746 | 0,894 | 0,928 |
| Tiempo en los 1.048 que abren los tres | 71,7 s | 5,9 s | 3,3 s |
| Tamaño comprimido | en la app | 3,6 MB | 3,4 MB |
| Nuestro banco: 1.º / 3 primeros / MRR | 0,719 / 0,820 / 0,769 | igual | igual |
| Con e5: 1.º / 3 primeros / MRR | 0,849 / 0,935 / 0,891 | sin medir | igual |

- El banco no los distingue: sus PDF son sencillos. La ventaja está en los archivos difíciles.
- De los 18 que no abre, la mitad piden contraseña. Dos los abría el anterior, que sigue de reserva.
- El recuento de letras no ve el orden. Árabe y hebreo salían al revés en el primer prototipo: se corrigió y
  tiene prueba (`palabras.rs`). También el texto girado, el japonés vertical y la negrita simulada.
- La negrita (de ahí salen los títulos) coincide con la del anterior en todas las palabras comunes menos 6, y
  además reconoce la de LaTeX.
- PDFium es más maduro, pero es C++ leyendo archivos ajenos y no gana en nada de lo medido.
- Por medir en equipos reales: el tiempo en un teléfono.
