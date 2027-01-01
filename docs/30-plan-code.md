# 30 · Plan: LILI Code frente a Codex y OpenCode

Escrito el 30/12/2026 sobre la versión 1.24.5. Reúne todos los problemas de la revisión de ese
día y el orden para resolverlos.

**Estado (31/12/2026, publicado en la 1.25.0).** Hecho y con pruebas: F1–F7, D1, D2, C1–C5, T1–T5, V1–V3,
M3 (sin el proyecto Flutter con paquetes) y M4. V4 no se ha intentado. T6 está escrito y **sin
probar** en un Windows o un Mac de una persona. P2 necesita equipos reales. M1 y M2 están en `docs/23`: con tres modelos
pequeños, OpenCode resuelve 30 de 129 y Code 87. P1: la edición nueva bajó a 82, se corrigió y en la
repetición da 86 frente a 83, sin falsos «verificado»: cumple la regla, sin demostrar una mejora.
Con fallos reales de bibliotecas ajenas, OpenCode resolvía 1 de 36 y Code 1; trabajando por líneas, Code 5 (`docs/23`,
con la salvedad que se dice allí): **todavía no se puede decir que compita ahí**.
P3 hecho. La 1.26.0 (LILI) lleva el mismo agente.
T7 hecho: Codex 0.180.0 completa un encargo contra `/v1/responses`, con respuestas fijas en vez de un
modelo. Además, las órdenes claras de archivos se cumplen sin modelo.

**Meta.** Con el mismo modelo local, resolver al menos tantos encargos como OpenCode, sin más
falsos «verificado» que hoy, y poder hacer las tareas normales de un proyecto: cambiar una
prueba, borrar un archivo, tocar la configuración y conversar desde la terminal.

**No es la meta** dar al modelo una shell libre. La ventaja de Code es trabajar sin red, en el
teléfono y en la web, aislado y sin decir que algo está comprobado cuando no lo está.

## Reglas para todas las fases

1. Cada problema se cierra con una prueba que falla antes del cambio y pasa después.
2. Si cambia lo que lee o decide el modelo (marcado **Medir**), se mide con `banco_code.py` antes
   y después. Se queda si no resuelve menos, no añade falsos «verificado» y no tarda más de un
   25 % más (los límites de `docs/25`). Una o dos tareas de diferencia no demuestran nada.
3. `flutter analyze` sin avisos y `flutter test` en verde. Lo que use el aislamiento se prueba
   además en el trabajo de CI con Bubblewrap.
4. Sin red nueva, sin telemetría y sin subir `lib/app_version.dart` (publica) salvo permiso expreso.
5. Un cambio por PR. Mover código y cambiar lo que hace nunca van juntos.

Evidencia: **E** reproducido ejecutándolo · **L** confirmado leyendo el código.
Los identificadores son de este plan; `docs/09` usa algunos iguales. Fuera de aquí, cítalos como `30-F1`.

## Fase 0 · Punto de partida medido

Sin esto no se podrá saber si lo demás mejora algo.

| ID | Trabajo | Hecho cuando |
|---|---|---|
| M1 | Medir la 1.24.5 con los 22 encargos y los tres modelos de `tool/banco_ci.json` | Tabla en `docs/23` |
| M2 | Pasar `tool/compara_opencode.py` con el mismo modelo, encargos y juez. No hay ningún resultado en el repositorio | Tabla con versión de OpenCode, tiempos y encargos, **también si perdemos** |
| M3 | Encargos nuevos para lo que hoy es imposible: cambiar una prueba, borrar, renombrar, tocar la configuración y un proyecto Flutter con paquetes | En `banco_code.py`, con pruebas reservadas; hoy fallan |
| M4 | `casos_test.dart` se salta si no hay aislamiento: mira si está el lenguaje, no Bubblewrap, y da 10 fallos (E) | `flutter test` en verde sin Bubblewrap |

## Fase 1 · Fallos

Cambios pequeños e independientes. F1–F3 primero: engañan o pierden trabajo.

| ID | Problema | Arreglo | Prueba |
|---|---|---|---|
| F1 | Una parte sin cambios sale como «hecha» si se agota el límite: el punto de partida cuenta como versión buena (E, `tarea_code.dart:1732` y `:1751`) | `duda` exige que el punto elegido tenga cambios de esa parte; sin ellos, la parte no está hecha | Cuatro partes y un modelo que no responde nada útil: «Hechas 0 de 4» |
| F2 | La terminal borra la sesión antes de guardar (L, `lili_code.dart:385` y `:459`) | Borrarla solo tras guardar o si la persona descarta. Si falla el guardado, conservarla y decir cómo seguir | Guardado con conflicto y después `resume`: el trabajo sigue ahí |
| F3 | Con una carpeta de modelos, «pasa, con duda» lanza el modelo siguiente y puede pisar el parche (L, `lili_code.dart:196`) | Código de salida propio para la duda; se para ahí. Cada intento escribe su parche y se queda el mejor | Primer modelo con duda: no se abre el segundo |
| F4 | Un cambio en un archivo ajeno impide guardar (E, `repository_io.dart:752`) | Comprobar solo los archivos que se escriben. Si cambió otro, avisar y repetir las pruebas con el disco actual antes de decir «verificado» | `NOTAS.md` cambia fuera y `saludo.js` se guarda; si cambia `saludo.js`, no |
| F5 | Todas las partes comparten 60 respuestas y 45 minutos (E) | Límite por parte y un tope total. Lo que no se intentó se dice aparte de lo que falló | Una parte que gasta su límite no impide la siguiente |
| F6 | Buscar los archivos bloquea la primera vez: 12 s en 404 archivos en debug (E, `project_team.dart:13`) | `allMatches` en vez de `split`, y ASCII por línea. Medido: 2008 → 248 ms compilado, mismos términos en 435 de 435 textos. Ceder el hilo entre archivos | Igualdad de términos, con otros alfabetos |
| F7 | Una respuesta cortada se trata como mal escrita (E). La reserva es de 1152 tokens y se piden hasta 1536, o 2600 en proyectos nuevos (L) | Ver abajo. **Medir** | Bloque sin cerrar: el paso siguiente dice que no cupo y pide `replace` |

**F7 en detalle.** `Generar` devuelve solo texto: pasa a devolver también si se cortó. En nativo
existe `GenerationUsage.truncated`, pero no lo ve si el recorte es por la ventana
(`lili_llm.cpp:652` baja el tope sin avisar), así que hay que marcar los dos casos. La reserva
debe salir de lo que se va a pedir, no ser fija. Las 3 letras por token se corrigen con lo que
midió el motor en las llamadas anteriores de la tarea.

## Fase 2 · Ordenar el código antes de ampliarlo

| ID | Trabajo |
|---|---|
| D1 | Partir `tarea_code.dart` (3177 líneas) en coordinación, edición, proyecto nuevo, contraste y seguridad. Solo mover: mismas pruebas y mismos textos para el modelo |
| D2 | Actualizar `PERMITIDO` en `tool/mejora.py`, que nombra `tarea_code.dart`, y el mapa de `docs/23` |

Va aquí porque la fase 3 toca casi todos esos bloques. **Se comprueba** con un modelo de guion: las
peticiones de antes y de después tienen que ser idénticas letra a letra.

## Fase 3 · Que pueda trabajar en un proyecto de verdad

### C1 · Ver el proyecto Dart y Flutter entero (E)

Hoy solo ve `.dart` de `lib/`, `test/` y `bin/` (`repository_io.dart:383`). No lee `CLAUDE.md` ni
`AGENTS.md`, ni ve `pubspec.yaml`, `docs/`, `packages/` o `web/`.

1. **Antes de nada, el orden de la copia.** `copiar` escribe la copia de trabajo y después llama a
   `SdkWorkspace.prepare`, que copia `packages/` y `pubspec.yaml` desde el disco. Si solo se amplía
   lo visible, se probaría el código **viejo** y saldría en verde. `prepare` no debe pisar lo ya escrito.
2. Leer las instrucciones de la raíz.
3. Indexar el resto con el filtro normal. Un archivo enorme se omite con aviso; hoy el proyecto no se abre.
4. Editar en `packages/*/lib` y en el resto de fuentes. Las pruebas de un paquete se ejecutan en él.

Más archivos compiten por la misma ventana: **Medir**. Si empeora, el código sigue primero y la
documentación solo entra si se nombra.

### C2 · Cambiar pruebas existentes cuando se pide (E)

Hoy «actualiza `saludo.test.js`» se rechaza y la tarea acaba sin cambios.

- **Permiso:** la persona nombra el archivo, o pulsa «Permitir» en la app cuando el agente explica
  qué prueba contradice el encargo. Vale para ese archivo y esa tarea. El modelo no se lo puede dar.
- **Siguen protegidas** las demás, y sigue sin poder quitar comprobaciones sin pedirlo expresamente.
- **No cuenta como demostración.** Una prueba que ha cambiado el agente no puede dar «verificado»:
  como mucho, «pasa, con duda». Su diff sale aparte y primero.
- El código que decide «has roto las pruebas originales» deja fuera las autorizadas.

### C3 · Borrar, mover y renombrar (L)

Acciones `delete` y `move`, solo sobre la copia. Un archivo borrado tiene que existir como estado en
todo lo que hoy supone «modificado o creado»: parche de Git, deshacer, puntos de control, sesión de la
app y de la terminal, ZIP, pruebas, guardado, commit y pantalla Cambios. Al mover, `refs` da los
imports que hay que corregir. Guardar en disco un borrado se confirma aparte. **Medir.**

### C4 · Dependencias y configuración (L)

El agente puede **proponer** cambios en `pubspec.yaml`, `package.json` y similares, con aprobación
de la persona y diff aparte. Los guiones y ajustes que deciden cómo se prueba siguen protegidos. No se
descarga nada: si falta el paquete, dice la orden que hay que ejecutar con conexión.

### C5 · Buscar y leer mejor (E)

- `search` sin distinguir mayúsculas por defecto, patrones simples y filtro por carpeta. Los patrones
  llevan límite de tiempo.
- Dice cuántos resultados hay en total y agrupa por archivo; hoy corta en 12 sin avisar.
- `read` con rango y tamaño según la ventana; hoy son 38 líneas fijas.
- Las palabras raras pesan más al ordenar archivos, y con embeddings se comparan fragmentos (ya existe
  `code_chunker.dart`), no las 100 primeras palabras del archivo.

Se mide también cuántas veces el archivo correcto queda entre los 8 primeros. **Medir.**

## Fase 4 · Terminal con la que se pueda trabajar

| ID | Trabajo | Hecho cuando |
|---|---|---|
| T1 | `lili-code` sin argumentos abre una conversación con el modelo ya cargado, con el mismo `TareaCode` | Dos encargos seguidos cargan el modelo una vez y el segundo entiende «hazlo también en…» |
| T2 | Órdenes `/diff`, `/deshacer`, `/probar`, `/guardar`, `/plan`, `/modelo`, `/sesiones` | Cada una con su prueba, sin modelo |
| T3 | Varias sesiones por proyecto, en la terminal y en la app, que hoy guarda una sola (`estudio.dart:1186`) | Se cierra, se vuelve y se elige; la sesión antigua se conserva |
| T4 | Leer documentos y herramientas MCP desde la terminal, con el mismo permiso por llamada | Sin respuesta de la persona, no hay permiso |
| T5 | Git: carpetas `worktree` y autor del commit de la configuración de la persona | Commit correcto en ambos casos |
| T6 | Windows y macOS. Primero editar y revisar; las pruebas solo donde haya aislamiento comprobado | Probado en CI y en un equipo real; hasta entonces se dice «sin comprobar». **En CI, hecho** en los dos, también desde la terminal; falta el equipo real |

**T7 · `/v1/responses` en `serve` (L).** Codex ha retirado o está retirando la API de chat. Se añaden
la respuesta normal, la de flujo y las llamadas a herramientas, con las mismas defensas que hoy: solo
este equipo, clave y rechazo de páginas web. Hecho cuando un Codex real, con la versión anotada,
completa un encargo con herramientas contra `serve`.

## Fase 5 · Que «verificado» sirva y no haga esperar

En la 1.11.0 salió 5 veces de 66 y comprobar llegó a costar la mitad del tiempo.

| ID | Trabajo |
|---|---|
| V1 | Enseñar el parche en cuanto pasan las pruebas. La comprobación profunda sigue detrás, se puede parar y nunca cambia el parche sin decirlo |
| V2 | Modos **Rápido** (solo pruebas) y **A fondo** (como hoy). Rápido nunca dice «verificado» |
| V3 | La duda dice qué falta por comprobar y ofrece resolverla con un ejemplo de la persona, que se convierte en prueba |
| V4 | Ampliar a cambios en varios archivos, Rust y Go. Ya se intentó y no compensó (`docs/23`): solo con una idea distinta y medida |

Lo que manda es que no suban los falsos «verificado». Para V1, además, el tiempo hasta el primer parche.

## Fase 6 · Medir otra vez y contarlo

| ID | Trabajo |
|---|---|
| P1 | Repetir M1–M3 y publicar antes, después y OpenCode en la misma tabla |
| P2 | Prueba completa en Android, Windows y Linux reales |
| P3 | Actualizar `docs/09`, `docs/23`, `docs/lili-code.md` y `CHANGELOG.md`; proponer la versión |

Solo se dice «compite con OpenCode» si lo enseña esa tabla, y con los modelos medidos.

## Orden y dependencias

```
Fase 0 ─► Fase 1 ─► Fase 2 ─► C1 ─► C2 ─► C3 ─► C4 ─► Fase 5 ─► Fase 6
              │                 └─► C5 ────────────────┘
              ├─► T7   (independiente)
              └─► T1 ─► T2 ─► T3 ─► T4, T5, T6
```

- F1–F6 no esperan a las medidas: son fallos comprobables con pruebas normales. F7 sí espera a M1.
- C1 va antes que C4: sin ver `pubspec.yaml` no se puede proponer un cambio en él.
- T2 usa el deshacer y el diff: si C3 no está, se amplían al hacerlo.

## Riesgos

| Riesgo | Qué se hace |
|---|---|
| Más herramientas confunden a los modelos de 2–4B (ya ha pasado) | Se añaden de una en una y se miden; pueden ofrecerse solo a modelos mayores |
| El agente cambia una prueba para que pase | Permiso de la persona, diff aparte y nunca «verificado» (C2) |
| Se prueba código distinto del que se guarda | Orden de la copia (C1) y pruebas repetidas si el disco cambió (F4) |
| Perder archivos al borrar | Solo en la copia, con deshacer y confirmación al guardar (C3) |
| Sesiones antiguas ilegibles | Formato con versión y prueba con una sesión de la 1.24.5 |

## Decisiones del propietario

Si no se dice otra cosa, vale la propuesta.

1. **Pruebas existentes:** editables si la persona las nombra o las autoriza (C2).
2. **Dependencias:** solo como propuesta que se aprueba (C4).
3. **Modo al empezar:** A fondo, con el parche visible antes (V1, V2).
4. **Comparación con OpenCode:** se publica salga como salga (M2, P1).
