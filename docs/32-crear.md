# 32 · Diapositivas y 3D Make

`lib/services/crear/` y `lib/screens/crear_screen.dart`. Sin red y sin componentes nuevos.

## Cómo funciona

1. El modelo cargado escribe un **guion** corto por líneas. En Android, Windows, Linux, macOS y web una
   gramática impide que se salga del formato; en iOS (fllama no admite gramáticas) la lectura es tolerante.
2. Nuestro código lee el guion, también a medias, y lo dibuja mientras llega.
3. «Cambiar» manda el guion actual con lo que se pide. «Corregir a mano» edita ese mismo texto.
4. Los archivos se hacen aquí: PPTX (`presentacion.dart`), GLB y STL binario (`escena3d.dart`).

No se guarda solo: lo que no se guarde en un archivo se pierde al salir de la pantalla.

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

Son ejemplos sueltos, no una medida de calidad. Pruebas: `test/crear_test.dart` (con `VIERORDT_TEST_MODEL` y
`VIERORDT_LLM_LIB`, también con un modelo real) y `test/crear_screen_test.dart`.

El PowerPoint se ha abierto con LibreOffice; con Microsoft PowerPoint está **sin probar**, y el STL no se ha impreso.
