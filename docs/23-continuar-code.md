# Continuar LILI Code

Versión 1.27.0; estado del plan en
[30-plan-code.md](30-plan-code.md). [Auditoría de la 1.14.0 y resultados por tarea](https://github.com/sp110000/anticristo/blob/a97854c8adfe9323921d399d88149c87e398dd13/docs/auditoria-intelligence.md). Uso:
[lili-code.md](lili-code.md).

> Fusionar en `main` actualiza la web (`pages.yml`); si además cambia
> `lib/app_version.dart`, `release.yml` **publica** una versión. Hazlo solo con
> permiso expreso del propietario.

## Dónde está cada cosa

| Qué | Archivo |
|---|---|
| Flujo del agente (plan, edición, pruebas, repaso) | `lib/services/code/tarea_code.dart` |
| Partes del agente: estado, edición, archivos, contraste, seguridad, proyecto nuevo, consulta | `lib/services/code/tarea/` |
| Varias propuestas a la vez cuando la primera falla, y quién gana | `tarea/concurso.dart` (motor: `packages/lili_llm/src/candidatos.cpp`) |
| Cambios de la copia: crear, modificar, borrar, mover | `cambios.dart`, `mudanza.dart`, `orden_archivo.dart` |
| Qué archivos protegidos deja tocar el encargo | `permisos.dart` |
| Límites de respuestas y tiempo de cada parte | `medidor.dart`, `context_policy.dart` |
| Buscar los archivos de un encargo | `indice_proyecto.dart` (medir con `tool/mide_busqueda.dart`) |
| Ejemplo de la persona convertido en prueba | `ejemplo_persona.dart` |
| Conversación en la terminal | `lib/services/code/consola/`, `bin/lili_code.dart` |
| Guardar en el proyecto, común a app y terminal | `guardado.dart`, `copia_guardada.dart` |
| Pruebas de contraste escritas desde el encargo | `lib/services/code/contraste.dart` (el valor que espera una de Go, `hueco_go.dart`) |
| Cambios mecánicos para saber qué comprueba cada prueba | `lib/services/code/mutantes.dart` |
| Datos que una función leía y ya no lee | `lib/services/code/lecturas.dart` |
| Leer acciones del modelo y cortar bucles | `lib/services/code/accion_modelo.dart` |
| Colocar código parcial en su archivo | `lib/services/code/injerto.dart` |
| Diferencias, unión a tres, edición tolerante, parches de Codex, búsqueda por letras | `lib/services/code/texto/` |
| Qué pruebas se ejecutan y con qué orden | `lib/services/code/herramientas_proyecto.dart` |
| Aislamiento en Linux | `lib/services/code/repository_io.dart` |
| Aislamiento en Windows (AppContainer) | `lib/services/code/aislamiento_windows.dart` |
| Aislamiento en macOS (sandbox-exec) | `lib/services/code/aislamiento_mac.dart` |
| Archivos largos: partir, elegir qué se enseña y cambiar por líneas | `piezas.dart`, `traza.dart`, `tarea/piezas_tarea.dart` |
| Concurso de propuestas, de dos en dos | `tarea/concurso.dart` |
| De la salida de las pruebas, solo el error | `salida_pruebas.dart` |
| Pruebas de Go con tablas, caso a caso | `desdobla_go.dart` |
| Ejecutar la aplicación en Linux | `lib/services/code/lanzador_io.dart`, `puente_py.dart` |
| Vista previa de páginas | `lib/services/code/vista_web.dart`, `servidor_vista.dart`, `web/coi_sw.js`, `Vista.kt` |
| Herramientas externas | `lib/services/code/mcp.dart`, `mcp_io.dart` |
| Errores de compilación nuevos | `lib/services/code/comprobador.dart` |
| Archivos incluidos y secretos excluidos | `lib/services/code/filtro_fuentes.dart` |
| Estado de la pantalla y sesión guardada | `lib/services/code/estudio.dart` |
| Plantillas de familias desconocidas | `lib/services/mini_jinja.dart`, `plantilla_jinja.dart` |
| JavaScript sin Node | `packages/lili_js`, `lib/services/code/suite_js.dart` |

La suite de JavaScript está en `tool/code_web/suite.js`. Tras tocar
`tool/code_web/`, ejecuta `bash scripts/vendor_code_web.sh`. Si tocas la vista previa,
`bash scripts/vista_web_test.sh` comprueba en Chromium que sigue aislada.

### Proyectos nuevos

| Archivo | Qué hace |
|---|---|
| `lib/services/code/obra.dart` | Lenguaje del encargo, carpetas, configuración y pista de pruebas. Un lenguaje más es una entrada en `_propias` |
| `lib/services/code/gramatica_code.dart` | Gramáticas GBNF de acciones, de un archivo y de la lista de archivos |
| `lib/services/code/arreglo_compilador.dart` | Lo que arregla el código con el mensaje del compilador |
| `lib/services/code/plantillas.dart` | Flutter y páginas web, que parten de algo que ya funciona |
| `tarea_code.dart` (`_construir`, `_pieza`, `_piezaPrueba`) | El flujo: archivo, compilador, prueba y segunda versión |

Lo que se aprendió midiendo con Qwen2.5 Coder 1.5B:

- Si ve su propio código con el error, lo repite. Por eso se corrige una vez y después se empieza
  de nuevo.
- Sus pruebas se equivocan tanto como su código. No son juez: lo es el acuerdo entre dos versiones.
- Pedir un archivo suelto con las instrucciones de las acciones metía el JSON dentro del archivo,
  incluso con gramática. La de un archivo no deja que empiece por una llave.

Para medirlo: `python3 tool/banco_code.py cli salida.json modelo.gguf --tareas nuevo-py,nuevo-js,nuevo-go,nuevo-rs,nuevo-rb,nuevo-c,nuevo-php,nuevo-ts`.

## Qué significa «verificado»

Pasan las pruebas del proyecto y, además (`TareaCode._contrastarCodigo` y
`_conMutantes`):

1. El encargo se parte en exigencias con sus propias palabras. Cada una necesita una
   prueba que pase con el código nuevo y falle con el de antes o con uno al que le
   falte esa exigencia. Si el encargo da un valor de ejemplo, la prueba lo usa.
2. Dos exigencias no pueden apoyarse en los mismos datos, ni en pruebas que ningún
   cambio del programa distinga.
   Un ejemplo de la persona («f(x) da y») se ejecuta sin preguntar al modelo
   (`_ejemplosDelEncargo`): si no se cumple, no hay duda, está mal.
3. El código introduce cambios pequeños en el programa (`>=` por `>`, una llamada
   menos…). Si las pruebas no notan uno, hace falta un dato que lo separe y que el
   modelo, sin ver el resultado, calcule el mismo valor.
4. Cada número que recibe una función se prueba con más de un valor.
5. Si el encargo habla de errores, un cambio que solo altera cuándo se da el error
   también cuenta.

Lo que no se pueda demostrar, o no dé tiempo, queda como duda y se dice cuál es.
**No es una demostración matemática:** un modelo que entiende mal el encargo puede
equivocarse igual en el código y en la prueba.

## Medidas

### Archivos largos y concurso de dos en dos, 1-1-2027

43 encargos propios por modelo frente a la 1.29.0, 900 s como máximo, en la CI. Son cortos: aquí solo se
comprueba que no empeoran. Cada columna «1.29.0» es de su propia pasada.

| Modelo | 1.29.0 | Archivos largos (`430bb1c`, `53191900985`) | 1.29.0 | Y el concurso (`e1d320f`, `53195519881`) |
|---|---|---|---|---|
| Gemma 4 E2B | 30 | 31 | 27 | 27 |
| Qwen2.5 Coder 3B | 20 | 19 | 23 | 22 |
| Qwen3.5 4B | 34 | 34 | 34 | 36 |
| **Total de 129** | **84** | **84** | **84** | **85** |

Ningún falso «verificado». El concurso pide dos propuestas y solo pide otras dos si las primeras son distintas: 10 %
menos de texto generado y 542 minutos en vez de 564. **La misma 1.29.0 varía hasta 3 encargos por modelo entre las dos
pasadas**: una diferencia menor no demuestra nada.

### Cambios del plan (`docs/30`), 30-12-2026

43 encargos con cada modelo, en la CI (`52743312157`), 900 s como máximo. «Antes» es la
1.24.5 y «ahora» es `4d18235`.

| Modelo | Antes | Ahora | Falsos «verificado» | Mediana |
|---|---|---|---|---|
| Gemma 4 E2B | 23 | 26 | 0 | 168 → 180 s |
| Qwen2.5 Coder 3B | 13 | 20 | 0 | 195 → 186 s |
| Qwen3.5 4B | 29 | 35 | 0 | 262 → 254 s |

De 65 a 81 de 129: 18 ganados y 2 perdidos (`js-iniciales` con Qwen2.5 y `js-rangos` con
Gemma). En los 16 encargos de proyectos nuevos y de otros lenguajes (`nuevo-*`, `otro-*`) no hay
mejora: 27 de 48 antes y ahora. Lo ganado viene de los demás.

### El nombre en las instrucciones, 31-12-2026

Al pasar a LILI se cambió también el nombre en las instrucciones internas del modelo. Nada más.
Medido frente a la 1.25.0 en la CI (`52905011496`), 43 encargos por modelo:

| Modelo | 1.25.0 | Con «LILI Code» | Falsos «verificado» |
|---|---|---|---|
| Gemma 4 E2B | 30 | 28 | 0 |
| Qwen2.5 Coder 3B | 22 | 16 | 1 (antes 0) |
| Qwen3.5 4B | 35 | 34 | 0 |

De 87 a 78 de 129: 16 perdidos y 7 ganados (p = 0,09). Puede ser variación, porque cualquier palabra
distinta cambia lo que escribe un modelo pequeño, pero no cumple la regla. La 1.26.0 lleva en esas dos
frases el texto de la 1.25.0, así que el agente es el mismo y no se ha vuelto a medir. La persona no las ve;
donde el modelo habla con ella (modo de consulta) dice LILI.

El falso (`go-intervalos`, Qwen2.5) sale de la comprobación, que es igual en la 1.25.0: descartó un caso del
encargo y dio por demostrado el resto. **Corregido**: la prueba buena se descartó porque el modelo no supo
arreglar el código sin romper otra. Ahora un caso solo se descarta si una prueba del proyecto usa los mismos datos y espera
otra cosa; si no, la exigencia queda sin demostrar hasta que se cumpla. En los 248 encargos de las pasadas `52905011496`
de los que se conserva el registro, ese descarte solo se dio en el falso.

**Go se comprueba como los demás** (`hueco_go.dart`): sus pruebas son un `if` que acaba en `t.Fatal`, y no se sabía
qué valor esperaban. Por eso no se recalculaba ninguno ni se miraban los cambios que ninguna prueba nota: con
`n > 10` donde el encargo pide «desde 10» salía «verificado». Las pruebas con tablas y las que comparan más de
una cosa se parten antes en casos sueltos (`desdobla_go.dart`), salvo si un caso depende del anterior.

**Sin ningún nombre tampoco, 2-1-2027.** «Eres un programador que trabaja en la copia local de un proyecto»
y «Eres el planificador de un proyecto de programación», frente al mismo agente (`53212092831`):

| Modelo | Con las frases de la 1.25.0 | Sin nombre | Falsos «verificado» |
|---|---|---|---|
| Gemma 4 E2B | 28 | 27 | 0 |
| Qwen2.5 Coder 3B | 21 | 21 | 0 (antes 1) |
| Qwen3.5 4B | 35 | 31 | 0 |

De 84 a 79 de 129: 9 perdidos y 4 ganados (p = 0,27). Puede ser variación, pero no mejora nada que se pueda
medir, así que se quedan las dos frases. Es la segunda vez: no merece otra pasada.

**El falso de esa medida (`go-intervalos`, Qwen2.5, en el agente sin cambiar).** De «`a.Inicio < b.Fin || b.Inicio < a.Fin`»
quedó solo «`a.Fin > b.Inicio`», y salió «verificado». Estropear el programa enseña qué comprueba cada prueba, pero no lo
que ya no está. Ahora se mira qué datos de sus parámetros leía cada función y ya no lee (`lecturas.dart`): primero se
pide recuperarlos y, si siguen faltando, el encargo queda sin demostrar. Ya había un aviso por archivo, pero buscaba
`Fin` suelto y lo encontraba en `a.Fin`. Prueba: «media condición» en `test/tarea_code_test.dart`.

Medido frente al mismo agente sin esto (`53226141123`): de 82 a 83 de 129, ningún falso antes ni ahora, mismo tiempo. El
aviso no saltó en ninguno de los 129, así que la medida dice que no estorba, no que mejore: el encargo que se gana
es variación. Lo que demuestra que funciona es la prueba.

### Antes del arreglo de Go, 31-12-2026

La rama de los editores (`4b1974a`) frente a la 1.27.0 en la CI (`53002484037`), 43 encargos por modelo. El agente apenas
cambia; sirve para ver que nada ha empeorado:

| Modelo | 1.27.0 | Rama | Falsos «verificado» |
|---|---|---|---|
| Gemma 4 E2B | 28 | 28 | 0 |
| Qwen2.5 Coder 3B | 22 | 22 | 0 |
| Qwen3.5 4B | 34 | 33 | 0 |

### Con el arreglo de Go, 31-12-2026

`dc9dda3` frente a la 1.27.0 en la CI (`53020401131`), 43 encargos por modelo:

| Modelo | 1.27.0 | Con el arreglo | Falsos «verificado» |
|---|---|---|---|
| Gemma 4 E2B | 29 | 29 | 0 |
| Qwen2.5 Coder 3B | 21 | 21 | 0 |
| Qwen3.5 4B | 34 | 35 | 0 |

Encargo a encargo solo cambia uno (`rb-telefono`, a mejor), que no es de Go: es variación. En Go tardan más los que ahora
se comprueban con más datos.

### Comparación con OpenCode, 30-12-2026

Los mismos 43 encargos, modelos, tiempo y juez, en la CI (`52772609304`). OpenCode 1.19.6 va con su
configuración normal, el `llama-server` oficial y `ripgrep`. «Antes» es `4d18235` y «edición nueva»
añade la edición tolerante, el concurso de propuestas y los ejemplos del encargo (hasta `b3361b7`).

| Modelo | OpenCode | Antes | Edición nueva |
|---|---|---|---|
| Gemma 4 E2B | 12 (92 s) | 31 (159 s) | 29 (161 s), 1 falso «verificado» |
| Qwen2.5 Coder 3B | 0 (32 s) | 21 (167 s) | 20 (162 s) |
| Qwen3.5 4B | 18 (748 s) | 35 (223 s) | 33 (233 s) |
| **Total, de 129** | **30** | **87** | **82** |

Entre paréntesis, la mediana de tiempo por encargo.

Qué dice y qué no:

- Con estos tres modelos pequeños, en CPU y sin internet, Code resuelve más del doble que OpenCode. **No dice
  nada de modelos grandes**, para los que está pensado OpenCode.
- El 0 de Qwen2.5 Coder no es un fallo del montaje: ese modelo escribe las llamadas a herramientas como
  texto normal, también con el servidor oficial, y OpenCode no las ejecuta. En los 43 no hubo ninguna acción.
- Los encargos son nuestros y se han usado para mejorar Code, así que juegan a su favor.
  Los ajenos están más abajo, y el resultado es otro.
- `4d18235` sacó 81 en la pasada anterior y 87 en esta: con el mismo código cambian 14 encargos.
  Una diferencia de 5 no demuestra nada.

**La edición nueva no cumplía la regla** (no resolver menos y ningún falso más), y los registros
dicen por qué:

| Causa | Arreglo |
|---|---|
| El concurso se quedaba con la mejor propuesta aunque fuera peor que el código que ya había (`js-descuento`, Gemma) | Ese código también compite |
| 33 de 61 tandas de cuatro respuestas daban una sola o ninguna distinta: tiempo tirado, y los agotados pasaron de 3 a 10 | Tras una así, el paso siguiente es una sola respuesta |
| «Ese cambio parece hecho»: el modelo daba por arreglado un archivo que seguía mal | Dice que no ha cambiado nada y que la línea es otra |
| Con un solo ejemplo del encargo, un proyecto nuevo salía «verificado» (`otro-rs`, Gemma: bien «aaab», mal las eñes) | Hacen falta dos distintos |
| Si se cortaba tras pasar las pruebas, el parche se perdía (`js-precio`, Qwen3.5) | `--patch` se escribe en cuanto pasan |
| Al agotar los intentos entregaba lo último, no lo mejor | Entrega lo que menos pruebas falla |

**Con esos arreglos** (`1135f08`, CI `52817407099`), otra vez contra `4d18235` y en las mismas máquinas:

| Modelo | Antes | Corregida | Falsos «verificado» | Mediana |
|---|---|---|---|---|
| Gemma 4 E2B | 30 | 28 | 0 → 0 | 170 → 171 s |
| Qwen2.5 Coder 3B | 20 | 24 | 0 → 0 | 202 → 201 s |
| Qwen3.5 4B | 33 | 34 | 0 → 0 | 262 → 271 s |
| **Total, de 129** | **83** | **86** | **0 → 0** | |

Cumple la regla y se queda: ni menos resueltos ni más falsos, y un 15 % más de tiempo en total (tope,
25 %). **No demuestra que resuelva más**: 3 de diferencia es menos que lo que varía el mismo código.
Seis ganados y tres perdidos (`js-rangos` con Qwen3.5; `js-descuento` y `js-contactos` con Gemma).

- Dos de los 86 se cortaron a los 900 s con el parche ya guardado (`py-factura` y `rust-pila`, Qwen2.5).
  Sin el guardado temprano serían 84.
- Llegan al límite 10 encargos, frente a 3. Y 15 de 61 tandas de cuatro respuestas no cambian
  nada: con Qwen2.5 el concurso sigue gastando demasiado. Es lo siguiente que mejorar.

Contenedor Linux de 4 vCPU y 15 GB, sin GPU y sin red. Encargos de
`tool/banco_code.py`, juzgados con pruebas reservadas que el modelo no ve. Una
pasada por tarea: una diferencia de una o dos tareas no es concluyente.

### Descartado tras la 1.11.0: comprobar cambios en varios archivos

La rama `claude/code-reconoce` demostraba cambios repartidos en varios archivos, comprobaba
Rust y leía las pruebas de Go. Medida en GitHub (`.github/workflows/banco.yml`), con las dos
versiones en la misma clase de máquina:

| Modelo | Resueltos | Verificados | Falso «verificado» |
|---|---|---|---|
| Qwen2.5-Coder 3B Q4_K_M | 6 → 7 | 1 → 0 | 0 → 0 |
| Gemma 4 E2B Q4_K_M | 15 → 13 | 1 → 2 | 1 → 1 |
| Qwen3.5 4B Q4_K_M | 19 → 18 | 1 → 2 | 0 → 0 |
| **Total (66)** | 40 → 38 | 3 → 4 | 1 → 1 |

Tarda un 7 % más y no confirma bastante más: no se fusionó.

### Versión 1.11.0: «verificado» más exigente

Los 16 encargos de la 1.8.0 y 6 nuevos (`js-duracion`, `js-contactos`, `py-carrito`,
`py-palabras`, `rb-telefono`, `js-config`), con un límite de 900 s:

| Modelo | Resueltos | Verificados y correctos | Falso «verificado» | Correctos con duda | Mediana | tok/s | RAM máx. |
|---|---|---|---|---|---|---|---|
| Qwen2.5-Coder 3B Q4_K_M | 6 de 22 | 1 | 1 | 5 | 130 s | 13,1 | 4,2 GB |
| Gemma 4 E2B Q4_K_M | 12 de 22 | 1 | 0 | 11 | 173 s | 12,8 | 4,7 GB |
| Qwen3.5 4B Q4_K_M | 15 de 22 | 2 | 0 | 13 | 214 s | 8,7 | 6,0 GB |

- **El falso** fue `py-csv` con el 3B. Se corrigió después (`eea2072`) y al repetirlo sale
  resuelto y con duda. Las otras medidas del 3B son de antes de esa corrección.
- **Examen del comprobador**, con programas ya escritos: de los incorrectos no dio por
  verificado ninguno (0 de 101 con el 3B, 0 de 35 con Gemma y 0 de 35 con el 4B); de los 8
  correctos confirmó 4 con cada modelo y dejó los otros con duda.
- **Confirma mucho menos que la 1.8.0.** De 33 soluciones correctas solo da por
  verificadas 4; en la 1.8.0 eran 18 de 31, con 4 falsos entre 22. Las causas medidas son
  el tiempo de comprobación (la mitad), los cambios repartidos en varios archivos y los
  encargos en Rust y Go.
- **Resuelve algo menos en los 16 comunes:** 5, 9 y 11 (3B, Gemma y 4B) frente a 6, 12 y
  13. En los dos casos mirados a fondo (`js-rangos` y `js-precio` con el 4B) cambia la
  primera respuesta del modelo, no lo que hace el comprobador; en ambos avisó de la duda.
  Con una pasada por encargo no se puede descartar que haya algo más.
- **Es más lento** con Gemma y el 4B: en las 12 tareas de la 1.7.0, 2084 y 3058 s frente a
  1377 y 2403 s. Con el 3B, 1233 frente a 1340 s.

Qué vale cada estado, en las 66 ejecuciones:

| Lo que dice el agente | Veces | Correctas |
|---|---|---|
| Verificado | 5 | 4 |
| Las pruebas pasan, con una duda | 50 | 28 |
| Las pruebas no pasan, o se acabó el tiempo | 11 | 1 |

### Versión 1.8.0: motor con copia y contraste

Las 12 tareas de la 1.7.0, antes → ahora:

| Modelo | Resueltas | Falso «verificado» | Tiempo total |
|---|---|---|---|
| Qwen2.5-Coder 3B Q4_K_M | 6 → 5 | 4 → 1 | 2192 → 1340 s |
| Gemma 4 E2B Q4_K_M | 7 → 9 | 3 → 0 | 1834 → 1377 s |
| Qwen3.5 4B Q4_K_M | 9 → 9 | 1 → 1 | 2998 → 2403 s |
| **Total (36)** | 22 → 23 | 8 → 2 | 7024 → 5120 s |

- **El total esconde cambios en los dos sentidos.** Empeoran `py-factura` y
  `js-cache` (3B) y `rust-pila` (4B); mejoran `js-paginas` (3B), `js-descuento` y
  `dart-reservas` (Gemma) y `js-iniciales` (4B).
- El tiempo de `js-tildes` con el 4B (590 → 209 s) puede exagerar la mejora: la
  medida antigua pudo coincidir con otras pruebas en la máquina.
- **Tareas nuevas** (`js-rangos`, `js-precio`, `py-horas`, `py-agrupa`), no usadas
  para ajustar el agente: 4B 4 de 4, Gemma 3 de 4, 3B 1 de 4; 2 falsos en 12.
- **RAM máxima:** 4,2 GB (3B), 4,7 GB (Gemma) y 5,9 GB (4B, unos 240 MB más por los
  puntos de control de su estado).

Qué vale cada estado, en las 48 ejecuciones:

| Lo que dice el agente | Veces | Correctas |
|---|---|---|
| Verificado | 22 | 18 |
| Las pruebas pasan, con una duda | 18 | 12 |
| Las pruebas no pasan | 8 | 1 |

En 12 de las 18 dudas el código era correcto y se equivocaba el caso escrito por
el modelo. Por eso la duda avisa, pero no impide guardar. El coste es real: el 4B
da por verificadas 3 de sus 9 soluciones correctas de las 12 tareas (antes, 9). El
estado de duda se añadió después de esta pasada; no cambia lo que hace el agente.

### Versión 1.7.0

Doce encargos, con la versión final del agente:

| Modelo | Resueltas | Falso «verificado» | No resueltas y avisadas | Media por tarea | tok/s | RAM máx. |
|---|---|---|---|---|---|---|
| Qwen2.5-Coder 3B Q4_K_M | 6 de 12 | 4 | 2 | 183 s | 5,7–6,8 | 4,1 GB |
| Gemma 4 E2B Q4_K_M | 7 de 12 | 3 | 2 | 153 s | 6,7–10,4 | 4,6 GB |
| Qwen3.5 4B Q4_K_M | 9 de 12 | 1 | 2 (una por agotar 800 s) | 250 s | 4,4–5,6 | 5,7 GB |

| Tarea | 3B | Gemma | 4B |
|---|---|---|---|
| `js-tildes` | falso | falso | sí |
| `js-descuento` | no | no | sí |
| `js-paginas` | falso | sí | sí |
| `js-iniciales` | sí | sí | no |
| `js-cache` | sí | falso | no |
| `py-factura` | sí | sí | sí |
| `py-csv` | falso | sí | sí |
| `py-mediana` | falso | sí | sí |
| `go-intervalos` | sí | sí | sí |
| `rust-pila` | sí | sí | sí |
| `dart-reservas` | no | no | sí |
| `rb-slug` | sí | falso | falso |

«Falso»: el agente dijo «verificado» y las pruebas reservadas fallaron. El
resultado varía entre pasadas (`dart-reservas` había salido bien con el 3B y
`rb-slug` con el 4B), así que una diferencia de una o dos tareas no es
concluyente. La primera pasada, con el agente anterior, dio 6/11, 6/11 y 7/10.

- **Quién lo resolvió:** el código lo escribe siempre el GGUF. El banco anota
  aparte `injertos` (el agente colocó en su sitio código parcial) y
  `restauraciones` (deshizo un intento que rompía pruebas). Claude no corrigió
  ningún parche: corrigió el agente y repitió la tarea.
- **Ayudas del agente:** 2 injertos (4B, en `js-tildes`) y 5 restauraciones (3 del
  3B, 1 de Gemma, 1 del 4B) en las 36 ejecuciones.
- **Regresiones:** 1 parche (4B, en `js-iniciales`) rompía una prueba que antes
  pasaba. La app dio el cambio por no verificado.
- **Falsos positivos:** 8 de 36. «Verificado» significa que pasan las pruebas que
  hay. Revisa el diff.

### Aceptación de la CLI (sin red, Qwen3.5 4B, modo `task`)

Los tres casos pasan, con pruebas reservadas: pedidos en Python con 85 archivos
(94 s), factura en Python (103 s) y reservas en Dart (130 s).

### Recorrido en la app (Linux, sin red)

| Paso | Resultado |
|---|---|
| Cerrar y reabrir: proyecto, pestaña, modelo y tarea a medias | se recuperan |
| Cambiar del 3B al 4B sin perder la sesión | correcto |
| «Añade búsqueda sin distinguir mayúsculas ni tildes…» con Qwen3.5 4B | resuelto en menos de 9 min; 8 de 8 pruebas y las reservadas |
| El mismo encargo con Qwen2.5-Coder 3B | no: perdía la búsqueda por ciudad. Ahora la app lo avisa |
| Rechazar un archivo, exportar parche y ZIP, guardar | correcto; `git apply --check` acepta el parche |
| Anchos de tableta (1000 px) y teléfono (412 px) | correcto |

### Autorreparación

`tool/autorreparar.py`, con Qwen2.5-Coder 3B, sin red: reparó una regresión en
`vector_math.dart` sobre una copia sin historial. 204 s, 3 llamadas, 4,2 GB.
Pasan la suite completa y las reservadas. El repositorio original no cambió.

### Por plataforma

| Plataforma | Comprobado | Sin comprobar |
|---|---|---|
| Linux x64 | app, CLI, instalador de CI, actualización 1.6.0 → 1.7.0 y vuelta | GPU real |
| Web (Chromium) | arranque y Code sin red, motor (e2e en CI) | una tarea completa de Code con modelo; Safari y Firefox |
| Windows x64 | instalador y pruebas de proyecto en CI | la app en un equipo |
| Android | el APK compila e incluye QuickJS | la app en un dispositivo |
| macOS (Apple Silicon) | motor en el procesador, JavaScript, arranque de la app y pruebas aisladas de Python, Node, TypeScript, Jest, Mocha, Vitest y Go en CI (también desde la terminal) | Metal con un modelo entero; una tarea completa de Code; un Mac de una persona |
| iOS | nada en esta versión | todo |

## Reproducir

```sh
python3 tool/banco_code.py lili-code medidas.json modelo.gguf --segundos 600
python3 tool/autorreparar.py lili-code modelo.gguf informe.json
python3 tool/acceptance_linux16.py lili-code modelo.gguf task
```

`LILI_TRACE=archivo` guarda cada petición y respuesta del modelo. La
traza contiene el código del proyecto: no la compartas.

## Encargos ajenos: fallos reales de bibliotecas, 31-12-2026

`tool/banco_real.py`: 12 errores y mejoras que sus autores ya resolvieron en bibliotecas publicadas. El código y las
pruebas que juzgan son suyos; el texto de cada encargo lo escribimos nosotros. CI `52883046462`, 900 s por encargo,
los mismos tres modelos. «Antes» es `4d18235`; «1.25.0» es `80cb245`.

| Modelo | OpenCode 1.19.6 | Antes | 1.25.0 |
|---|---|---|---|
| Gemma 4 E2B | 0 (376 s) | 0 (438 s) | 0 (406 s) |
| Qwen2.5 Coder 3B | 0 (142 s) | 0 (900 s) | 0 (900 s) |
| Qwen3.5 4B | 1 (900 s) | 0 (849 s) | 1 (848 s) |
| **Total, de 36** | **1** | **0** | **1** |

Entre paréntesis, la mediana. Ningún falso «verificado» en Code. OpenCode resolvió `hum-metrica` y Code `go-ceros`,
que se salvó porque `--patch` guarda el parche en cuanto pasan las pruebas: el tiempo se agotó después.

**Con estos modelos y en CPU, ninguno de los dos sirve para arreglar fallos de proyectos reales.** La ventaja de Code en
los 43 encargos propios, que son archivos cortos, no se traslada.

Por qué falla Code: varias bibliotecas son un solo archivo largo (`parse` tiene unas 1.075 líneas). El modelo lo reescribe
entero, pierde funciones y Code lo rechaza («sin parche»), o se le acaba el tiempo. Es lo primero que hay que atacar:
enseñar y cambiar solo la función afectada, sin que el modelo tenga que devolver el archivo.

### Trabajando por líneas, 1-1-2027

Los mismos 12 encargos frente a la 1.29.0, en la CI (`53206436195`, `33ac2e5`), 900 s:

| Modelo | 1.29.0 | Por líneas | Resueltos ahora |
|---|---|---|---|
| Gemma 4 E2B | 0 | 3 | `hum-metrica`, `hum-bytes`, `go-ceros` |
| Qwen2.5 Coder 3B | 0 | 0 | |
| Qwen3.5 4B | 0 | 2 | `hum-metrica`, `hum-bytes` |
| **Total, de 36** | **0** | **5** | |

Cinco ganados, ninguno perdido (p = 0,06), sin falsos «verificado» y en 337 minutos en vez de 394. Casi siempre se
llega ya a un cambio que se puede probar: antes la mayoría acababa «sin parche».

**Cómo leerlo.** Cuatro de los cinco son encargos cuyas trazas se miraron al hacer el cambio (`hum-metrica` y
`hum-bytes`), así que la cifra es optimista; `go-ceros` no se miró. De `parse`, el archivo de 1.075 líneas, no sale
ninguno de los siete. Sigue sin servir para fiarse de él en proyectos reales con estos modelos. Para la próxima medida
hacen falta encargos nuevos. Code no se ha vuelto a comparar con OpenCode.

## Pendiente

1. **Firma de Android (S3).** Cada release lleva una clave distinta y no se puede
   instalar encima de la anterior. El propietario debe crear la clave y guardarla
   también fuera de GitHub: si se pierde, se pierde la actualización.

   ```sh
   keytool -genkeypair -v -keystore lili.jks -alias lili -keyalg RSA -keysize 4096 -validity 10000
   base64 -w0 lili.jks
   ```

   El segundo resultado va en el secreto `ANDROID_KEYSTORE_BASE64` y la
   contraseña en `ANDROID_KEYSTORE_PASSWORD`. La primera versión firmada así
   todavía exigirá desinstalar; las siguientes, no.
2. Probar en un teléfono Android y en un Windows reales.
3. Reconocer más código correcto sin volver a dar falsos. Es lo que más falta: la mayoría
   de las soluciones buenas se quedan en duda. Escribir otra solución desde cero ante una
   duda no compensó: 29 % más de tiempo y ninguna mejora.

## Código adaptado de OpenCode y VS Code

Los dos son MIT: el aviso está en cada archivo, en `NOTICE` y en Ajustes → Licencias
de terceros. Revisado sobre OpenCode `7445d272` y VS Code `19d8695c`. Está
portado a Dart y probado en `test/texto_code_test.dart`; la unión a tres se
compara con `git merge-file` sobre archivos al azar.

| Qué | De dónde | En Code |
|---|---|---|
| Edición tolerante y pistas al fallar | OpenCode, `tool/plugin/edit.ts` | `texto/edicion.dart` |
| Parches `*** Begin Patch` | OpenCode, `util/src/patch.ts` | `texto/parche_codex.dart` |
| Diferencias y bloques movidos | VS Code, `defaultLinesDiffComputer` | `texto/diferencias.dart` |
| Unión a tres | VS Code, `mergeEditor/browser/model` | `texto/fusion.dart` |
| Búsqueda por letras | VS Code, `base/common/fuzzyScorer.ts` | `texto/difusa.dart` |
| `AGENTS.md` por carpeta (la idea) | OpenCode, `instruction-discovery.ts` | `tarea/nucleo.dart` |

No se ha traído:

- **Lo que pide otra llamada al modelo para arreglar una edición**
  (`editFileHealing.tsx`): en local cuesta medio minuto; la pista gratis va en la
  ronda siguiente.
- **Formatear al guardar** (`formatter.ts`): cambia líneas que nadie pidió.
- **Subagentes, MCP, permisos, instantáneas y compactación**: Code ya los
  tiene, y los suyos dependen de Effect, de su base de datos y de modelos en la nube.
- **La interfaz de VS Code** (Monaco, extensiones, LSP): es TypeScript sobre el
  DOM. En Flutter habría que meter un navegador dentro de la app.
