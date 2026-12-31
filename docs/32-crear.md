# 32 · Crear: documentos, hojas, diapositivas y 3D

`lib/services/crear/` y `lib/screens/crear_screen.dart`. Sin red y sin componentes nuevos.

## Cómo funciona

1. El modelo cargado escribe un **guion** corto por líneas. En Android, Windows, Linux, macOS y web una
   gramática impide que se salga del formato; en iOS (fllama no admite gramáticas) la lectura es tolerante.
2. Nuestro código lee el guion, también a medias, y lo dibuja mientras llega.
3. Documentos, hojas y diapositivas se editan sobre la página (`lib/widgets/crear/`), se empiezan en blanco o se abren de un
   archivo. «Cambiar» manda al modelo el guion actual con lo que se pide; lo que el guion no dice (letra, color, imágenes,
   gráficos, sitio) se conserva (`tras`). El objeto 3D se corrige en su texto con «Corregir a mano».
4. Los archivos se hacen aquí: DOCX (`docx.dart`), XLSX (`xlsx.dart`), PPTX (`pptx.dart`), CSV, PDF, GLB y STL binario
   (`escena3d.dart`). Todos cumplen `Obra` (`obra.dart`); añadir otro tipo es una clase y una línea en `Creacion`.

No se guarda solo: si hay algo sin guardar, pregunta antes de salir. Un cambio del modelo que no cabe entero no se
aplica, porque se perdería el final.

## Cómo está hecho el editor

| Pieza | Qué hace |
|---|---|
| `lienzo.dart` | Lo que se puede dibujar. Dos hojas lo cumplen: `lienzo_pantalla.dart` y `lienzo_pdf.dart`. Por eso el PDF es lo mismo que se ve |
| `estilo.dart`, `parrafo.dart` | Letra, texto con formato, párrafos y tablas. Los usan los tres |
| `edicion.dart` | Texto, cursor y selección. Cada orden devuelve otra `Edicion`; no sabe de pantallas |
| `maqueta.dart` | Reparte el texto en líneas y páginas, y dice dónde está cada letra |
| `grafico.dart` | Los gráficos, iguales en los tres y con sus datos dentro del archivo |
| `letras.dart` | Letras incluidas (Carlito y Liberation, OFL): miden lo mismo que las más usadas, así el texto no se descoloca en otro programa |
| `widgets/crear/ordenes.dart`, `barra.dart`, `escritura.dart` | Menús, botones, teclado y portapapeles comunes |

Los datos no cambian nunca por dentro: cada cambio es una obra nueva y deshacer es volver a la de antes.

## Hojas de cálculo

- El modelo **no escribe referencias** (`B2*C2`): nombra las columnas (`Importe = Precio * Cantidad`) y la app pone las
  fórmulas. Tampoco calcula: si aun así trae números en una columna de media o total, la hoja lo avisa.
- Más de 150 funciones (`funciones.dart`), en español o en inglés, entre hojas y con fechas. Coma o punto decimal, `;` o `,`
  entre argumentos. En el archivo van en inglés. Lo que no se entiende da `#FÓRMULA`, nunca un número inventado.
- Varias hojas, formato de celda, celdas unidas, bordes, color según el valor, listas para elegir, notas, ordenar, filtrar,
  inmovilizar, esconder, filas y columnas enteras (`A:A`, `2:5`) y nueve tipos de gráfico.
- Al abrir un `.xlsx`, una fórmula que no sabemos calcular se queda con el valor que tenía, y se avisa.
  Una hoja llega a 1.048.576 filas y 16.384 columnas (hasta `XFD`), lo que admite el archivo.
- **Cómo se guarda** (`rejilla.dart`): los textos, solo donde los hay y en bloques de 1.024 filas; formatos, listas, anchos, altos
  y filas escondidas, por tramos iguales. Dar formato a una columna entera cuesta lo mismo que a una celda, y cada cambio
  comparte con la hoja anterior todo lo que no toca. No recorras `Zona.celdas` de algo que pueda ser una columna entera:
  `Hoja.escritas` da solo lo que tiene algo. Prueba: `test/hoja_grande_test.dart`; con `HOJA_TIEMPOS=1` enseña lo que tarda.
- Con un millón de filas y tres columnas, en el contenedor: abrir 6,5 s, guardar 7,9 s, sumar una columna entera 1,1 s la
  primera vez y 0,5 s tras cada cambio. En Chromium, abrir unos 13 s. Mientras abre o guarda, la pantalla espera.
- No tiene tablas dinámicas, macros ni imágenes dentro de la hoja.

## Documentos

- Página con sus medidas y márgenes, encabezado y pie con número, índice, estilos, listas por niveles, tablas con celdas unidas a lo
  ancho, imágenes, gráficos, enlaces y buscar y reemplazar. Abre `.docx`, `.md` y `.txt`; guarda `.docx`, `.md` y PDF.
- Al abrir un `.docx` avisa de lo que no trae: comentarios, notas al pie y marcas de revisión (se dan por aceptadas).
- No tiene control de cambios, columnas de texto ni notas al pie.

## Diapositivas

- Una lámina (`Lamina`) es una lista de piezas (`pieza.dart`): texto, forma, línea, dibujo, imagen, tabla o gráfico. La portada
  es la primera, como las demás.
- El modelo solo escribe títulos, ideas y notas; dónde va cada cosa lo dicen el **diseño** (portada, contenido, dos columnas…)
  y el **tema** (nueve). Al cambiarlos se mueve lo que nadie ha tocado.
- En el editor se elige, arrastra, agranda y gira con el ratón o el dedo, con guías para alinear. Grupos, orden, recorte,
  sombra, transparencia y degradados. Una caja de texto crece; un hueco del diseño encoge la letra hasta que cabe.
- Presentar (`pase.dart`): seis pasos entre láminas, cinco entradas por objeto o idea a idea, notas con la lámina siguiente y el tiempo,
  láminas ocultas, avance solo y pantalla en negro (tecla B).
- Se guardan en `.pptx` con sus transiciones, animaciones y gráficos editables, en PDF y en PDF con notas. Al abrir uno
  ajeno se avisa de lo que no se trae igual: formas que no tenemos (quedan parecidas), celdas unidas hacia abajo u otros patrones.
- No tiene sonido, vídeo ni edición del patrón.

## Por qué el 3D va por partes y no por coordenadas

La primera versión pedía el centro de cada pieza. Con Qwen2.5 Coder 3B salían 28 cajas iguales apiladas hasta
agotar la respuesta. Ahora el modelo nombra las partes y dice cómo se unen, y las posiciones salen de
`Escena3D`:

```
título: Mesa
tablero: caja marrón 4 0.2 2
patas: cilindro marrón 0.2 2 0.2 cuatro debajo de tablero
```

- Piezas: caja, esfera, cilindro, cono, anillo, rueda y prisma. Números: ancho, alto y fondo.
- Unión: encima, debajo, delante, detrás, a un lado, a los lados, junto a. Con `dos` o `cuatro`, y
  `arriba`, `abajo`, `izquierda` o `derecha` al final.
- Las piezas se meten un poco una en otra para que se toquen al imprimir. Cada una es un cuerpo cerrado; el
  programa de impresión las une.
- Si repite una parte en el mismo sitio, se corta: no va a decir nada nuevo.

## Medido (31-12-2026, 4 núcleos, sin GPU)

| | Gemma 4 E2B | Qwen2.5 Coder 3B |
|---|---|---|
| Robot, avión, gato, barco | los 4, de 14 a 22 s; se reconocen robot, gato y barco | 3 de 4, unos 36 s; toscos |
| Presentación de cuatro láminas | — | correcta de forma, 75 s; revisar el contenido |

Hoja y carta con Gemma: 14 y 29 s, con las fórmulas bien puestas. Con Qwen2.5 Coder, una hoja de notas en 43 s, con una columna
calculada de cabeza y mal: de ahí el aviso.

Son ejemplos sueltos, no una medida de calidad. Pruebas: `oficina`, `hoja_completa`, `documento_completo`, `presentacion_completa`,
`editor_presentacion`, `crear_screen` y `crear` (esta, con `LILI_TEST_MODEL` y `LILI_LLM_LIB`, también con un modelo real), en `test/`.
Con `CREAR_SALIDA=carpeta` dejan ahí los archivos para mirarlos.

Los `.docx`, `.xlsx` y `.pptx` se han abierto con LibreOffice y con python-docx, openpyxl y python-pptx; LibreOffice recalcula
las mismas cifras. Con otros programas están **sin probar**, y el STL no se ha impreso.
