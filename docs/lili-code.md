# LILI Code

## Novedades de la 1.25.0

### Conversación en la terminal

```sh
cd mi-proyecto
lili-code modelo.gguf     # la próxima vez basta con: lili-code
```

El modelo se carga una vez. Escribe un encargo y después «hazlo también con…»; `/ayuda` enseña
las órdenes.

| Orden | Qué hace |
|---|---|
| `/plan <texto>` | Contesta sin cambiar nada |
| `/diff`, `/probar`, `/comprobar`, `/ejemplo` | Ver el cambio, pasar las pruebas, comprobar el encargo, dar un ejemplo |
| `/deshacer`, `/rehacer` | Cada encargo es un paso |
| `/guardar`, `/commit`, `/rama` | Escriben en el proyecto, siempre después de confirmar |
| `/permitir <archivo>` | Deja cambiar un archivo protegido (una prueba, `package.json`…) en ese encargo |
| `/rapido`, `/afondo`, `/basta` | Ver «Rápido y a fondo» |
| `/modelo`, `/documento`, `/sesiones`, `/nueva`, `/seguir` | Cambiar de modelo, consultar un documento, volver a otra sesión |

Las órdenes sueltas (`task`, `plan`…) siguen igual para guiones. **Cambia el código de salida de
`task`:** 0 verificado, 3 pasa las pruebas pero falta comprobar algo (antes 2), 2 no hay cambio que
sirva, 1 error, 130 si lo paras.

En Windows la terminal es `lili-code.exe`, junto a la app. En Windows y macOS las órdenes sueltas y las
pruebas se comprueban en la CI; la conversación está **sin probar en un equipo**. macOS no se publica.

### Rápido y a fondo

**A fondo** (por defecto) enseña el cambio en cuanto pasan las pruebas y sigue comprobando que haga
lo que pides. Si no quieres esperar, **Quedármelo así**. **Rápido** solo pasa las pruebas del
proyecto y nunca dice «verificado». Se elige en Opciones del agente.

### Da un ejemplo

Con «`iniciales('ana ruiz')` da `'AR'`» en el encargo, Code ejecuta ese caso tal cual, sin que el
modelo lo escriba. Si no se cumple, el cambio no se da por bueno. Si al terminar queda una duda,
**Comprobarlo con un ejemplo mío** la resuelve y deja la prueba en el proyecto.

### Borrar, mover y tocar pruebas

- «Borra `src/viejo.js`» o «Mueve `a.js` a `lib/`» se hacen sin modelo: se corrigen los imports y se
  pasan las pruebas. Si otro archivo usa lo que se borra, lo arregla el modelo antes.
- Una prueba o un archivo de configuración solo cambia si lo nombras en el encargo o pulsas
  **Permitir**. Con una prueba cambiada, el resultado nunca es «verificado»: se enseña para revisarla.

### Sesiones y Git

Cerrar un proyecto ya no pierde nada: **Sesiones** guarda la conversación y los cambios sin guardar.
Se conservan 12; las que tienen cambios sin guardar no se borran solas. Los commits funcionan en
árboles de trabajo (`git worktree`) y usan tu nombre y correo de Git. No se firman con GPG.

## LILI Code 1.9

### Ver la aplicación

Pestaña **Vista previa** (en el teléfono, **Vista**): elige qué arrancar y pulsa
**Ver**. Lo que edites tú o el agente llega a la aplicación abierta sin guardar
nada en el proyecto. Si falla, **Pedir al agente que lo corrija** le lleva el error.

| Qué | Linux | Web y Android | Windows y macOS |
|---|---|---|---|
| Páginas HTML con CSS, módulos e imágenes; SVG; Markdown | en el navegador | dentro de la app | en el navegador |
| JavaScript suelto | Node | dentro de la app | no |
| Programas de consola, con entrada por teclado | sí | no | no |
| Servidores web (Vite, Next, Django, Flask, Go…) | en el navegador | no | no |
| Programas con ventanas | dentro de la app, con Xvfb | no | no |

- **Lenguajes.** Se abre, colorea y edita texto en cualquier lenguaje y alfabeto. En
  Linux hay arranque para unos 45, siempre que esté instalado: `Lanzador` en
  `lib/services/code/lanzador_io.dart`. Si falta algo, la app dice qué instalar.
- **Aislamiento.** En Linux corre en Bubblewrap, sin internet y sin tus archivos. En la
  web, en un marco sin origen y con una política que bloquea toda la red
  (`VistaWeb.politica`). En Android, en un WebView sin red.
- La aplicación no puede usar internet: una página que cargue bibliotecas de un CDN
  no las encontrará. Inclúyelas en el proyecto.

### Editar junto con el agente

- Puedes escribir mientras trabaja. El archivo que tocas pasa a ser tuyo: el agente no
  lo cambia ni lo deshace, y al terminar se repiten las pruebas con tus cambios. Con «Dos
  agentes en paralelo» no se puede editar hasta que acaben.
- **Escribir aquí** (Ctrl+Espacio) completa en el cursor. Lo escrito queda
  seleccionado: bórralo o sigue.
- Las líneas cambiadas llevan el número en rojo. **F12** va a la definición o enseña
  los usos.
- El agente recuerda lo hablado y lee `AGENTS.md`, `CLAUDE.md` o `GEMINI.md` si
  existe en la raíz.
- Los commits llevan tu mensaje, incluyen archivos nuevos y pueden ir en otra rama.

### Herramientas externas (MCP)

Solo Linux. Agente → Opciones → **Herramientas externas (MCP)**. Añade un servidor de
este equipo (carpeta y orden, sin shell). Corre sin internet, ve una copia del proyecto
que no puede cambiar y pide permiso en cada llamada. Nunca se leen servidores del
propio proyecto. Un servidor que necesite internet no funcionará.

### Revisión de seguridad

El escudo de la barra busca fallos conocidos, los demuestra y prepara su arreglo. En
Linux también desde la terminal: `lili-code seguridad`. Cómo funciona, medidas y
límites: `docs/28-seguridad.md`.

### Pruebas en Windows

JavaScript y TypeScript con Node, Python con unittest y Go, en un AppContainer sin red. El
programa tiene que estar en «Archivos de programa» (instalación para todos los usuarios):
Windows no deja que el aislamiento lea los programas de tu carpeta personal. Go compila
fuera del aislamiento, sin red y sin ejecutar nada del proyecto; las pruebas van dentro.

Para Jest y Mocha, Code hace una copia de `node_modules` que las pruebas pueden leer y no
cambiar, y la repite después de cada `npm install`. Ocupa lo mismo que la original y se borra
a los 30 días sin usarla. Una prueba que abra otros programas falla: el aislamiento no la deja.

### Pruebas en macOS

JavaScript y TypeScript con Node, Jest, Mocha o Vitest; Python con unittest o pytest, y Go. Usa el
aislamiento del propio sistema (`sandbox-exec`): sin red, ni siquiera con otros programas del mismo
equipo, sin ver tu carpeta personal y escribiendo solo en la copia. Una prueba que arranque un
servidor local falla. macOS no deja limitar la memoria; sí el tiempo y el número de procesos.

## LILI Code 1.7

### Empezar

1. **Mis modelos** (icono del chip, en Chat y en Code) → Importar → **Usar**.
   Vale cualquier GGUF generador que admita el motor, esté o no en el catálogo.
2. **Code** → abre una carpeta, un ZIP o archivos, o crea un proyecto.
3. Describe el cambio. El agente trabaja en una copia, ejecuta las pruebas y
   enseña las diferencias en **Cambios**: acepta, rechaza por fragmentos,
   guarda o exporta un parche o un ZIP.
4. Antes de quedarte sin red, el icono del avión comprueba qué falta.

### Qué ejecuta las pruebas

| Proyecto | Linux | Windows | Android | Web |
|---|---|---|---|---|
| JavaScript CommonJS | Node o QuickJS | Node o QuickJS | QuickJS | QuickJS |
| Jest, Mocha | Node y `node_modules` | Node y `node_modules` de npm o yarn | no | no |
| Vitest | Node y `node_modules` | no | no | no |
| Python | unittest, pytest | unittest | no | no |
| Dart, Flutter | SDK en el PATH | no | no | no |
| Go | la herramienta instalada | Go 1.18 o posterior | no | no |
| Rust, Ruby, PHP, Make | la herramienta instalada | no | no | no |
| TypeScript sin Jest ni Vitest | Node 22.6 o posterior (o `tsx` en el proyecto) | Node 22.6 o posterior | no | no |
| Java, Kotlin con Maven o Gradle | JDK y las dependencias ya descargadas | no | no | no |
| Java sin Maven ni Gradle | JDK: clases `…Test` con `main` y `assert`, o JUnit si está en `~/.m2` | no | no | no |
| C# | SDK de .NET (probado con la 8) y los paquetes ya descargados; cada proyecto de pruebas (xUnit, NUnit, MSTest) | no | no | no |
| C, C++ con CMake | CMake y CTest | no | no | no |
| C, C++ sin CMake | gcc: cada `test_*` o `*_test` es un programa; vigila la memoria | no | no | no |
| Más de 40 lenguajes sueltos (lista abajo) | la herramienta instalada: cada `test_*`, `*_test` o `…Test` es un programa que acaba con error si algo falla | no | no | no |
| Otros | no | no | no | no |

En macOS, lo que dice «Pruebas en macOS». En iOS no se ejecutan pruebas todavía.

**Lenguajes sueltos.** Ada, AWK, Bash, Clojure, COBOL, CoffeeScript, Common Lisp, Crystal, D,
Elixir, Emacs Lisp, ensamblador (NASM), Erlang, F#, Fish, Forth, Fortran, Groovy, Haskell, Haxe,
Julia, Kotlin, Lua, Modula-2, Nim, Objective-C, OCaml, Octave/MATLAB, Pascal, Perl, PHP,
PowerShell, Prolog, R, Racket, Raku, Scala, Scheme, SQLite, Standard ML, Swift, Tcl, Vala,
Verilog, VHDL, Zig y Zsh. La lista está en `lib/services/code/lenguajes.dart`, y
`test/lenguajes_test.dart` prueba cada uno con su compilador real: un programa bueno, uno malo y,
donde se puede, un error de sintaxis (`.github/workflows/lenguajes.yml`).

**Solo edición.** Solidity, ABAP, Apex, SAS, Visual Basic, GLSL, CUDA, Gleam, Elm y otros se
pueden abrir, buscar, editar y cambiar con el agente, pero aquí no se ejecutan.

Que Code sepa ejecutar un lenguaje no significa que el modelo lo escriba bien: los modelos
pequeños conocen mucho mejor Python o JavaScript que COBOL. Por eso se prueba.

Donde pone «no» se puede editar, pedir cambios, revisar y exportar; la app dice
que el cambio está sin comprobar. Las órdenes son fijas
(`lib/services/code/herramientas_proyecto.dart`): ni el modelo ni el proyecto
las eligen. Corren en Bubblewrap, sin red, sobre una copia, y las dependencias
se montan en solo lectura. Instálalas antes de viajar (`npm install`,
`cargo fetch`, `go mod download`, `mvn test`, `gradle test`, `dotnet restore`). Para Java,
C#, C y C++, la verificación por casos (qué exigencia demuestra cada prueba) aún no está:
esas tareas terminan con las pruebas ejecutadas y el aviso de qué queda sin demostrar.

### Terminal

```sh
lili-code task /ruta/modelo.gguf 'Añade …' --patch cambio.patch --stats medidas.json
lili-code plan /ruta/modelo.gguf '¿Cómo añadirías …?'
```

`task` usa el mismo agente que la app. Sin terminal interactiva nunca escribe
en el proyecto.

### Medir

`tool/banco_code.py` da a cada modelo 22 encargos en JavaScript, Python, Go,
Rust, Dart y Ruby, y juzga el parche con pruebas reservadas:

```sh
python3 tool/banco_code.py lili-code medidas.json modelo1.gguf modelo2.gguf
```

### Volver a la versión estable

Las versiones están en [Releases](https://github.com/sp110000/lili/releases).
En escritorio ábrela en otra carpeta; los chats y los modelos se conservan. Las
sesiones de Code de la 1.7 se guardan aparte y la 1.6 no las lee: exporta antes
el parche o el ZIP. En Android no se puede instalar encima una versión anterior
sin desinstalar, y eso borra los datos: haz antes una copia.

## LILI Code 1.6

La opción **Dos agentes en paralelo** está desactivada al iniciar. En Linux,
abre un repositorio con pruebas, carga un modelo de texto local, activa
**Equipo local** y después **Dos agentes en paralelo**. Para mantener el
flujo de la versión 1.5 deja apagado el segundo interruptor. Las propuestas
paralelas no escriben en el repositorio. Revisa los cambios antes de guardar.

La terminal Linux incluye estas órdenes.

```sh
lili-code probe /ruta/modelo.gguf
lili-code parallel /ruta/modelo.gguf 'Corrige los dos fallos de la reserva'
LILI_TEMPLATE=chatml lili-code ask /ruta/modelo.gguf 'Resume los módulos'
```

- **probe** comprueba el contenedor, abre el modelo local y solicita una salida
  breve. Una muestra solo demuestra generación. No mide calidad.
- **parallel** usa dos contextos nativos independientes sobre una misma copia,
  hasta seis rutas editables entre las ocho mejor clasificadas y tres rondas.
  Cada agente propone una sustitución literal por archivo y ronda. La selección
  usa rutas, símbolos y dependencias. El coordinador valida la coincidencia,
  aplica cada lote en memoria y ejecuta la suite aislada. Si no hay una solución
  verificada, descarta sus cambios. Para dos funciones cortas con operadores,
  si la prueba inicial tardó menos de 1,5 segundos, evalúa primero la pareja
  sugerida por los agentes. Puede explorar hasta 48 combinaciones en total y
  deja de iniciar intentos después de 30 segundos. Las pruebas se ejecutan
  en copias temporales. Usa exclusivamente proyectos de confianza. El modo secuencial sigue siendo preferible
  para un solo archivo, cambios amplios o equipos con poca RAM.
- El segundo contexto comprueba MemAvailable en Linux y exige margen adicional.
  Es una estimación. El uso real depende del modelo, la ventana y otros procesos.
- La app nativa puede localizar las partes adyacentes de un GGUF numerado como
  modelo-00001-of-00003.gguf. Conserva los nombres originales. El selector
  del navegador usa su propio motor y no tiene acceso a las partes vecinas.
- En Code se puede elegir la plantilla manualmente. Usa **automática** por
  defecto. El formato de conversación no añade soporte de pesos a llama.cpp.
  El catálogo no es una lista cerrada. La arquitectura, la cuantización y el
  hardware deben ser compatibles. Un adaptador, proyector o modelo de embeddings
  no sustituye por sí solo a un generador de texto.

Para medir autonomía sin tocar el checkout, utiliza Linux con Dart, Python 3,
Git, diff, Bubblewrap y prlimit disponibles. Con el GGUF ya en disco, ejecuta
desde el repositorio.

```sh
python3 tool/autonomy16.py /ruta/lili-code /ruta/modelo.gguf
```

Cada caso empieza con pruebas fallidas en un directorio temporal. La herramienta
ejecuta la terminal sin entrada interactiva, comprueba que los originales no
cambiaron, aplica el parche en el directorio temporal y añade comprobaciones
reservadas. El resultado distingue una respuesta de un parche que supera las
pruebas. Son dos casos sintéticos de varios módulos, no una medida general.

La versión anterior está en https://github.com/sp110000/lili/releases/tag/v1.5.0.
Para volver atrás en escritorio, cierra la app y abre la versión anterior en
otra carpeta. Conserva los datos, modelos y copias de trabajo.

## LILI Code 1.5

La terminal Linux `lili-code` está en la carpeta descomprimida junto a la
aplicación. Añade esa carpeta a PATH o usa la ruta completa. Ejecuta desde la
raíz de un proyecto de confianza con Git, Bubblewrap, prlimit, diff y el SDK
en PATH. Para trabajar sobre LILI usa un checkout con Flutter 3.38.10
y dependencias ya resueltas. No se necesita un servicio de inferencia ni Node
para generar respuestas en esta terminal. El modelo GGUF se elige en cada tarea.

```sh
lili-code map lib/services/code/code_agent.dart
lili-code search 'class CodeWorkspace'
lili-code git status
lili-code test
lili-code ask /ruta/modelo.gguf '¿Dónde se validan los cambios?'
lili-code repair /ruta/modelo.gguf 'Investiga la regresión que muestran las pruebas'
lili-code team /ruta/modelo.gguf 'Actualiza el comportamiento y sus llamadas en lib/'
```

Cada orden es una sesión. ask solo permite consultar. repair intenta una
reparación y team mantiene un plan de varios archivos. Estas dos órdenes
presentan un diff tras verificar las copias. Solo guardan si escribes GUARDAR
en un terminal interactivo y vuelven a pasar las pruebas. Con salida redirigida
puedes conservar el parche sin tocar el proyecto. Diagnósticos en stderr.
La CLI no crea commits ni usa una shell arbitraria. El modelo puede proponer
cambios equivocados aunque la suite pase. Revisa la cobertura y el diff.

En la interfaz, Equipo local dispone de hasta 48 pasos y 12 rondas durante
la edición, además de una comprobación final. Admite hasta 12 sustituciones
por lote en archivos existentes. O se aceptan todas en memoria o se descarta
el lote. Deshacer restaura la copia previa a la última tarea antes del guardado.
La revisión trabaja con fragmentos de cada archivo modificado. El mapa resuelve
importaciones por ruta y detecta declaraciones mediante patrones, con posibles
falsos positivos. Las consultas Git reflejan el disco, no las copias.

Web admite hasta 400 archivos y QuickJS para JavaScript síncrono CommonJS
(.test.js y .test.cjs). Exporta antes de recargar. Android trabaja con archivos
seleccionados. Windows y macOS usan copias de escritorio. La ejecución de la
suite Flutter y el guardado en el repositorio siguen en Linux.

Carga un GGUF instruct local en el chat. Pulsa el icono de código y añade
archivos de texto UTF-8 con nombres distintos. Prueba con un archivo saludo.dart
que contenga `const saludo = 'hola';`. Pide «Busca hola, reemplázalo por buenos
días y verifica el resultado». Revisa el cambio, acepta o rechaza y copia el
contenido con el botón del archivo antes de salir. El original permanece intacto.

En modo archivos la sesión solo usa copias en RAM (20 archivos de hasta 200000 bytes al importar).
Las herramientas list, search, read y replace operan sobre esas copias. No hay
shell, red, escritura directa, compilación ni pruebas automáticas del código
seleccionado. El modelo puede equivocarse al seguir JSON o describir acciones.
El registro muestra los resultados reales. Se detiene tras ocho generaciones,
una respuesta repetida o cancelación. Cada tarea empieza sin historial previo.

ContextPolicy selecciona la ventana solicitada por plataforma y RAM total.
Linux y Windows solicitan entre 4096 y 32768 tokens. Android hasta 8192.
El historial y los fragmentos comparten espacio estimado por caracteres.
No se mide la memoria libre, la caché KV ni el límite de entrenamiento del GGUF.
Comprueba el consumo en el dispositivo antes de usar modelos grandes.

Pruebas con modelo simulado mediante `flutter test test/lili_code_test.dart`.

## Modo repositorio en Linux

En el chat carga un GGUF instruct, abre LILI Code y elige Abrir repositorio
antes de añadir archivos. Selecciona la raíz de un proyecto de confianza.
Ejemplo de tarea «Corrige la regresión de calc.py usando los fallos de unittest».
Se ejecutan pruebas al inicio y tras cada edición. Hasta 16 turnos y 5 rondas
de pruebas por tarea. Si pasan, usa Revisar y guardar en disco. Aprueba todos
los archivos para iniciar la escritura. Salir descarta las copias. No se hace
commit. Las sustituciones son atómicas por archivo, no por lote. Se rechazan
cambios externos en archivos cargados. Evita ediciones concurrentes.

Requiere /usr/bin/bwrap (Bubblewrap con espacios de nombres habilitados),
/usr/bin/prlimit y /usr/bin/python3 o /usr/bin/node (Node 20+ recomendado).
Solo proyectos autocontenidos con tests/test_*.py (unittest discover -s tests)
o *.test.js, *.test.cjs, *.test.mjs (node --test). Sin instalación de paquetes.
Solo se copian .py, .js, .cjs, .mjs y package.json. Se excluyen enlaces,
ocultos, venv, node_modules, build, dist y __pycache__. Máximo 400 archivos,
200 KB por archivo, 8 MB en total, UTF-8 sin BOM. Si faltan recursos o
dependencias, el resultado de la copia puede diferir del proyecto completo.

El modelo no elige ejecutables ni argumentos. Pruebas sin red, con /usr,
bibliotecas y copia montados en lectura, /tmp efímero y 40 segundos por suite.
Usa solo código de confianza. El aislamiento no garantiza resistencia a código
hostil. Si Bubblewrap falla, la app no ejecuta pruebas fuera del aislamiento.
La validación solo comprueba salida y estado del proceso, no cobertura.

Para probar también el aislamiento en Linux ejecuta
`LILI_BWRAP_TEST=1 flutter test test/local_repo_test.dart`.
Por defecto el test usa unittest real en un proyecto de prueba fijo y simula
la respuesta del GGUF.

## Dart, Flutter y Git en Linux

Elige un proyecto con pubspec.yaml, lib/ y test/. El agente edita únicamente
archivos Dart de lib/, excepto .g.dart y .freezed.dart. Para paquetes prepara
primero las dependencias y los artefactos de prueba sin conexión. Usa un SDK
instalado fuera del proyecto, en PATH o mediante FLUTTER_ROOT o DART_SDK.
Bubblewrap expone el SDK y los paquetes de la caché en lectura. El proyecto de
prueba temporal sí admite escritura. No hay acceso a la red en la prueba.
Los proyectos que dependen de servicios externos, rutas no copiadas, plugins
nativos o recursos ausentes pueden fallar dentro del aislamiento.

Flutter ejecuta la herramienta del SDK con test --no-pub. Dart usa dart test.
Para proyectos Dart sin package_config se admite un test/run.dart autónomo
que imprima TESTS_OK solo al pasar. Límite de 210 s por proceso de SDK.
Abre la raíz de este repositorio, selecciona la tarea y comprueba la salida
de las pruebas antes de aprobar los cambios.

Git requiere /usr/bin/git, .git como directorio y HEAD existente. Usa un
repositorio de confianza y configura user.name y user.email en el propio
repositorio. El entorno aislado no carga tu configuración global. Para crear
un commit empieza con archivos rastreados limpios. Tras guardar, pulsa
«Ver diff y crear commit local». Solo se incluyen los archivos revisados de
esta sesión. Se comprueban HEAD, el índice y los contenidos antes de confirmar.
No hay push, reset ni publicación automática. Tras cada commit usa «Cerrar
proyecto» y vuelve a abrir la carpeta.

## Evaluación reproducible

Con el SDK, Bubblewrap, dependencias del proyecto, Node 22 y node-llama-cpp 3
instalados, ejecuta `bash scripts/agent_gguf.sh /ruta/modelo.gguf`
con un GGUF instruct ChatML. Usa llama.cpp en CPU por entrada estándar y
generación local a temperatura cero. Introduce un fallo en una copia
temporal de context_policy.dart y verifica tanto el resultado de una prueba
Dart como la igualdad con la versión original. El modelo recibe la tarea y
la salida de las herramientas. No recibe la versión original. La evaluación
no aplica parches al repositorio. Una prueba puntual no mide la tasa de
éxito general. En CI se descarga el GGUF al preparar el entorno y se verifica
su SHA-256. La aplicación no requiere esa descarga si ya tienes un modelo.

## Equipo local y memoria

En LILI Code abre una carpeta y activa Equipo local. Planificación,
edición y revisión usan el GGUF cargado en secuencia. Se ordenan los archivos
por ruta y símbolos. Si está disponible el modelo de embeddings instalado, se
añade similitud coseno sobre descriptores de cada archivo. El índice reside
en RAM durante la sesión. La revisión se limita a fragmentos de hasta ocho
archivos. La validación final vuelve a ejecutar la suite antes de guardar.

Memoria del proyecto es opcional. Guarda en texto local hasta cinco resúmenes
de tareas y rutas tras guardar cambios. No incluyas secretos en las tareas.
La clave identifica la ruta de la carpeta. Usa Borrar memoria para eliminarlos.
Linux usa XDG_DATA_HOME/lili/code-memory o ~/.local/share/lili/code-memory.
Windows y macOS permiten seleccionar carpetas y trabajar sobre copias. El
aislamiento, Git, la memoria de cambios guardados y las pruebas siguen en Linux.

## Qwen4 y evaluación

El catálogo v2 incorpora Qwen4-35B-A3B en Q4_K_M de lmstudio-community
(36,1 GB, SHA-256 publicado en Hugging Face). Solo escritorio Linux/Windows.
El umbral de 48 GiB es orientativo. No uses este modelo en equipos de 16 GB.
La plantilla de texto usa reasoning_effort off con bloque vacío, según
encoding_qwen4.py del repositorio oficial Qwen/Qwen4-35B-A3B.
El motor nativo se fija en llama.cpp b13602. La prueba de carga en CPU usa
un modelo Qwen2.5 pequeño y no valida el rendimiento ni la carga de Qwen4.

Para evaluar 50 mutaciones ejecuta dart tool/repair50.dart /ruta/modelo.gguf
con las dependencias locales del ensayo GGUF. Es un ensayo de sustituciones
con el fragmento localizado y un intento por caso, sin ejecutar las propuestas.
Incluye 32 conversiones, 6 casos aritméticos, 7 de contexto y 5 de detección
de modelos. El criterio es igualdad exacta con el archivo original, por lo
que alternativas equivalentes también pueden fallar.

La variante REPAIR_GUIDED=1 muestra una máscara en vez del fragmento dañado.
En constantes y nombres se indica el campo exacto que hay que completar.
La respuesta se aplica como texto sin JSON. Es una prueba de completado
guiado más sencilla y sus resultados se reportan por separado.

Resultado medido en CI (ejecución 51117502145, Qwen2.5 1.5B Q4_K_M,
REPAIR_GUIDED=1): **9 de 50** exactos (3, 0, 3, 2 y 1 por cada bloque de 10).
El workflow termina en verde aunque los aciertos sean pocos: mide, no aprueba.
La variante sin guía y otros modelos no están recogidos aquí.

## Mapa del archivo (1.18)

En Editor, deja el cursor sin selección y pulsa el icono de árbol de la barra
inferior. Elige una entrada para ir a la línea y columna. El mapa usa el
texto actual, incluso antes de guardar. Se descarta si cambia el archivo.

- Web: Tree-sitter en un worker local con mensajes LSP para símbolos y
  diagnósticos sintácticos de JS, JSX, TS, TSX, Python y JSON. Compila con
  scripts/build_web.sh (requiere npm). Las gramáticas se sirven desde el
  propio sitio. No hay comprobación de tipos ni resolución de módulos.
- Escritorio: archivos Dart cuando el SDK con analysis_server está en PATH.
  La consulta abre el texto en memoria en una carpeta temporal vacía.
  Los imports del proyecto pueden aparecer como no resueltos.
- Límite de 500 000 unidades UTF-16 por archivo. No se inicia ningún
  servidor al escribir ni se envía el documento al modelo. F12 conserva
  el grafo del proyecto. El mapa no sustituye las pruebas ni verifica cambios.

## Contexto y memoria (1.19)

Los tres modos de Code seleccionan preferencias y antecedentes por coincidencia
con términos de la tarea. Cada parte de un encargo vuelve a seleccionar sus
antecedentes. Desactivar la memoria no borra el historial. La sesión recuerda
la opción. Una tarea con dudas queda pendiente de comprobar.

En ZIP y proyectos en memoria la clave combina nombre, rutas y contenido de
la importación original, sin depender del orden. Editar la copia o recuperar
la sesión mantiene la identidad. Importar otra versión crea otra memoria.
Los registros anteriores basados solo en el nombre se mantienen almacenados
pero no se atribuyen automáticamente, porque podrían ser de otro proyecto.
Las carpetas nativas conservan su almacenamiento habitual.

El presupuesto de entrada del agente se estima en caracteres. Code reserva
espacio para la tarea y el paso actual, y comparte el resto entre instrucciones,
antecedentes, documentos y código. Las referencias explícitas y los cambios
tienen prioridad. Si una línea es excesiva, se muestra un fragmento marcado.

## Terminal de proyecto (1.20)

En teléfono toca el icono de terminal junto al proyecto. En tableta y escritorio
despliega Consola o pulsa la flecha de ampliación. El icono del campo de entrada
ofrece órdenes y las últimas 30 consultas distintas. Las flechas arriba y abajo
recorren el historial. Seleccionar una orden la deja en el campo para revisarla.

| Orden | Alcance |
| --- | --- |
| `help`, `ls src/`, `read src/suma.js:5` | Ayuda, archivos y líneas de la copia |
| `search texto`, `refs suma`, `map src/suma.js` | Texto literal, referencias y relaciones |
| `status`, `diff`, `diff src/suma.js` | Cambios sin guardar en la copia |
| `test` | Misma prueba que el botón Ejecutar pruebas |
| `check` | Análisis de archivos modificados cuando hay herramientas locales |
| `build` | Compilación temporal de Flutter web con SDK y aislamiento compatibles |
| `git status`, `git diff`, `git log` | Lecturas del repositorio en disco |
| `clear` | Limpia consola e historial, conserva archivos y conversación |

Solo se interpretan estas órdenes internas. La entrada estándar de los programas
sigue en Vista. Las consultas y su salida abreviada quedan en memoria mientras
el proyecto siga abierto. Las pruebas mantienen el registro habitual de sesión.
El botón de conversación incorpora un extracto de la última salida al borrador
sin enviarlo. Revisa el contenido antes de enviarlo. Compilar o analizar no
marca el encargo como verificado.

## Especialistas (1.21)

En Opciones del agente activa Revisión por especialistas para el modo Programar.
Se recuerda al recuperar la sesión y empieza desactivada en proyectos nuevos.
Con el modelo local cargado, dos consultas secuenciales de hasta 160 tokens cada
una revisan extractos de hasta ocho archivos cambiados en ese encargo. Se excluyen
los archivos que la persona estaba editando. Compatibilidad busca regresiones y
Diseño de pruebas propone un caso límite. Los informes se pueden desplegar en el
panel del agente. No ejecutan herramientas ni cuentan como pruebas. Si la copia
cambia durante la revisión, se descartan los informes.

Dos agentes en paralelo sigue siendo una opción distinta de Linux. Si falta
memoria, no hay dos archivos editables o no abre el segundo contexto, Code
vuelve a la ruta secuencial habitual con conversación, documentos y permisos.

## Inferencia local (1.22)

El agente muestra la espera hasta el primer fragmento y estima la velocidad a
partir de los fragmentos siguientes. La estimación en pantalla puede diferir
de la tokenización interna del modelo. La carga inicial del modelo queda fuera.

El contexto conserva hasta doce fragmentos de archivos largos durante un encargo.
Al cambiar el contenido se recalcula la línea más relevante. Si solo cambia el
presupuesto, se reutiliza la línea y se vuelve a recortar el texto. La caché no
se persiste ni se comparte entre tareas. No se reutilizan respuestas generadas.

La prueba web compara la espera inicial con distintos modos de caché del motor
y comprueba cancelación, gramáticas y aislamiento entre respuestas en Chromium.
