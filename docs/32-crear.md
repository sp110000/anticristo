# 32 · Crear: documentos, hojas, diapositivas y 3D

`lib/services/crear/` y `lib/screens/crear_screen.dart`. Sin red y sin componentes nuevos.

## Cómo funciona

1. El modelo cargado escribe un **guion** corto por líneas. En Android, Windows, Linux, macOS y web una
   gramática impide que se salga del formato; en iOS (fllama no admite gramáticas) la lectura es tolerante.
2. Nuestro código lee el guion, también a medias, y lo dibuja mientras llega.
3. El documento y la hoja se editan sobre la página (`lib/widgets/crear/`). «Cambiar» manda el guion actual con lo que se pide. «Corregir a mano» edita ese mismo texto.
4. Los archivos se hacen aquí: DOCX (`documento.dart`), XLSX y CSV (`hoja.dart`), PPTX (`presentacion.dart`), GLB y
   STL binario (`escena3d.dart`). Todos cumplen `Obra` (`obra.dart`); añadir otro tipo es una clase y una línea en `Creacion`.

No se guarda solo: si hay algo sin guardar, pregunta antes de salir. Un cambio del modelo que no cabe entero no se
aplica, porque se perdería el final.

## Hojas de cálculo

- El modelo **no escribe referencias** (`B2*C2`): nombra las columnas (`Importe = Precio * Cantidad`) y la app pone las
  fórmulas. Tampoco calcula: si aun así trae números en una columna de media o total, la hoja lo avisa.
- `formula.dart` lee y calcula. Coma o punto decimal, `;` o `,` entre argumentos. En el archivo van en inglés, como
  las espera el formato. Lo que no se entiende da `#FÓRMULA`, nunca un número inventado.
- Al abrir un `.xlsx`, una fórmula que no sabemos calcular se queda con el valor que tenía, y se avisa. Solo se abre la
  primera hoja; máximo 2.000 filas y 60 columnas, y si hay más no se abre, en vez de cortarla.
- No tiene gráficos, ordenar, filtros, fechas como fecha, ni varias hojas.

## Documentos

Markdown sencillo por dentro. Al abrir un `.docx` se conservan títulos, listas, tablas, negrita y cursiva; no las imágenes,
los colores ni los márgenes, y se avisa. No tiene imágenes, encabezados de página ni control de cambios.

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

Son ejemplos sueltos, no una medida de calidad. Pruebas: `test/oficina_test.dart`, `test/crear_test.dart` (con `VIERORDT_TEST_MODEL` y
`VIERORDT_LLM_LIB`, también con un modelo real) y `test/crear_screen_test.dart`.

Los `.docx`, `.xlsx` y `.pptx` se han abierto con LibreOffice y con python-docx, openpyxl y python-pptx; LibreOffice recalcula
las mismas cifras. Con otros programas están **sin probar**, y el STL no se ha impreso.
