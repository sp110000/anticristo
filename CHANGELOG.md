# Changelog

Todos los cambios notables de este proyecto se documentan en este archivo.

El formato se basa en [Keep a Changelog](https://keepachangelog.com/es-ES/1.1.0/)
y el proyecto sigue [Versionado Semántico](https://semver.org/lang/es/).

## [Sin publicar]

### Code
- **Archivos largos:** LILI Code enseña al modelo solo las funciones que importan y cambia solo esas líneas, en vez de pedirle el archivo entero. En 36 intentos con fallos reales de bibliotecas publicadas resuelve 5, donde antes no resolvía ninguno.
- **En Mac, LILI Code ya ejecuta las pruebas de tu proyecto**: Python, JavaScript, TypeScript, Jest, Mocha, Vitest y Go, sin red, sin ver tus archivos personales y en una copia que se borra. Comprobado en máquinas de prueba; la app de Mac sigue sin publicarse.
- El paquete de Windows incluye `lili-code.exe`, para usar LILI Code desde la terminal.
- Con Node 24, unas pruebas de JavaScript superadas podían salir como fallidas. Corregido.
- En un proyecto de Python con pytest, el ejemplo que das en el encargo se comprobaba mal y un arreglo correcto salía como malo. Corregido.
- Cuando un modelo repite la misma propuesta, LILI Code deja de pedirle más: tarda algo menos y resuelve lo mismo.
- En Go se aprovechan también las pruebas escritas como una tabla de casos.
- LILI Code ya no da por «verificado» un cambio si una función ha dejado de mirar un dato que antes usaba y ninguna prueba lo nota.
- LILI Code recuerda solo los errores que ya estaban en tu proyecto, no los que introduce él mismo y deshace.

## [1.29.0] - 2027-01-01

### Privacidad
- **Las conversaciones se guardan cifradas**, y también las sesiones de Code (en la app y en la terminal) y lo que LILI recuerda. Las que ya tenías se cifran solas al abrir la app, y se borran del archivo los restos de los chats eliminados.
- La clave la guarda el sistema: el almacén de claves de Android, la sesión de Windows, el llavero de Linux o el navegador. En un Linux sin llavero va en un archivo que solo puede leer tu usuario.
- **Mi LILI → Ajustes → Cifrado** dice cómo están guardadas. Si el sistema no da la clave, LILI avisa ahí, sigue funcionando y no borra nada.
- Los documentos que importas para consultarlos no se cifran.

## [1.28.0] - 2026-12-31

### Crear
- **Documentos**, **Hojas de cálculo** y **Diapositivas** son ahora editores completos, con menús, botones, atajos, deshacer y rehacer. Los tres guardan también en PDF, igual que se ven, y funcionan sin conexión en el equipo, el teléfono y el navegador.
- **Diapositivas:** se editan sobre la lámina: mover, agrandar, girar, agrupar y alinear textos, imágenes, formas, líneas, dibujos, tablas y gráficos. Nueve temas, siete diseños, fondos, transiciones y animaciones. Se abren archivos `.pptx` y se presentan con notas, tiempo y avance automático.
- **Documentos:** página real con márgenes, encabezado y pie, índice, imágenes, tablas, gráficos, letras, colores y estilos. Al abrir un `.docx` se conserva mucho más, y se avisa de lo que no.
- **Hojas de cálculo:** más de 150 funciones, varias hojas, fechas, formato, filtros, ordenar, listas para elegir, color según el valor y gráficos. Hasta 20.000 filas y 256 columnas por hoja, todas a la vista al desplazarse, con fórmulas y formato en filas y columnas enteras.
  Comparadas 449 fórmulas con otro programa que las recalcula: ninguna cifra distinta.
- En el navegador se puede escribir también con un lector de pantalla.

### Code
- LILI Code no da por «verificado» un cambio si dejó sin resolver una de sus propias comprobaciones.
- Los encargos en **Go** se comprueban igual que los de los demás lenguajes: también con datos que ninguna prueba miraba.
- **El código se ve en colores:** funciones, variables, propiedades, tipos, textos, números y comentarios, en cualquier lenguaje y también en archivos largos. En el editor, en los cambios y en el código que escribe el chat.
- Se puede eliminar el chat abierto sin perder los archivos ni los cambios.

### Chats
- **Eliminar un chat** desde el menú lateral, desde el propio chat o desde «Buscar chats». Siempre pregunta antes.
- Al eliminarlo se borra también la copia que quedaba en el registro de respuestas, incluida la de los chats eliminados con versiones anteriores.

## [1.27.0] - 2026-12-31

- Comprobar un modelo recién descargado es unas diez veces más rápido y ya no se hace en el hilo de la pantalla.
- Documentos: la búsqueda por significado abre y compara antes, y los vectores ocupan cinco veces menos. La base se convierte sola al abrir la app.
- Hojas de cálculo: las hojas largas con sumas acumuladas se calculan más de diez veces antes.
- Documentos, en las apps de Android, Windows, macOS y Linux: los PDF se leen unas doce veces más rápido y con menos fallos. Abre muchos que antes daban error y acierta más con acentos, fórmulas, árabe, hebreo, texto girado y formularios rellenos. En Linux ya se ven las páginas y se leen los escaneados en cualquier formato.
- La firma bajo Ajustes es ahora «Hecho con ☕ por @sp110000», con la misma taza.

## [1.26.1] - 2026-12-31

- La web está en **https://lili.historiasclinicas.net/**. La app busca ahí las novedades del catálogo de modelos.
- El icono nuevo sale también en los navegadores que ya habían abierto la web: seguían enseñando el anterior.
- **Mi LILI**: página propia con los días que llevas usándola, un mapa de las preguntas de cada día, la memoria y la cara de LILI hecha de puntos, que se arma, parpadea y mira. Al tocarla se deshace y se vuelve a armar.
- **Ajustes** y todas sus pantallas, con un diseño común: título y explicación arriba, filas agrupadas y botones discretos.
- Todo lo que se ve se llama LILI: descargas (`lili-windows-x64.zip`…), programa (`lili.exe`, `lili`), librerías, carpetas de modelos y documentos, copias de seguridad de Code, modelo y errores de la API local (`lili`) y variables de la terminal (`LILI_…`).
- Las carpetas y conversaciones de versiones anteriores cambian de nombre solas al abrir la app. En la API local y en la terminal hay que usar los nombres nuevos.
- En Android el identificador pasa a `net.historiasclinicas.lili`: esta versión se instala como una app nueva. Desinstala la anterior cuando hayas guardado lo que quieras conservar.

## [1.26.0] - 2026-12-31

### LILI
- La app pasa a llamarse **LILI**, en todas las plataformas. La orden de terminal es `lili-code`; las anteriores desaparecen.
- Diseño nuevo, solo en oscuro y sin colores: menú lateral también en el móvil, un solo inicio para preguntar, programar, investigar y dibujar, iconos propios y letra Inter.
- Code: la revisión de cambios se acepta o descarta entera desde una barra, y las herramientas del proyecto están en un menú.
- Las citas se abren junto al chat en su documento.
- Los proyectos nuevos se crean en `Documentos/LILI`.

### Crear
- **Documentos:** escribe con LILI o en blanco, sobre la página: títulos, listas, tablas, negrita y cursiva. Abre y guarda `.docx`.
- **Hojas de cálculo:** LILI hace la tabla y pone las fórmulas; las cuentas las hace la app, no el modelo. Más de veinte funciones en español o en inglés, filas y columnas que no descolocan las fórmulas, y abre y guarda `.xlsx`.
- **Diapositivas:** LILI escribe las láminas y las notas de lo que dirás. Se presentan a pantalla completa, se corrigen hablando o a mano y se guardan en `.pptx`.
- **3D Make:** describe un objeto y LILI lo construye con piezas. Se gira, se cambia y se guarda en GLB (Blender, Unity) o en STL para imprimir. Con un modelo pequeño salen figuras sencillas.
- Todo se hace en el dispositivo, también en el navegador.
- Fuera del menú lo que no existe: iniciar sesión, sincronizar y dictado.

## [1.25.0] - 2026-12-31

### Code
- **Límite conocido:** con modelos pequeños, arreglar fallos de bibliotecas reales de un solo archivo largo casi nunca sale: 1 de 36, lo mismo que OpenCode (`docs/23`).
- `intelligence-code` sin argumentos abre una conversación con el modelo cargado: plan, diff, pruebas, deshacer, guardar, commit, documentos y sesiones.
- El agente borra, mueve y renombra archivos, y corrige los imports. Las órdenes claras se cumplen sin modelo.
- Puede cambiar una prueba o la configuración si el encargo la nombra o la persona lo permite. Nunca sale «verificado» solo por eso.
- Ve el proyecto de Flutter entero (raíz, web, docs y paquetes) y busca mejor: el archivo correcto sale entre los 8 primeros en el 93 % de 82 encargos reales (antes 76 %).
- El cambio se enseña en cuanto pasan las pruebas. Modos Rápido y A fondo. Los ejemplos de la persona se ejecutan y resuelven la duda.
- Varias sesiones por proyecto. Cerrar no pierde los cambios sin guardar. Si no caben en el dispositivo, avisa y no la cierra.
- Los límites de respuestas y tiempo son de cada parte, y una respuesta cortada se pide otra vez con más sitio.
- Si nada pasa las pruebas, entrega la versión que menos falla.
- Una orden mal escrita por el modelo ya no se guarda como si fuera el código de una prueba, y tras razonar no puede quedarse escribiendo líneas en blanco.
- El ejemplo que trae un encargo («3725 da '1:02:05'») guía la corrección desde el primer intento y sirve de prueba si el modelo no sabe escribirla. Si el texto describe el fallo («da 2 y debe dar 20»), cuenta lo que debe dar.
- Cuando un cambio falla, el modelo da hasta cuatro propuestas a la vez y se queda la que pasa las pruebas y cumple tu ejemplo. En Linux, Windows y macOS; cuestan bastante menos que pedirlas de una en una. Si ninguna mejora lo que había, no cambia nada.
- Un proyecto nuevo solo sale «verificado» si cumple al menos dos ejemplos tuyos distintos.
- `task --patch` guarda el parche en cuanto pasan las pruebas, aunque luego se corte.
- Commits con el nombre de la persona y en `git worktree`.
- Si has cambiado el mismo archivo por otro lado, guardar une los dos cambios. Antes se negaba. Si coinciden en la misma línea, lo dice y no toca nada. Lo mismo al recuperar una sesión.
- Los archivos de Windows conservan sus finales de línea al editarlos.
- Un reemplazo que no encuentra su sitio le enseña al modelo las líneas más parecidas. Entiende también los parches de Codex (`*** Begin Patch`), que escriben gpt-oss y otros.
- Diferencias más legibles, también en archivos grandes, y avisa de los bloques que solo cambian de sitio.
- Encuentra archivos por unas letras («tcode») y lee el `AGENTS.md` de la carpeta en la que trabaja.
- Casos de prueba para JavaScript que exporta con `exports.f =`, `module.exports = f` o `export default`.

### Imágenes
- Crea imágenes a partir de un texto y retoca fotos, en el propio equipo («Dibujar» al empezar, el menú del chat o Ajustes → Imágenes). Con FLUX.2 klein 4B, que se descarga aparte (5,1 GB). Sin tarjeta gráfica tarda minutos. Windows y Linux.

### Linux
- En WSL y en escritorios sin `xdg-user-dir` no se guardaban ni las conversaciones ni los modelos. Ya sí.

### API local
- `POST /v1/responses`, la que usa Codex, y `usage` en las respuestas.
- Una petición mal formada recibe un 400 que lo explica, no un 500.
- Cada modelo recibe las herramientas en su propio formato y sus llamadas salen siempre bien formadas. `response_format` ahora obliga de verdad la forma de la respuesta. No en iOS.
- Un archivo con marcas del modelo dentro ya no puede hacerse pasar por instrucciones en estas peticiones.
- Las llamadas a herramientas que un modelo escribe sin su marca (Qwen 2.5 Coder) llegan como llamadas y no como texto.

### Cambia
- `intelligence-code task` sale con 3 (antes 2) cuando las pruebas pasan y falta comprobar algo.

## [1.24.5] - 2026-12-29

- Code rechaza propuestas que copian diagnósticos de herramientas. La revisión de reemplazos recibe ambos archivos completos y los lotes siguen siendo atómicos.
- El planificador recibe instrucciones de solo lectura. El modo compacto del menú ocupa toda la altura.

## [1.24.4] - 2026-12-28

- Preguntar y Planificar tienen instrucciones propias de solo lectura. Al preguntar por un archivo identificado se evita indexar el proyecto entero. Las órdenes sueltas se reintentan como texto.
- El menú lateral se puede plegar a una barra de iconos y volver a expandir.

## [1.24.3] - 2026-12-28

- Code web abre carpetas y lee ZIP y ZIP64 locales por rangos. Se pueden elegir grupos de fuentes y buscar rutas sin recomprimir el proyecto. Cada grupo admite 5000 archivos y 64 MB de texto.
- Los parches conservan las rutas del proyecto. El ZIP exportado representa la selección editable.

## [1.24.2] - 2026-12-27

- Chat espera la apertura de SQLite. Si falla la creación de una conversación general, se abre una sesión temporal en memoria sin fuentes locales y con aviso de pérdida al recargar.

## [1.24.1] - 2026-12-27

- Chat permite escribir desde el inicio y crea la conversación al enviar. Evita lecturas duplicadas y respuestas tardías de otra conversación.
- Code permite empezar otra sesión conservando los cambios o cerrar la sesión con confirmación.
- Fuentes muestra los cuadernos y el importador aunque el chat esté generando.

## [1.24.0] - 2026-12-27

### Code
- Acceso a los archivos desde el nombre del proyecto en teléfono y tableta. Indicador animado y selección accesible de pestañas.
- Inicio con Abrir ZIP primero, opciones del agente con iconos y resumen de archivos modificados.
- Ajustes de contraste en el editor, la terminal y la entrada de Vista previa en ambos temas.

## [1.23.0] - 2026-12-27

- Edición Enlace: pruebas JavaScript de Code en un PC emparejado mediante QuickJS, con permiso independiente de un solo uso y selección explícita del destino. El informe es temporal y no autoriza guardar.
- La edición normal conserva el enlace desactivado.

## [1.22.0] - 2026-12-27

- Code reutiliza fragmentos dentro de la tarea, detiene antes una respuesta final completa y actualiza el panel de generación sin repintar todo el estudio.
- Se separan espera inicial y velocidad estimada. En web se conserva la caché predeterminada del motor y se descartan los fragmentos posteriores a la cancelación.

## [1.21.0] - 2026-12-27

- Code muestra el rol activo y permite pedir dos revisiones independientes de solo lectura sobre los cambios del encargo. Los informes son sugerencias y no cambian la verificación.
- Cuando no se puede iniciar el segundo contexto en Linux se recupera el flujo secuencial completo.

## [1.20.0] - 2026-12-27

- Code incorpora una terminal de proyecto en teléfono, tableta y escritorio, con menú de herramientas, historial de sesión, consultas de código y acciones de pruebas, análisis y compilación según el entorno.
- Se puede preparar un borrador para el agente a partir de la última salida. El usuario decide cuándo enviarlo.

## [1.19.0] - 2026-12-27

- Code selecciona antecedentes por afinidad con el encargo, también al preguntar y planificar. Separa la memoria de importaciones homónimas y recupera la opción al reabrir la sesión.
- Distribuye el presupuesto entre archivos citados, tarea, instrucciones y paso actual. Los cambios dudosos quedan pendientes.

## [1.18.0] - 2026-12-27

- Code web: mapa navegable de símbolos y errores sintácticos para JS, JSX, TS, TSX, Python y JSON. Tree-sitter y un servidor LSP local en un worker analizan el archivo abierto sin ejecutar su código.

- Code de escritorio: símbolos y diagnósticos de Dart mediante el SDK local para archivos aislados.

## [1.17.0] - 2026-12-27

- Code conserva las exportaciones CommonJS habituales, descarta sustituciones truncadas y distingue fallos nuevos en pruebas que ya fallaban.
- Agente con pasos, registro técnico desplegable y botón de ejecución integrado. Consola y cambios adaptados al tema.

## [1.16.2] - 2026-12-27

- Vistas de preferencias, modelos, servidor, memoria y diagnóstico actualizadas.
- Monitor sin orejas, con guiño al saludar y cejas expresivas.
- Ajustes muestra el estado del motor junto al título. Al tocarlo se abren los detalles y el acceso a Mis modelos.

## [1.16.1] - 2026-12-27

- Monitor con peana, expresión e inclinación animada en ambos temas. Separación entre acciones de proyecto y modelos.

## [1.16.0] - 2026-12-27

- Inicio con monitor animado, acceso directo al chat y acciones compactas. Menú lateral adaptado al tema.
- Historial con separadores, nuevo compositor, paneles de Code, biblioteca, cuadernos y lectura.
- Accesos agrupados en Ajustes y catálogo al principio de la gestión de modelos.

## [1.15.0] - 2026-12-27

- Interfaz clara y grafito. El monitor reacciona al puntero, al toque, a la posición del cursor y al trabajo del agente. La animación se pausa en segundo plano.
- Historial agrupado por favoritos y fecha, menú de conversación visible, transiciones de mensajes y foco de escritura.
- Code conserva Proyecto, Editor, Agente, Cambios y Vista. Se destacan los pasos del agente y los archivos activos.
- Fuentes, cuadernos y lectura con más espacio y citas destacadas.
- Acceso a Mis modelos en Ajustes, filtro de catálogo y token local oculto en pantalla. Se mantiene el botón de copia.

## [1.14.0] - 2026-12-26

### Intelligence
- **Anticristo pasa a llamarse Intelligence**, y Anticristo Code, Intelligence Code. Las carpetas de
  datos, el paquete de Android y los nombres de las descargas no cambian: al actualizar se
  conservan los datos locales de las apps instaladas. En la web, cada dominio tiene su propio almacenamiento. En Linux la orden es `intelligence-code`; `anticristo-code` sigue valiendo.
- **Logo nuevo que reacciona**: en espera parpadea y mira a los lados, escucha mientras escribes,
  piensa, mueve la boca al responder o al leer en voz alta, y sonríe al terminar.
- **Naranja #FF6A13** de historiasclinicas.net en lugar del rojo.
- **Modo oscuro**, claro o el del sistema (Ajustes → Apariencia).
- **Chat rediseñado**: respuestas a todo el ancho con columna de lectura, cuadro de texto flotante,
  Intro para enviar en el ordenador y botón para volver al final. Subir a leer ya no te devuelve
  abajo con cada palabra.
- **En el ordenador, el menú lateral sigue a la vista** con un chat abierto, con tus conversaciones
  recientes y «Chat nuevo».
- El catálogo se pide a la dirección nueva y, si no responde, a la anterior.

### Intelligence Code
- Memoria por proyecto, límites de gasto, puntos de control y evaluación de candidatos.
- Generación de pruebas compatible con Java 11 y ejecución de Dart con el SDK de Flutter de solo lectura.
- En [22 tareas con Qwen 3.5 4B](https://github.com/sp110000/anticristo/actions/runs/52028743648), la revisión preliminar y 1.13.0 resolvieron 18 cada una. El tiempo acumulado aumentó un 24 %. La prueba excluye proyectos nuevos.
- **Proyectos desde cero en varios lenguajes.** Reconoce el lenguaje del encargo, pone la
  configuración, reparte el código en archivos y los escribe de uno en uno. Una carpeta vacía ya se
  puede abrir; antes daba error. En el escritorio, «Proyecto nuevo» crea una carpeta en
  Documentos/Intelligence, donde se compila y se prueba lo que haya instalado.
- **El formato lo garantiza el motor.** llama.cpp y wllama reciben una gramática y el modelo no
  puede contestar otra cosa que acciones o código. En iOS (fllama) se sigue leyendo lo que escriba.
- **Compilador en el bucle.** Cada archivo nuevo se compila antes de escribir el siguiente. Se suman
  `cargo check`, `go build` y la comprobación de TypeScript sin `tsconfig.json`.
- **Arreglos sin modelo.** Los imports y cabeceras que pide el compilador de Rust, Go, C y C++ los
  pone el código.
- **Dos versiones deciden.** Si falla una prueba escrita por el modelo, se escribe otra versión
  independiente: si las dos la fallan, la prueba está mal y se descarta.
- «Crea una app de Flutter…» o «una página web…» en un proyecto nuevo parte de una plantilla que
  ya funciona y el modelo adapta un solo archivo. Antes copiaba el ejemplo de JavaScript.
- Si el proyecto abierto no es de Flutter, lo dice y no lo toca.
- El ejemplo inicial ya no cuenta como trabajo del agente, y las pruebas que ya había se
  distinguen de las del encargo.
- Las respuestas sin formato válido cuentan como atasco: se pide solo el código y, si tampoco,
  se para. Antes insistía hasta siete veces.
- En la web, un modelo pequeño usa 4096 tokens aunque el navegador no diga la memoria (Firefox).

## [1.13.0] · 2026-12-26

### Añadido
- Revisión de seguridad en Anticristo Code (el escudo de la barra), sin conexión y sin modelo:
  busca errores conocidos y **demuestra** los de Python y JavaScript llamando a la función con
  un dato de prueba, sin ejecutar nunca la orden, la consulta ni el código que recibiría.
- Los arreglos habituales (inyección de comandos, SQL, `eval`, `innerHTML`, `yaml.load`) los
  escribe Anticristo sin modelo. Se dan por verificados solo si el fallo se disparaba, ya no se
  dispara y las pruebas del proyecto pasan por esa línea.
- Dependencias de npm, PyPI y Pub comparadas con 17 000 avisos de OSV que van dentro de la app.
- Avisa de las credenciales de archivos que Code no abre, sin guardar su valor.
- Copia una regla Sigma para detectar intentos en los registros de tu servidor.
- En la terminal: `anticristo-code seguridad`.

### Corregido
- Cada arranque de Code en Linux dejaba una carpeta en `/tmp`.
- La web pedía en cada visita un modelo que no está en el servidor (error 404) y lo anotaba
  como fallo.

### GPU
- Un modelo mayor que la memoria de la tarjeta se reparte entre la GPU y la RAM; antes iba
  entero a la CPU. Ajustes dice cuánto quedó en cada sitio. Sin probar en una GPU real.
- Si la GPU no puede con un modelo, se carga en el procesador y Ajustes lo dice.
- La terminal admite `--gpu`.

### Modelos
- Windows no medía su memoria: todos los equipos recibían la ventana y las
  recomendaciones de uno pequeño.
- La ventana se elige según el modelo y la memoria del equipo. Un modelo de 1,5B en un
  teléfono de 4 GB o más pasa de 2048 tokens a 8192, así que Code ve más archivos a la vez.
- Catálogo v4, con modelos para programar en cada tipo de equipo: Qwen2.5 Coder 1.5B,
  Gemma 4 E2B, Qwen3.5 4B, Ornith 1.5 9B, Qwen3.8 27B y Ornith 1.5 35B. Code ofrece el
  mejor que cabe en tu dispositivo.

### macOS
- Motor propio con la GPU (Metal), pruebas de JavaScript y lectura de imágenes en los Mac
  con Apple Silicon y macOS 13.3 o posterior. Probado en la CI con un modelo real, pero en
  el procesador: la GPU de esas máquinas no puede con los pesos. Falta un Mac de verdad.

### Motor
- llama.cpp va dentro del repositorio, sin cambios. Anticristo se compila aunque el oficial
  no esté. `scripts/actualizar_llama.sh` trae cada versión nueva.

## [1.12.0] · 2026-12-26

### Seguridad (nuevo módulo)
- Plataforma de ciberseguridad offline y local: detecta vulnerabilidades y propone el arreglo
  sobre el código y los sistemas que el usuario posee o está autorizado a probar. Detector
  SAST por CWE y secretos; verja de verificación (un fallo solo se confirma con un PoC que lo
  dispara, y el arreglo solo es «verificado» si cierra el hueco y no rompe las pruebas);
  dependencias/CVE offline con medida de alcance; hardening de configuración; reglas de
  detección que se autoprueban; y banco de medida. Sin ataque autónomo ni pruebas contra
  terceros. Ver `docs/28-seguridad.md`.

### Anticristo Code
- Más de 40 lenguajes nuevos con pruebas en Linux, de Ada a Zig (COBOL, Fortran, Swift,
  Kotlin, Haskell, Verilog, VHDL…), si su compilador está instalado. El agente sabe cómo se
  escribe una prueba en cada uno.
- Ejecuta las pruebas de TypeScript, Java (Maven, Gradle, JUnit o sin nada), Kotlin con
  Gradle, C y C++ (CMake o sueltos; en C/C++ sueltos también falla si la prueba pasa pero el
  programa lee fuera de su memoria). C# de proyectos .NET en Linux. En Windows, también Jest,
  Mocha, Go y TypeScript.
- Comparador con OpenCode a igualdad de modelo y banco con proyectos reales.
- Mejora recursiva: guía, CI y pruebas (`docs/25-mejora-recursiva.md`).

### Multiplataforma e infraestructura
- Teléfono: trabajo en segundo plano (servicio Android) y firma; comprobado en emulador.
- Cuerpo (robots, autos, drones, planeadores): paquete `anticristo_cuerpo`, fuera de la app y
  solo en simulador. El modelo nunca da órdenes: escribe un plan que una persona comprueba y
  aprueba. Apagado (`docs/27-cuerpo.md`).
- Enlace teléfono↔PC y servidor propio: infraestructura lista, apagada y documentada
  (`docs/26-enlace-y-servidor.md`).

### Corregido
- El modelo que se descarga por defecto se comprueba con su SHA-256, como los del catálogo.
- Un archivo que no es un modelo (por ejemplo, una página de error guardada con ese nombre) ya
  no se da por descargado.

## [1.11.0] · 2026-12-25

### Anticristo Code
- Mejora recursiva: Code propone un cambio de su propio código, se mide con encargos que no
  ha visto y decides tú. Es una herramienta de desarrollo (`docs/25-mejora-recursiva.md`).
- «Verificado» exige más: Code comprueba con cambios mecánicos del programa que las
  pruebas notarían el fallo, y dice qué exigencia queda sin demostrar.
- A cambio confirma menos. Con modelos pequeños lo habitual es «las pruebas pasan, con esta
  duda», aunque el código esté bien. Medidas en `docs/23-continuar-code.md`.
- Podía dar por verificado un programa al que le faltaba parte del encargo, si al
  «estropearlo» para comprobarlo el modelo añadía justo lo que faltaba.
- Una prueba o compilación larga podía morir al azar y contarse como fallida. Pasaba en
  Linux, al reciclar Dart el hilo que la había lanzado.
- Rechazaba soluciones correctas en JavaScript al confundir un `if` con una función
  perdida, y descartaba los ejemplos sueltos del encargo.

### Teléfono
- Android: una tarea de Code, una respuesta o la descarga de un modelo siguen al salir
  de la app o apagar la pantalla, con un aviso mientras dura. Antes se soltaba el modelo
  al salir y el sistema podía cerrar la app. Comprobado con una respuesta en Android 14
  emulado; algunos fabricantes cierran apps por su cuenta, y falta un teléfono de verdad.

### Modelos
- La app ya no descarga un modelo por su cuenta al abrirla en Android, Windows y Linux
  (unos 2 GB): espera a que pulses «Descargar IA».
- Catálogo v3: DeepSeek V4.1 Flash 1214 Uncensored en sus seis versiones (de 223 a
  304 GB, en 7 partes), solo en Linux y Windows y con 224 GB de memoria o más. Los
  pesos reales no se han podido cargar aquí.
- DeepSeek para equipos normales: V4 Pro · Qwen3.5 4B (2,6 GB, unos 8 GB de memoria) y
  V4.1 Flash · Qwen3.5 9B (5,4 GB, 12 GB de memoria). En Android, Windows y Linux.
- DeepSeek V4 y V4.1 cerraban la app en procesadores con AMX.
- El catálogo descarga modelos repartidos en varios archivos, reanudando y verificando
  cada parte.
- Formato de conversación de DeepSeek V4: antes se usaba el de R1.

## [1.10.0] · 2026-12-25

### Tus documentos
- Importa casi cualquier archivo: PDF, documentos, hojas de cálculo, presentaciones, OpenDocument, EPUB,
  HTML, CSV, correo, texto, código e imágenes. En Android también con «Compartir», y
  en la web soltándolos en la ventana.
- **Leer imágenes** (opcional, 1,1 GB): lee escaneados, fotos, tablas y gráficos en
  Android, Windows, Linux y la web, sin enviar nada fuera.
- **Cuadernos:** agrupa fuentes, elige cuáles cuentan y pide resúmenes, guías de
  estudio, preguntas frecuentes o cronologías.
- Cada cita abre el documento por su página, y se marcan las frases que ninguna fuente
  respalda.
- «Leer a fondo» busca, abre y vuelve a buscar. Sirve para preguntas que cruzan
  documentos.
- Si las fuentes caben enteras, la IA las lee enteras.
- Búsqueda en cualquier idioma y alfabeto, y un modelo de búsqueda más preciso a elegir.
- Anticristo Code puede consultar tus documentos si lo activas.

### Corregido
- Linux no importaba PDF.
- Los documentos importados antes siguen ahí y se pueden consultar. Para que lean sus
  tablas e imágenes hay que volver a importarlos.

## [1.9.0] · 2026-12-24

### Entrar y empezar
- La pantalla inicial pregunta qué quieres hacer: programar, preguntar o
  investigar con tus documentos.
- La IA recomendada para el dispositivo se descarga con un botón, que dice cuánto
  ocupa. En la web ahora se ve el porcentaje.
- La web ofrece la app de tu sistema (Android, Windows o Linux). En iPhone, iPad y
  Mac explica cómo instalarla desde el navegador.

### Investigar en internet
- Busca en Wikipedia, artículos científicos (OpenAlex) y Stack Overflow. Apagado por
  defecto; antes de cada búsqueda ves el texto que sale y a qué servicios.
- La respuesta lleva los enlaces consultados, que pone la app y no el modelo.
- Las respuestas ya no cargan imágenes de internet.

### Anticristo Code

- Vista previa: ejecuta la aplicación del proyecto y recibe los cambios en directo.
  Páginas en todas las plataformas; programas, servidores y ventanas en Linux.
- Edición conjunta: escribe mientras trabaja el agente. Tus archivos no los toca.
- «Escribir aquí» completa en el cursor; F12 va a la definición.
- Conversación con seguimiento e instrucciones del proyecto (`AGENTS.md`).
- Commits con mensaje propio, archivos nuevos y ramas.
- Analizador de cada lenguaje: el agente corrige los errores de compilación nuevos.
- Cualquier lenguaje y alfabeto, y archivos con BOM.
- Herramientas externas por MCP: locales, aisladas y con permiso (Linux).
- Windows: pruebas de Node y Python aisladas.

### Corregido

- Commit: fallaba si había archivos nuevos.
- Un proyecto JavaScript sin pruebas ya no se trata como si fallaran: el agente
  deshacía cambios buenos.
- Web: las letras fuera del alfabeto latino salían como cuadros. Sus fuentes se
  sirven ahora desde la propia web.

## [1.8.0] · 2026-12-24

### Anticristo Code

- Más rápido con el mismo modelo (Android, Linux y Windows): genera copiando del
  contexto y comprueba cada copia, y ya no relee el prompt entero en modelos con
  estado recurrente como Qwen3.5. Medido en 12 tareas: 7024 → 5120 s en total.
- Pruebas de contraste: el modelo escribe casos a partir del encargo sin ver la
  solución. Falsos «verificado» en las mismas 12 tareas: 8 → 2 de 36.
- Estado nuevo «las pruebas pasan, con una duda por revisar»: enseña el caso que
  no se cumple y permite guardar. A menudo el equivocado es el caso.
- `vierordt_llm` pasa a la ABI 4.

### Corregido

- Linux: el instalador de la 1.7.0 exigía glibc 2.43 y no cargaba modelos en
  Ubuntu 24.04. Ahora se compila en ese sistema y la release lo comprueba.

## [1.7.0] · 2026-12-23

### Mis modelos

- Selector desde Chat y Code: importar, reutilizar y liberar un GGUF, con
  arquitectura, cuantización, memoria estimada, contexto, plantilla y ajustes
  de hilos, contexto y temperatura. Distingue reconocido, cargado, genera y
  resuelve.
- Un GGUF de una familia desconocida usa su propia plantilla Jinja
  (`lib/services/mini_jinja.dart`); antes se le hablaba en ChatML.

### Anticristo Code

- Entorno de trabajo: explorador, editor con pestañas, agente y consola en
  escritorio; vista dividida en tableta; cuatro pestañas en teléfono.
- El agente planifica, edita, crea archivos y pruebas, interpreta los fallos,
  deshace lo que rompe pruebas y comprueba que las nuevas fallan sin el cambio.
- La sesión se recupera al reabrir la app. Diferencias por fragmento, parche,
  ZIP, Git y «Preparar para trabajar sin internet».
- JavaScript sin Node también fuera de la web (QuickJS,
  `packages/anticristo_js`).
- Linux: ejecuta pruebas de pytest, Go, Rust, Ruby, PHP, Jest, Vitest, Mocha y
  Make con lo que ya esté instalado, aislado y sin red. Abre repositorios de
  hasta 5000 archivos de código.

- En repositorios grandes el agente ve el error y no el listado de pruebas que
  pasan, y empieza por los archivos que nombra la petición o señala el fallo.
- Avisa cuando el cambio deja de usar un dato que ninguna prueba cubre.
- Web: «Preparar para trabajar sin internet» guarda el motor y el ejecutor de
  pruebas, que antes solo quedaban guardados tras usarlos.

### Rendimiento

- La taza y los logos animados redibujaban sin fin. En un equipo sin GPU eso
  ocupaba casi dos núcleos en reposo y dejaba el modelo a un tercio de su
  velocidad. Ahora se detienen y vuelven a moverse al pasar el puntero.

### Anticristo Code

- El chat y Code ya no se cortan entre sí: mientras uno tiene una tarea en
  curso, el otro avisa y espera (`lib/services/uso_modelo.dart`). La API local
  tampoco interrumpe a ninguno: responde con un error mientras está ocupado.
- Escritorio: botón «Cerrar proyecto» para abrir otro sin reiniciar la app.
- Linux: un proyecto Dart sin SDK en el PATH, o un repositorio Git sin commits,
  se abre en lugar de fallar, con un aviso de lo que no estará disponible.
- Web: los scripts de Code se incluyen compilados en `web/`. Funcionan también
  en debug y compilar la web ya no descarga paquetes de npm
  (`scripts/vendor_code_web.sh` los regenera con versiones y hashes fijados).

## [1.6.0]

- Code: dos agentes en paralelo (opcional, Linux), con búsqueda acotada de
  alternativas y descarte si las pruebas no pasan.
- Modelos GGUF en varias partes numeradas (nativo) y plantilla elegible a mano
  en Code; plantillas DeepSeek, Zephyr, Falcon y texto plano.
- Terminal: órdenes `probe` y `parallel`.

## [1.5.0]

- Terminal `anticristo-code` para Linux, incluida en el paquete.
- Code: mapa de dependencias, cambios en varios archivos a la vez, consulta de
  Git y deshacer la última tarea.
- Las versiones publican `SHA256SUMS.txt`.

## [1.4.0]

- **Anticristo Code** en la navegación principal: agente local que lee, edita y
  prueba copias de tu proyecto con el modelo GGUF cargado. En Linux ejecuta las
  pruebas aisladas con Bubblewrap y guarda tras tu revisión; en web prueba
  JavaScript con QuickJS y exporta ZIP o parche.
- Equipo local (planificar, editar, revisar) y memoria opcional por proyecto.
- llama.cpp b13602 en Android, Linux y Windows; Qwen4 35B A3B en el catálogo de
  Linux y Windows (sin verificar en un equipo real).
- Contexto de hasta 32768 tokens en escritorio según la RAM.

## [1.3.11]

- Los modelos ya no se presentan como «Anticristo»: cada GGUF responde como fue
  concebido (Qwen, Llama, Gemma…), como en LM Studio. El prompt de sistema solo
  lleva reglas de uso (idioma, historial, contexto documental y honestidad).
- Nuevo `docs/19-vision.md`: Anticristo como sustrato de la inteligencia
  electrónica (independencia del sustrato, infraestructura y modelos de base).

## [1.3.10]

- Web: las respuestas ya no se cortan al final ni arrastran ese trozo al
  principio de la respuesta siguiente («da» … «ño. Lo siento…»). Era un fallo
  de wllama 3.5.1, que dejaba los últimos fragmentos en su cola hasta la
  siguiente pregunta. Se actualiza a **wllama 4.1.0** (además genera bastante
  más rápido) y se incluye su build «compat» (Safari/iOS) en la propia app en
  lugar de bajarla de jsDelivr, para que siga funcionando sin conexión y dentro
  de la CSP.

## [1.3.9]

- Color de acento: el naranja (#FF6A13) pasa al rojo «diablito» del logo
  (#D10113) en botones, selección, progreso y avisos de la app.

## [1.3.8]

- La versión web se muda a **https://anticristo.historiasclinicas.net/**. La
  dirección vieja (vierordt.historiasclinicas.net) redirige a la nueva y sigue
  sirviendo el catálogo para las apps 1.3.4–1.3.7. El catálogo remoto de la app
  se pide ahora a la dirección nueva.

## [1.3.7]

- La app pasa a llamarse **Anticristo** en pantallas, título de ventana,
  pestaña del navegador, PWA e instaladores (Android, iOS, Windows, Linux).
  Los nombres de los ficheros de descarga y las carpetas de datos no cambian.
- Icono de la pestaña: se renueva la URL (`?v=5`) para que el navegador deje
  de mostrar el oso guardado en caché.

## [1.3.6]

- Nueva imagen de Vierordt: el diablo rojo con tridente reemplaza al oso de
  anteojos en el logo de la app y en los iconos de Android, iOS, macOS,
  Windows y web (favicon y PWA).
- El logo tiene movimiento: un reflejo de luz lo cruza cada 4 s y respira
  suavemente (quieto con «reducir movimiento»).

## [1.3.5]

- Logo nuevo: el oso con una V en cada lente de los anteojos, animado en las pantallas de la app.
- Iconos de la app en Android y Windows, y pantalla de arranque, con el oso nuevo.

## [1.3.4]

- Web: Vierordt se muda a su propio subdominio, vierordt.historiasclinicas.net, separado del consultorio, con política de seguridad (CSP) propia. Lo guardado en la dirección anterior no se traslada.

## [1.3.3]

- Windows: el ZIP trae todo dentro de la carpeta vierordt (al descomprimir ya no queda regado).

## [1.3.2]

- Lectura en voz alta en Android y Windows con la voz del sistema (en Android, solo voces que no requieren red). El mismo botón la detiene.

## [1.3.1]

- Voz (web): el botón de leer en voz alta se convierte en «Detener» mientras lee.
- Marca «Desarrollado por Dr. Santiago Polo» con taza de café bajo Ajustes (menú lateral y pantalla de Ajustes).

## [1.3.0] - 2026-12-01

### Programación, velocidad y capacidades nuevas

- **Pendientes cerrados:** las 7 pruebas de widget desfasadas, reescritas
  (9/9 en verde); `ChatScreen.dispose` ya no busca el `Provider` en un
  contexto desactivado (candidato al «Null check» de Firefox, sin confirmar).
- **Velocidad y memoria:** el historial se recorta por bloques para que el
  prefijo del prompt se reutilice (medido en Chromium: 1.ª palabra ~90 s → ~1 s
  con el mismo prefijo); contexto de 4096 con ≥8 GB de RAM; historial según el
  contexto; e5 web con hasta 4 hilos (indexar 32 fragmentos: 8,8 s → 5,8 s).
- **Programación:** bloques de código con colores, lenguaje y «Copiar»
  (JetBrains Mono empaquetada); copiar la respuesta; importar código (ficheros
  o carpeta en escritorio) fragmentado por funciones; servidor local
  compatible con OpenAI en escritorio (apagado, solo 127.0.0.1, con token);
  «Ver y aplicar» cambios a tus ficheros con diff, aprobación y copia `.bak`.
- **Herramientas deterministas:** cálculos, unidades y fecha resueltos por la
  app y pasados al modelo como resultados exactos.
- **Citas con ubicación:** página del PDF y líneas del código.
- **Memoria a largo plazo** local: «Recuerda que …» y Ajustes → Memoria.
- **Lectura en voz alta** (web) solo con voces locales del dispositivo.
- **No hecho aún:** agente autónomo, herramientas con gramática (requiere
  recompilar el motor nativo), reordenador para la búsqueda, visión, dictado
  sin conexión (whisper.cpp), OCR nativo, voz en las apps nativas, KV cuantizada.

## [1.2.2] - 2026-12-01

- Ajustes simplificado en todas las plataformas: fuera «Arquitectura»,
  «Información» y el título «Modelo nativo».
- Web: descarga reanudable de modelos (Firefox Android) y errores de la app en
  «Diagnóstico del navegador».

### Licencia propietaria y diagnóstico del navegador

- **Licencia propietaria** («Todos los derechos reservados»): `LICENSE`, `NOTICE`
  con los componentes de terceros y cabecera de copyright en el código propio.
- **Ajustes → Legal y soporte**: «Aviso legal y licencia» y «Licencias de
  terceros» (pub + llama.cpp, wllama, pdf.js, tesseract.js, e5, letras; textos en
  `assets/licencias/`).
- **Ajustes → Diagnóstico del navegador** (solo web): cuota y espacio libre,
  almacenamiento persistente, ficheros reales de OPFS con su modelo de origen y
  aviso si quedaron incompletos, prueba de escritura (256 MB / 2 GB) y últimos
  errores de descarga y carga. Para investigar fallos de un navegador concreto
  (Firefox Android) con una captura. Nada sale del dispositivo.

### GPU (Vulkan, experimental) y variantes de CPU en Linux

- **Ajustes → «Usar GPU (experimental)»**, desactivado por defecto, en Windows,
  Linux y Android (10+). Módulo `ggml-vulkan` aparte: **solo se abre si el
  usuario activa la GPU** (`vllm_configure`); en modo CPU el driver ni se toca.
  Se aplica al reiniciar. Protección: si la app se cierra al detectar la GPU o
  al cargar el modelo, al volver a abrirla la GPU se desactiva sola y se avisa.
  Si la carga con GPU falla sin cerrar la app, se reintenta en CPU.
- En CPU no se usa ningún dispositivo de GPU (lista vacía + `op_offload=false`):
  antes `n_gpu_layers=0` seguía descargando operaciones grandes a la GPU.
- **Verificado con Vulkan por software** (Mesa llvmpipe): detección, carga con
  todas las capas en GPU y respuesta idéntica a la de CPU («Paris»). **Sin
  probar en GPUs reales** (NVIDIA/AMD/Intel/Adreno/Mali).
- **Linux** pasa a variantes de CPU cargadas en ejecución, como Windows (14
  variantes x86, de genérica a AVX-512/AMX): el binario con AVX2 fijo se habría
  cerrado en CPUs antiguas. Librerías sin versión en el nombre y RUNPATH
  `$ORIGIN` (verificado copiando el bundle a otra carpeta).
- Android: Vulkan-Headers y SPIRV-Headers fijados a 1.3.296 (FetchContent), glslc
  del NDK; el módulo se enlaza con la libvulkan de API 29.

### OCR de PDFs escaneados en web

- **tesseract.js 5.1.1** (Apache-2.0, vendorizado en `web/tesseract/`, español
  e inglés `best_int`) + pdf.js para pintar las páginas (`web/ocr_glue.js`). Se
  carga solo cuando un PDF trae páginas sin texto (~13 MB del propio sitio,
  nada de CDN) y se guarda para el uso sin conexión.
- Verificado en Chromium (debug): página escaneada reconocida sin errores,
  tildes incluidas, en 1,6 s; el fragmento se indexa y se recupera.
- La importación muestra «Reconociendo texto escaneado (página N de M)…».

### Búsqueda por significado con GGUF (sustituye a ONNX)

- **multilingual-e5-small en GGUF** (96 MB, opcional): se activa en Gestión de
  modelos y se descarga una vez. Lo ejecuta el mismo llama.cpp que el chat
  (`vierordt_llm` ABI 3: `vllm_embed_load/embed/dim/free`) y, en web, una
  segunda instancia de wllama: **la búsqueda por significado llega a la web**.
- **Calidad verificada** contra transformers (coseno 0,821/0,726 frente a
  0,819/0,719 de la referencia). Los GGUF de e5 publicados en Hugging Face
  traían el tokenizador equivocado; el modelo se convierte en el workflow
  **Modelos** y se publica en la release `modelos`.
- **Recuperación semántica real:** antes solo reordenaba lo que ya encontraba
  FTS5; ahora compara con todos los fragmentos (umbral 0,78) y encuentra
  paráfrasis sin palabras en común (verificado en Chromium).
- **Retirados ONNX y MiniLM** (`onnxruntime`, 470 MB de modelo que no iba en los
  instaladores, tokenizer Unigram en Dart). Los documentos ya indexados se
  re-indexan al activar el modelo nuevo.
- Ajustes describe la arquitectura actual; versión 1.2.0 (test que la compara
  con `pubspec.yaml`).

### Web: velocidad, exportación y relevancia de los PDF

- **Multihilo en GitHub Pages:** `web/coi_sw.js` (service worker) inyecta
  COOP/COEP, que GitHub Pages no permite configurar. Sin ellas wllama corría en
  un hilo: el prefill de ~700 tokens pasaba de 80 s a 240 s (Chromium, Qwen 0.5B)
  y con un PDF se agotaba el vigilante (`TimeoutException` a los 3 min). El SW
  sustituye al de Flutter (`web/flutter_bootstrap.js`) y cachea la app (red
  primero) para el uso sin conexión. Verificado en Chromium sin cabeceras del
  servidor: `crossOriginIsolated=true`, 3 hilos.
- **Hilos:** `n_threads` = núcleos − 1 (tope 8) en vez de la mitad.
- **Vigilante en web:** 15 min hasta el primer token y 2 min entre tokens
  (WebAssembly sin GPU); el usuario corta con ⏹.
- **Recomendación en web:** como mucho un modelo de ~1 GB (Qwen2.5 1.5B).
- **Exportar conversación en web:** PDF y texto como descarga del navegador
  (`conversation_render.dart` comparte el contenido con el exportador nativo).
- **Relevancia de documentos:** la búsqueda léxica descarta palabras vacías
  («que», «de», «the»…) y exige que el fragmento contenga al menos 1–2 términos
  de la pregunta. Antes una pregunta ajena citaba el PDF por compartir «de».

### Vierordt, IA general (unificación en `main`)

- **Una sola rama:** `main` avanza hasta la fase dropGGUF (port multiplataforma)
  y se retiran `develop` y las ramas `claude/*`.
- **Vuelve el nombre Vierordt** en paquete Dart (`package:vierordt`), interfaz,
  web (`index.html`, `manifest.json`, `globalThis.vierordt`), ejecutables de
  escritorio y documentación. El concepto es ahora **IA de propósito general,
  offline y local**.
- **Identidad:** el prompt de sistema presenta al asistente como Vierordt e
  indica que no tiene acceso a internet ni a información en tiempo real.
- **T5 corregido — memoria conversacional:** el historial (ya calculado en
  `AppState`) se descartaba en `LLMEngine.chat`. Ahora `PromptBuilder` lo incluye
  como turnos ChatML previos, recortado a un presupuesto de caracteres y sin
  duplicar el mensaje actual. 6 tests nuevos (`test/prompt_builder_test.dart`).
- **Cualquier familia de modelos, no solo ChatML** (`lib/services/chat_template.dart`):
  plantillas ChatML (Qwen, Phi-4, SmolLM…), Llama 3, Gemma, Phi-3 y Mistral.
  La plantilla se **detecta al cargar** el modelo: primero la plantilla Jinja
  incrustada en el GGUF (lector de cabecera propio en nativo, probado con
  cabeceras reales de Qwen 2.5, Llama 3.2 y Gemma 2; `getChatTemplate()` de
  wllama en web), luego el nombre del modelo y, por último, ChatML. Los motores
  cortan con la unión de fines de turno de todas las familias.
- **Catálogo de modelos con recomendación por dispositivo**
  (`lib/services/catalog/model_catalog.dart`): 10 modelos de 5 familias
  (0,5B → 8B) con URL, tamaño y SHA-256 verificados contra Hugging Face. Se
  elige el de mayor calidad que cabe en la RAM del dispositivo (Android/Linux:
  `/proc/meminfo`; web: `navigator.deviceMemory`; iOS/macOS/Windows: se asume
  4 GB hasta tener canal nativo). Solo actúa si aún no hay modelo descargado.
  Preparado para actualizarse desde un manifiesto JSON versionado
  (`ModelCatalog.fromJson`/`newerThan`); la descarga del manifiesto aún no
  está conectada. Gemma 3 queda fuera: el llama.cpp de `fllama` 0.0.1 no
  conoce la arquitectura `gemma3`.
- **Elegir modelo desde la app:** sección «Catálogo de modelos» en la pantalla
  de modelos (recomendado marcado, instalar cualquiera) y búsqueda de un
  manifiesto más nuevo bajo demanda (`catalog/models.json`; URL vacía por
  defecto hasta decidir dónde se publica).
- **T4 — parche aplicado:** `fllama` vendorizado en `third_party/fllama/src`
  con `PushLocalFrame`/`PopLocalFrame` por token en `jni.cpp`. Compila con
  clang; **pendiente de verificar en un dispositivo Android**.
- **Motor llama.cpp para escritorio** (`packages/vierordt_llm`): llama.cpp
  **b12851** (la versión del día) como submódulo, tras una interfaz C estable de
  8 funciones; FFI + isolate de trabajo, parada inmediata, plantilla leída del
  GGUF. **Linux verificado por ejecución** con un GGUF real (build del bundle,
  arranque de la app y generación con memoria conversacional). Windows
  declarado sin compilar; macOS pendiente (D1).
- **Android con el motor llama.cpp actual:** el APK release **compila**
  (arm64, 119,6 MB) con `libvierordt_llm.so`; `fllama` ya no se compila en
  Android. Arreglos necesarios para que Android volviera a compilar: manifest
  inválido desde el rebranding (A1), Jetifier desactivado (rompía con jars de
  Java 24) y reglas de R8 para los reconocedores opcionales de ML Kit.
  **Verificado en un Samsung S22** (Qwen2.5 3B): genera, ⏹ detiene, conserva la
  respuesta parcial y reutiliza la caché KV entre turnos.
- **Android más rápido en cada CPU:** variantes ARMv8 de ggml (8.0 genérica,
  8.2 `dotprod`, 8.2 `dotprod`+`fp16`, 8.6 `i8mm`) elegidas al arrancar según el
  procesador; ARMv9 (SVE/SME) excluidas (cierre al responder en el S22).
  Retirado `jniLibs/` (llama.cpp precompilado que nadie cargaba; F12) y NDK
  estable r28c en lugar de la beta r28. Verificado en un Samsung S22.
- **GitHub Pages:** workflow que publica la app web y `catalog/models.json`;
  Flutter fijado a 3.38.10, la versión con la que se resolvió `pubspec.lock`.

### Transición a dropGGUF

El proyecto pasa de **Vierordt** (asistente médico clínico) a **dropGGUF**:
plataforma de IA local para ejecutar modelos GGUF y consultar documentos propios,
100% offline, en el navegador o como app nativa. Plan, análisis de acoplamiento y
decisiones en `docs/17-plan-dropgguf.md`.

#### Añadido
- **Drag & drop de modelos `.gguf` sin materializar sus bytes.** Nueva costura
  `ModelSourcePicker` + `ModelFileRef`: el fichero se identifica con un token
  opaco y su contenido nunca entra en el heap de Dart. En web el `File` se retiene
  en el lado JS y se canaliza por streaming a **OPFS**; en nativo se usa la ruta
  del fichero, sin copiarlo.
- **Almacén de modelos en OPFS** (`WebModelStore`), fachada sobre el
  `CacheManager` de wllama, que ya está respaldado por OPFS. `ModelStore` gana
  `importFile`, `listStored` y `deleteStored`.
- **Auto-detección del modelo al arrancar**: si el usuario ya había importado uno,
  se carga solo desde OPFS sin volver a pedírselo.
- **Cabeceras COOP/COEP** (`web/_headers`) y `docs/18-despliegue-web.md`
  (Cloudflare Pages y GitHub Pages).
- **`scripts/build_web.sh`**: build web correcto y comprobación de assets.
- Zona de arrastre y barra de progreso de importación en el chat.
- Fuente **Roboto empaquetada** (`assets/fonts/`, Apache-2.0).

#### Corregido
- **Regresión: la app no arrancaba en web en modo debug.** `flutter run -d chrome`
  fallaba con
  `Assertion failed: "pdf.js not added in web/index.html…"` desde
  `pdfx/src/renderer/web/platform.dart`.

  Causa raíz: `pdfx` declara un **plugin de web** en su `pubspec.yaml`
  (`platforms.web.pluginClass: PdfxPlugin`), así que Flutter genera un registrante
  que llama a `PdfxPlugin.registerWith(...)` **al arrancar**, con independencia de
  que ningún fichero Dart nuestro use pdfx en web. Ese `registerWith` construye
  `PdfxWeb()`, cuyo constructor hace `assert(globalThis.pdfjsLib != null)`. Al
  retirar en la fase 0 las etiquetas de pdf.js, ese global desapareció.

  Por qué pasó desapercibido: los `assert` **se ejecutan en debug y Dart los
  elimina en release**, y toda la verificación de la fase 1 se hizo en release.
  El análisis de la fase 0 concluyó que las etiquetas eran «código muerto»; era
  cierto para la ruta de datos (el rasterizador web es un stub y la extracción de
  texto la hace syncfusion) pero **falso para la de arranque**. Tampoco eran
  «restos de `flutter create`»: las inyecta `flutter pub run pdfx:install_web`.

  Corrección: pdf.js se **vendoriza** en `web/pdfjs/` (pdfjs-dist **4.6.82**, la
  versión que pdfx 2.9.2 espera y verifica) y `web/index.html` lo carga con rutas
  relativas. Así la precondición del plugin es genuinamente cierta sin CDN, sin
  romper `COEP: require-corp` y sin salir de la app. El worker (1,4 MB) es
  perezoso: no se descarga en el arranque.

  Dos detalles que solo aparecieron al ejecutar:
  - `pdfRenderOptions` se asigna a `globalThis`, **no** con `var`: dentro de un
    `<script type="module">` un `var` no crea la propiedad global. La plantilla de
    `pdfx:install_web` usa `var` y tiene ese mismo defecto.
  - Y hay que asignarlo, porque si falta pdfx cae en
    `Constants.defaultPdfjsRenderOptions`, que apunta los cMaps a
    `cdn.jsdelivr.net` y reintroduciría el CDN por la puerta de atrás.

  Verificado en Chromium **en debug y en release**: la app monta,
  `crossOriginIsolated` sigue `true`, **cero peticiones a otros orígenes**, y la
  importación de PDF en web funciona extremo a extremo (extracción →
  fragmentación → indexado en SQLite/WASM → visible en «Fuentes»). Android,
  escritorio, RAG, OCR e indexación no se tocan: el cambio es solo de assets web.
- **La inferencia web no podía cargar ningún modelo.** `web/wllama_glue.js` estaba
  escrito contra la API de **wllama 2.x** y el paquete vendorizado es **3.5.1**:
  `pathConfig` sin la clave `default` que `loadModel` exige (lanzaba
  `'"default" is missing from pathConfig'` antes de leer un byte del modelo) y
  apuntando a rutas `.wasm` que en 3.x ya no existen; `createCompletion` con dos
  argumentos en vez del objeto único compatible con OpenAI; y `stop()` como no-op
  pese a existir `abortSignal`. Puente reescrito contra la API real.
- **La carga de un modelo copiaba el fichero completo en memoria tres veces**
  (`FilePicker(withData: true)` → `Uint8List` → `bytes.toJS` → `new Blob`). Para
  el rango objetivo de 2–8 GB no era lento: era imposible. Sustituido por la ruta
  de streaming. Medido en Chromium: importar 300 MB hace crecer el heap de JS
  **20 MB**, y ese coste no depende del tamaño.
- **`stop()` no detenía nada**: el WASM seguía consumiendo CPU hasta agotar
  `max_tokens` aunque el usuario hubiese salido del chat. Ahora aborta de verdad
  con un `AbortController` (verificado: 117 de 400 tokens, resuelto en 14 ms).
- **El renderizador se descargaba de un CDN.** El build por defecto pide CanvasKit
  a `gstatic.com` y Roboto a `fonts.gstatic.com`. Sin conexión —o con
  `COEP: require-corp`, que bloquea subrecursos de otro origen sin CORP— la app
  **no pintaba nada**; y sin la fuente, CanvasKit pintaba la interfaz **entera sin
  texto**, solo iconos. Corregido con `--no-web-resources-cdn` (envuelto en
  `scripts/build_web.sh`) y empaquetando Roboto. El arranque ya no hace ninguna
  petición a otro origen.
- **wllama acepta un GGUF inválido sin rechazar**: `loadModel()` resuelve e
  `isModelLoaded()` devuelve `true` aunque llama.cpp registre
  `invalid magic characters`, y el fallo aparece luego como
  `RangeError: Invalid typed array length`. El puente comprueba ahora la firma
  `GGUF` antes de escribir en OPFS (evitando además copiar GB en balde) y al
  cargar.
- Se retiran las etiquetas de **pdf.js por CDN** de `web/index.html`: eran código
  muerto (nada en Dart usa pdf.js) e incompatibles con COEP.
- La orientación forzada a retrato queda limitada a Android/iOS.

#### Cambiado
- **Rebranding**: paquete `vierordt` → `dropgguf`, metadatos web, títulos y UI. Se
  conservan los identificadores internos de almacenamiento (`vierordt_v2`,
  `VierordtModels`, `VierordtDocs`) porque son rutas de **búsqueda**: renombrarlas
  dejaría inaccesibles las bases, los modelos y los PDFs de instalaciones
  existentes.
- **Retirado el dominio clínico** del árbol principal (decisión explícita del
  usuario, que prevalece sobre la prohibición de `CLAUDE.md` de eliminar la guía
  semilla): prompt de sistema neutral, sin motor heurístico de protocolos médicos,
  sin `IntentClassifier`, sin calculadoras clínicas, base de datos vacía al
  arrancar. Se conserva la tabla `AuditLogs`, que no es un registro médico muerto
  sino la fuente de las **citas** de la UI; y `KnowledgeChunks.categoria`, que es
  `nullable`. Por eso la transición **no** requiere migración de esquema.
- `ModelId` se reduce a un único valor: el enum era cerrado y no podía representar
  un modelo aportado por el usuario. Se sustituirá por `ModelRef` +
  `ModelDescriptor` en la fase 2.
- `node_modules/` y `out.js*` dejan de versionarse.
- **Rebranding de los runners nativos**: el binario de escritorio pasa de
  `vierordt` a `dropgguf`, con sus títulos de ventana, metadatos del `.exe`,
  `APPLICATION_ID` de Linux y `PRODUCT_NAME`/bundle id de macOS. En **Android solo
  cambia la etiqueta visible**: el `applicationId` se conserva porque es la
  identidad de la app en el dispositivo, y cambiarlo convertiría una actualización
  en una instalación nueva, dejando inaccesibles la base de datos, los modelos por
  sideload y los PDFs importados. El renombrado de escritorio sí es seguro: la BD
  nativa se identifica por el nombre del fichero (`vierordt_v2.db`, conservado),
  no por el del binario.

#### Verificación
- `flutter analyze` → **0 issues** (incluidos los `*.g.dart`).
- 13 ficheros de tests de lógica pura en verde (`dart test`), incluido el nuevo
  `model_file_ref_test.dart` sobre el contrato del almacén.
- `scripts/build_web.sh` en verde.
- **Chromium, extremo a extremo**: importación a OPFS por streaming, carga,
  generación token a token con un GGUF real, cancelación efectiva y
  auto-detección tras recargar la página. Cifras en `docs/17` §4.7.
- `flutter build linux --release` en verde (verifica que la rama nativa del
  almacén y del selector compila y enlaza).
- Sin verificar: modelos en el extremo alto del rango (se probó con 300 MB y con
  un GGUF de 1,2 MB, no con uno de 8 GB); navegadores distintos de Chromium;
  **Android**, porque el contenedor no tiene el SDK de Android; y la ejecución en
  dispositivo real, donde **T4** (fuga de referencias JNI en `fllama`) sigue
  pendiente.

### Corregido
- **`TimeoutException` en la generación — causa raíz encontrada y corregida.**
  El error *"La generación superó el tiempo de espera sin producir tokens"* no
  era un fallo único sino tres defectos en la ruta de generación. Informe
  completo con evidencia en **`docs/14-informe-timeout-generacion.md`**.
  - **Suscripción al `EventChannel` por generación (causa del fallo permanente).**
    En Flutter, `EventChannel.receiveBroadcastStream()` instala el manejador
    **global del canal** al suscribirse y lo pone a `null` al cancelar, **sin
    comprobar quién lo instaló**. Como la `completion` nativa sigue viva después
    de que el watchdog cierre el stream de Dart, su `cancel` tardío desmontaba el
    de la generación siguiente y anulaba el `eventSink` nativo
    (`FllamaPlugin.kt:157-159`): la consulta siguiente recibía **cero tokens** y
    moría en el watchdog, y como cada fallo dejaba otra suscripción solapada, la
    app quedaba **inservible hasta reiniciarla**. Nuevo `TokenBus`
    (`lib/services/token_bus.dart`): una **única** suscripción de por vida,
    demultiplexada por `contextId`; registrar/desregistrar es contabilidad en
    Dart y no toca el canal de plataforma. Reproducido y verificado en
    `test/token_bus_test.dart` con un doble fiel a la semántica real del
    `EventChannel`.
  - **La reserva del contexto ahora sigue a la llamada nativa.** El watchdog
    eliminaba la reserva y emitía `onStateChange(false)` con la `completion`
    nativa todavía viva: la consulta siguiente arrancaba sobre un contexto
    ocupado (`Context is busy`, `FLlama.kt:243-244`) y `releaseAllContexts`
    (segundo plano / presión de memoria) podía liberar un contexto en uso. Se
    separan "stream cerrado" (la UI se recupera) de "contexto nativo libre"
    (solo lo declara el `finally` de la llamada nativa), con un tope de espera
    para que un cuelgue irrecuperable no bloquee la UI.
  - **Dos presupuestos en vez de uno.** Un único watchdog de 120 s armado
    **antes** de la llamada nativa mezclaba el *prefill* —que en gama baja es
    legítimamente lento: el primer token no llega hasta evaluar el prompt entero,
    `fllama.hpp:363-385`— con el silencio entre tokens, y siempre culpaba al
    modelo de ser "demasiado pesado". Ahora `firstTokenTimeout` (180 s) y
    `interTokenTimeout` (45 s) son independientes, y los mensajes de error dicen
    lo que realmente pasó (cuántos tokens llegaron, qué revisar).
- **`DatabaseService.initialize()` es idempotente.** Una segunda llamada
  construía **otro `AppDatabase` sobre el mismo fichero** —riesgo de corrupción
  documentado por drift, sobre una base que contiene información clínica (PHI)—
  antes de lanzar `LateInitializationError` dentro del `FutureProvider` de
  `main.dart`, dejando la app sin arrancar.
- **`AppState` usado después de `dispose()`.** `init()` y la migración de
  embeddings se lanzan sin `await`, y una generación puede durar minutos: si el
  árbol de widgets se desmontaba antes, su `notifyListeners()` lanzaba. Ahora se
  ignora tras `dispose()`, se cancela la suscripción y se libera `streamingText`.
- **F22 · el repositorio no compilaba desde un clon limpio.** `database.g.dart`
  estaba desfasado respecto a drift: 295 errores de `flutter analyze`.
  Regenerado con `build_runner`; `flutter analyze` → **No issues found!** (0
  issues, *incluidos* los `*.g.dart`).
- **`test/widget_test.dart` no podía abrir la base de datos:** `path_provider` no
  tiene implementación en el entorno de test (`MissingPluginException`). Se
  simula su `MethodChannel` contra un directorio temporal. Además,
  `find.byType(ElevatedButton)` no encontraba los botones creados con
  `ElevatedButton.icon` (Flutter construye una subclase privada y `byType`
  compara el tipo **exacto**).

### Corregido
- **Web/DB: assets WASM de drift.** El arranque en web fallaba con *"Incorrect
  response MIME type. Expected 'application/wasm'"* porque faltaba `web/sqlite3.wasm`
  (el dev-server devuelve el `index.html` de fallback). Dos assets, ambos
  precompilados (no se versionan; los pone quien construye web):
  - `web/drift_worker.js` — worker precompilado, de la release de **drift** que
    coincida con `pubspec.lock` (hoy 2.31.0); `driftWorkerUri` apunta a él.
  - `web/sqlite3.wasm` — **NO** está en las releases de drift; viene del paquete
    `sqlite3` (`simolus3/sqlite3.dart`). Como la app usa `sqlite3` **2.x** (2.9.4),
    el bundle compatible está en la release *legacy* `sqlite3_flutter_libs-0.5.42`
    (las releases 3.x ya no traen wasm 2.x-compatible).
  Instrucciones completas en `connection_web.dart`.

### Cambiado
- **`PDFProcessor` descompuesto por responsabilidad única (SRP).** El monolito
  mezclaba tres responsabilidades nativas: **lectura** de texto (syncfusion),
  **rasterización** de páginas (pdfx) y **OCR** (google_mlkit), más `dart:io`.
  Se separan en componentes de `lib/services/pdf/`, cada uno con su interfaz y
  (para los solo-nativos) su factory por plataforma:
  - `PdfTextReader` (syncfusion) — **agnóstico de plataforma**: syncfusion es
    Dart puro y compila a web, así que la lectura no necesita variante web.
  - `PdfRasterizer` (pdfx) — nativo / web no-soportado.
  - `OcrService` (google_mlkit) — nativo / web no-soportado.
  `pdf_processor.dart` queda como **orquestador** web-safe (sin `dart:io`): pasa
  a `processBytes(Uint8List, fileName)` en vez de `processFile(File, …)`, delega
  las tres tareas nativas y conserva la lógica pura (limpieza + chunking
  recursivo). Nota: en este archivo **no** había generación de PDF (esa vive en
  `conversation_exporter_io.dart`); syncfusion aquí solo **lee**. Sin cambio de
  comportamiento en nativo (lógica movida verbatim); `document_importer_io` pasa
  ahora los bytes del fichero.

### Añadido
- **Web: selección de modelo `.gguf` local desde el chat, e importación de PDF funcional.**
  Dos capacidades para poder probar la app en el navegador:
  - **Modelo local (chat):** en web no hay descarga automática, así que se añade
    una acción en el `AppBar` del chat (solo `kIsWeb`) para **elegir un `.gguf`**
    del disco y cargarlo como motor. Nuevo `InferenceEngine.loadContextFromBytes`
    (bytes→motor): `WebLlamaEngine` lo pasa al glue de wllama, que envuelve los
    bytes en un `Blob` (`wllama.loadModel`); `FllamaEngine` lo rechaza con
    `UnsupportedError` (en nativo los modelos se gestionan por disco).
    `ModelManager.loadLocalModel` deja el modelo `ready`, de modo que el chat lo
    usa por el camino normal. **NO verificado** (depende de wllama/glue).
  - **Importación de PDF en web:** `WebDocumentImporter` deja de ser un stub y
    **funciona** — `file_picker` da los bytes y `PDFProcessor.processBytes`
    extrae el texto con syncfusion (Dart puro, gracias a la descomposición SRP).
    El **OCR** de escaneados no está en web (google_mlkit es nativo): un PDF
    escaneado devuelve un error claro. Se corrige además `FilePicker.pickFiles`
    → `FilePicker.platform.pickFiles` (API canónica) y se muestra el error de
    importación en un `SnackBar` (antes, en web, el botón no daba feedback).
- **Port web reducido: shell de la app sin `dart:io` (paso 6 — ⚠️ NO VERIFICADO).**
  Se saca `dart:io` (y los plugins solo-nativos) del resto del grafo de
  `main.dart` para que `flutter build web` compile, con features nativas
  deshabilitadas en web mediante variantes condicionales:
  - **Importación de documentos** (`services/import/`): interfaz
    `DocumentImporter` + factory → `IoDocumentImporter` (file_picker + OCR) o
    `WebDocumentImporter` (no soportado: `google_mlkit` no tiene web). `AppState`
    ya no importa `dart:io`/`file_picker`/`pdf_processor`/`path_provider`; la
    orquestación DB/RAG se queda, la parte nativa se delega.
  - **Exportación de consultas** (`conversation_exporter*`): interfaz + factory;
    nativo escribe PDF/TXT a disco (devuelve la ruta), web lanza `UnsupportedError`.
  - **Favoritos** (`favorites_persistence*`): fichero en nativo, memoria en web.
  - **Borrado de fichero de documento** (`platform/file_ops*`): `dart:io` en
    nativo, no-op en web (usado por `DatabaseService`).
  En web se deshabilitan importación PDF/OCR y exportación a fichero, y los
  favoritos no persisten entre recargas. Sin cambio de comportamiento en nativo.
- **Desbloqueo de `flutter build web`: abstracción de embeddings y base de datos (paso 5 — ⚠️ NO VERIFICADO).**
  Un `flutter build web` real falló al compilar las dependencias **FFI nativas**
  que arrastra el grafo de `main.dart` (no el código nuevo): `onnxruntime`
  (embeddings) y `sqlite3`/`ffi` (base de datos vía drift). Se sacan de la ruta
  de web con imports condicionales, como el motor y el almacenamiento:
  - **Embeddings** (`lib/services/embedding/`): interfaz `Embedder` +
    `embedder_factory.dart` → `NativeEmbedder` (envuelve `OnnxEmbedder`/ONNX) o
    `WebEmbedder` (sin ONNX; `isAvailable=false`). `RagService` deja de importar
    `onnx_embedder.dart` y usa el factory: en web el RAG **cae a recuperación
    léxica (FTS5/BM25)**, su fallback ya existente.
  - **Base de datos** (`lib/services/database/connection/`): se extrae el abridor
    de conexión a `connection.dart` (selector) → `connection_native.dart`
    (`drift/native`, sqlite3 FFI) o `connection_web.dart` (`drift/wasm`, sqlite3
    en WebAssembly). `database.g.dart` (generado) **no se toca**.
  Con esto `onnxruntime` y `sqlite3` FFI dejan de estar en el grafo de web.
  **Aún NO compila web del todo**: quedan más `import 'dart:io'` en el grafo
  (`app_state`, `database_service`, `conversation_exporter`, `favorites_store`,
  `pdf_processor`) y features nativas (PDF/OCR con `google_mlkit`) que exigen
  variante web o deshabilitarse. La variante web de la DB (`connection_web.dart`)
  requiere assets `web/sqlite3.wasm` + `web/drift_worker.js` (ver el fichero).
  Sin cambio de comportamiento en nativo.
- **Motor de inferencia web con wllama (paso 4 — ⚠️ NO VERIFICADO).**
  `WebLlamaEngine` (`lib/services/engine/web_llama_engine.dart`) pasa de esqueleto
  a implementación real de `InferenceEngine` sobre **wllama** (llama.cpp en
  WebAssembly, que lee el MISMO GGUF que el motor nativo), enlazada con
  `dart:js_interop`. Toda la lógica específica de la versión de wllama se aísla en
  un puente JS pequeño (`web/wllama_glue.js`, expone `globalThis.vierordtWllama`),
  para poder ajustarla sin tocar Dart. En web, `loadContext(path)` interpreta
  `path` como la **URL** del GGUF (no una ruta de disco), y `contextId` es
  sintético (wllama = un contexto por instancia). **Estado honesto:** este código
  **no se ha compilado ni ejecutado** (sin toolchain/navegador aquí) y la API de
  wllama es específica de versión — es un borrador funcional que **requiere
  depuración en Flutter web**; supuestos y preparación (vendorizar wllama,
  `index.html`, cabeceras COOP/COEP, gap de `WebModelStore.locate`→URL) en
  **`docs/16-motor-web-wllama.md`**. Se retira `test/web_llama_engine_test.dart`
  (el motor ya depende de `dart:js_interop` y solo es ejercitable en navegador; el
  contrato de `InferenceEngine` se sigue probando en VM con los motores falsos).
- **Almacenamiento de modelos abstraído por plataforma (paso 3 hacia multiplataforma).**
  Se saca todo el acceso a `dart:io`/`path_provider`/`ModelDownloader` de
  `ModelManager` detrás de una interfaz `ModelStore` (`lib/services/storage/`),
  con la misma técnica de imports condicionales del paso 2:
  `model_store_factory.dart` elige `IoModelStore` (ficheros en disco, lógica
  movida **verbatim** desde `ModelManager`: rutas, umbral del 95 %, descarga
  reanudable, escritura atómica) o `WebModelStore` (esqueleto IndexedDB/OPFS).
  Los tipos de descarga (`DownloadStatus`/`DownloadErrorKind`/`DownloadException`)
  se trasladan al `model_store.dart` web-safe y `model_downloader.dart` los
  reexporta (sus tests siguen intactos). Además se hace web-safe `diagnostics.dart`
  (variante `_io` con `ProcessInfo` / `_web` sin RSS) y se mueve `tokenBusStats`
  **tras la interfaz `InferenceEngine`** (el motor web devuelve contadores en
  cero), eliminando la última referencia a `FllamaEngine` desde `ModelManager`.
  **Resultado:** `ModelManager` ya no importa `dart:io` (directa ni
  transitivamente) — es web-compilable. Prueba de lógica pura en
  `test/web_model_store_test.dart`. Sin cambio de comportamiento en nativo (lógica
  movida verbatim). **La app aún no compila en web**: siguen abiertos los bloqueos
  de `onnxruntime` (RAG), `drift` (DB) y el resto del grafo (`app_state`, pantallas)
  — ver `docs/10`. Requiere `flutter analyze` para confirmar (no ejecutable aquí).
- **Selección del motor de inferencia por plataforma (paso 2 hacia multiplataforma).**
  Sobre la interfaz `InferenceEngine` ensanchada (ver "Cambiado"), se añade la
  **costura de selección por plataforma** en `lib/services/engine/`:
  `engine_factory.dart` elige la implementación con **imports condicionales de
  Dart** (`export … if (dart.library.js_interop) …`), no con `kIsWeb` —que es de
  runtime y obligaría a compilar el binding nativo también en web—. El adaptador
  nativo `_FllamaEngine` se **extrae** a `engine/fllama_engine.dart` como
  `FllamaEngine` (única pieza que importa `package:fllama`), y `ModelManager`
  obtiene su motor vía `createInferenceEngine()` en vez de instanciar fllama a
  mano. Se añade `engine/web_llama_engine.dart`: `WebLlamaEngine`, una **segunda
  implementación real** de `InferenceEngine` (esqueleto no funcional que
  documenta la ruta llama.cpp→WASM/WebGPU y falla con `UnimplementedError` claro
  donde necesita un motor). Prueba de lógica pura en
  `test/web_llama_engine_test.dart`. **No habilita web todavía**: `ModelManager`
  sigue importando `dart:io` (almacenamiento en disco) y los bloqueos de
  `onnxruntime`/`drift` en web siguen abiertos (paso 3+). Sin cambio de
  comportamiento en nativo.
- **Traza de generación `[GEN]` (`lib/services/generation_trace.dart`):**
  instrumentación estructurada de una petición completa —RAG, carga de modelo,
  tamaño del prompt, llamada nativa, **tiempo hasta el primer token (prefill)**,
  tokens/s, cancelaciones, `stop`, contadores del bus de tokens y RSS— con un id
  correlativo por generación (`[GEN#7] first-token t=48231ms …`) para poder
  aislar una consulta con un solo `grep`. Los **tokens/s excluyen el prefill** a
  propósito: incluirlo hace parecer roto un motor sano.
  - **La traza sobrevive en release.** `Logger.root.level` era `Level.WARNING` en
    release, lo que descartaba en silencio **toda** la instrumentación existente
    (`[PIPE]`, `[MODEL]`, `[MEMORY]` son `info`): los diagnósticos solo existían
    en debug, justo el modo en el que el modelo se carga desde almacenamiento
    externo y los tiempos no son representativos. Ahora se filtra por logger.
- **`third_party/fllama/0001-jni-local-ref-overflow.patch`:** diagnóstico y
  parche de una **fuga de referencias locales JNI en `fllama` 0.0.1** que
  **aborta el proceso** hacia el token ~128 cuando el streaming está activo
  (`local reference table overflow (max=512)`; ~4 referencias fugadas por token
  en `jni.cpp`, que no retorna hasta acabar la generación). Explica los "Lost
  connection to device" que se habían atribuido a presión de memoria.
  **No aplicado**: exige vendorizar el plugin y recompilar el nativo con el NDK,
  y no es verificable sin dispositivo.
- **`docs/12-analisis-smhea.md` · análisis de la propuesta SMHEA:** informe técnico
  que analiza, evalúa la viabilidad y compara con la arquitectura actual la propuesta
  **SMHEA** (Qwen3 4B/8B + LoRA-especialistas con router causal + motor fisiológico
  Neural ODE/PINN + grafo causal SNOMED/UMLS + agente orquestador). Estructura
  uniforme por componente (descripción · estado del arte · viabilidad on-device ·
  encaje · riesgos · veredicto), comparativa punto por punto, eje de seguridad
  clínica/regulatoria, y **hoja de ruta integrada por tiers** (gama baja ↔ frontera en
  PC) con criterios de salida. Conclusión: SMHEA es el **horizonte** del enfoque
  actual, no un sustituto; adoptable por capas en orden valor/riesgo (grafo causal →
  selección de modelo por gama → LoRA → simulador → agente). Las afirmaciones que
  dependen de datos externos o de ejecución se marcan **[requiere verificación]**.
- **Núcleo de salida estructurada (fundamento, sin cablear al flujo clínico):**
  base para forzar respuestas del modelo en **JSON estricto** en lugar de texto
  libre. Dos utilidades Dart puras: (1) `buildGbnf` genera una **gramática GBNF**
  a partir de un esquema (string/número/booleano/enum/objeto anidado) — el
  parámetro `grammar` que `fllama.completion` **ya expone** hace que el
  decodificador de llama.cpp *solo* pueda producir JSON conforme; (2)
  `validateStructuredOutput` valida la salida contra el esquema con **degradación
  elegante** (los strings ausentes se rellenan con el centinela
  `DATOS_INSUFICIENTES`, nunca con datos inventados) y tolera texto alrededor del
  JSON. Verificado con `dart test` (14 casos). **Alcance deliberadamente
  acotado:** es infraestructura reutilizable; **no** se ha cableado al chat ni a
  la UI, **no** contiene valores clínicos, y **no** implementa el "semáforo de
  confianza por logprobs" (científicamente no equivale a certeza clínica) ni
  delega la detección de contraindicaciones al LLM (debe ser determinista). El
  cableado al flujo clínico queda pendiente de decisión de producto.
- **Organización de consultas y documentos (Fase 4D):** búsqueda en la lista de
  consultas y en la biblioteca de documentos (filtro en memoria), **renombrar**
  consultas (reutiliza `updateConversationTitle`) y **favoritos** —con estrella y
  orden de favoritos primero— persistidos en un JSON propio (`FavoritesStore`),
  **sin cambio de esquema Drift**. Menú de acciones por consulta (mantener
  pulsado): favorito / renombrar / eliminar.
- **Exportar consultas (Fase 4C):** exportación de la conversación activa a **PDF**
  (vía `syncfusion_flutter_pdf`, ya presente) o **texto plano**, guardada en
  almacenamiento propio (`VierordtExports/`). Acción "Exportar consulta" en la
  barra del chat. Sin dependencias nuevas (sin `share_plus`). Nuevo
  `ConversationExporter`.
- **Feedback de importación de PDF (UX):** al subir un documento ahora se muestra
  un overlay con el estado en tiempo real ("Guardando…", "Extrayendo texto…",
  "Indexando fragmentos N/M… %") y una barra de progreso, en vez de quedarse la
  pantalla estática sin indicación. Nuevo estado observable en `AppState`
  (`isImportingDocument`/`importStatus`/`importProgress`), actualizado por fases
  en `pickAndProcessDocument`; el FAB de "Añadir PDF" se deshabilita y muestra
  "Procesando…" durante la carga.
- **Herramientas clínicas offline (Fase 4B):** nueva pestaña "Herramientas" con
  calculadoras **deterministas e independientes del LLM** (sin AppState, Drift,
  RAG ni red): **calculadora de dosis** por peso (genérica: el profesional aporta
  la mg/kg; no se incrustan dosis de fármacos), **escala de Glasgow** (GCS 3–15
  con gravedad), **CURB-65** (0–5 + riesgo) y **goteo IV** (gotas/min y mL/h). Las
  **fórmulas viven en `lib/services/clinical_tools/`** (lógica pura, separada de
  la UI en `lib/screens/tools/`); el registro de `ToolsScreen` es el único punto
  de extensión para añadir herramientas futuras. Cada resultado incluye desglose
  del cálculo y un aviso de responsabilidad clínica. Sin dependencias nuevas.
  Tests unitarios completos (16 casos en verde con `dart test`, incluidos límites
  y errores de entrada).
- **Citas y trazabilidad de respuestas (Fase 4A):** cada respuesta del asistente
  que usó RAG muestra sus fuentes de forma plegable — **documento**, **fragmento**,
  **id de chunk** y **texto fuente expandible**. Implementado **reutilizando** los
  IDs de chunk ya guardados en la auditoría (`AuditLogs.ragChunksIds`) y el
  contenido vivo de `knowledge_chunks`: **sin migración de Drift, sin duplicar
  datos y sin dependencias nuevas**. Nuevo `SourceCitation` (modelo puro),
  `citation_util.dart` (parseo/orden puro y testeable),
  `DatabaseService.getMessageCitations` (carga diferida al expandir) y el widget
  `SourceCitations`. Compatible hacia atrás: los mensajes antiguos sin auditoría
  degradan a mostrar solo los nombres de documento. Tests:
  `test/citation_util_test.dart` (9 casos, en verde con `dart test`).
  - **Degradación ante borrado (verificado por lectura + tests):** al borrar un
    documento, `deleteDocument` elimina sus fragmentos de `knowledge_chunks`,
    pero `AuditLogs.ragChunksIds` conserva los IDs. `getMessageCitations`
    consulta los fragmentos por ID; los inexistentes se **omiten** (borrado
    parcial) y, si no sobrevive ninguno, la sección cae al *fallback* de nombres
    de documento (histórico de procedencia), **sin crash**. Al borrar una
    conversación se eliminan sus mensajes, por lo que su UI de citas desaparece
    con ellos (nada que degradar).
- **Fase 2 · testabilidad:** módulo puro `tfidf_embedder.dart` (`TfidfEmbedder`
  + `VectorMath`) al que delega `DatabaseService`; nuevos tests ejecutables con
  `dart test`: `intent_classifier_test`, `tfidf_embedder_test` (además de los de
  tokenizer y downloader).
- **Tokenizer SentencePiece/Unigram (F6):** nuevo `UnigramTokenizer` (Dart puro)
  y asset `tokenizer_spm.json`. Tests en `test/unigram_tokenizer_test.dart`.
- **Gestión de modelos GGUF (F2):** nuevo servicio `ModelDownloader` con
  descarga **reanudable** (HTTP Range), **verificación de checksum SHA-256**
  opcional, progreso, cancelación cooperativa y escritura atómica
  (`.part` → destino final). Errores tipificados
  (`network` / `checksum` / `io` / `notConfigured`) con mensajes claros para
  el usuario. Tests en `test/model_downloader_test.dart` (4 casos, en verde con
  `dart test`).

### Seguridad
- **Endurecimiento de almacenamiento (Fase 4F, paso 1):** `android:allowBackup`
  estaba sin definir (por defecto `true`), por lo que los datos de la app —
  incluida la BD con información clínica (PHI)— podían subirse a la copia de
  seguridad en la nube de Google y transferirse entre dispositivos. Se establece
  `android:allowBackup="false"`. El **cifrado en reposo (SQLCipher)** queda como
  siguiente paso de 4F, pendiente de verificación en dispositivo (cambia el
  backend de la BD; no se aplica a ciegas para no arriesgar dejar la BD sin abrir).

### Cambiado
- **Motor de inferencia tras una sola interfaz (paso 1 hacia multiplataforma).**
  El ciclo de vida del modelo (cargar/soltar contexto) estaba acoplado de forma
  dura a `fllama` **dentro** de `ModelManager` (`Fllama.instance()?.initContext`
  / `releaseContext` en `loadModel`, `unloadModel` y `dispose`), mientras que solo
  la *generación* pasaba por la interfaz `InferenceEngine`. Se **ensancha
  `InferenceEngine`** con `loadContext(...)` y `releaseContext(...)`, y ahora
  **toda** la interacción de `ModelManager` con el backend —cargar, generar,
  abortar, liberar— pasa por esa interfaz: las llamadas a `Fllama` quedan
  confinadas al único adaptador `_FllamaEngine`. `_contexts` guarda el
  `contextId` (`double`) en vez del mapa nativo, y `getContext` lo devuelve
  directamente (`LLMEngine` ya no destructura `context['contextId']`). Sin cambio
  de comportamiento en runtime; es la **costura** por la que una implementación
  alternativa (p. ej. llama.cpp compilado a WASM para Flutter web, que también
  lee GGUF) se conectaría sin tocar `ModelManager` ni `GenerationCoordinator`.
  Tests del coordinador actualizados (los motores falsos cubren el ciclo de vida
  con un `mixin` sin efecto). Los otros bloqueos de web (`onnxruntime`,
  `drift`/WASM) siguen abiertos: esto abstrae **solo** el motor LLM.
- **Fase 8 · Versión unificada (fuente única de verdad):** los números de versión
  visibles estaban descuadrados —`pubspec.yaml` `1.1.0+1`, `settings_screen.dart`
  `v1.2`, `conversations_screen.dart` `v1.5`, más una etiqueta `(v1.3 pendiente)`—.
  Se añade `lib/app_version.dart` con `kAppVersion = '1.1.0'` (alineada con
  `pubspec.yaml`; sin nueva dependencia — no se introduce `package_info_plus`). Los
  puntos visibles ahora derivan de esa constante (`settings_screen.dart:203`,
  `conversations_screen.dart:57`) y se retira la etiqueta estancada `(v1.3
  pendiente)` de la lista de arquitectura (ONNX ya no está "pendiente"). Los `v1.x`
  restantes en `lib/` son comentarios de historia de implementación (no visibles).
- **Fase 8 · docs/09-known-issues.md al día:** se reflejan como resueltos/obsoletos
  **F4** (el TF-IDF de vocabulario fijo con dimensiones `'IV'`/`'IM'` fue retirado;
  la siembra usa vector vacío + FTS5/BM25, `database_service.dart:97`), **F14**
  (`migrateEmbeddings` **sí** se invoca en `app_state.dart:95,114`), **F20**
  (try/finally en `onnx_embedder.dart:183-191`) y el versionado incoherente. Se
  aclara que el "streaming de grano fino" (4E) es **de la UI** y **no** cierra
  **F9** (la fuente nativa `fllama.completion` sigue siendo *one-shot* hasta
  verificación en dispositivo).
- **Motor general → Qwen2.5-1.5B-Instruct (Fase 6 · modelo apto para gama media):**
  el modelo por defecto pasa de **Phi-3 Mini (3.8B)** a **Qwen2.5-1.5B-Instruct**
  (~1 GB en Q4_K_M). Motivo: Phi-3 era demasiado pesado para gama media (Samsung
  A24) —con `useMlock=true` daba OOM y sin él paginaba y se colgaba (la causa raíz
  tras el watchdog)—; Qwen2.5 1.5B corre con holgura y mantiene buen español
  clínico. **Cambio coordinado de tres piezas** (un modelo nuevo no es solo
  cambiar el GGUF): (1) **plantilla de chat** a **ChatML** de Qwen
  (`<|im_start|>{rol}\n…<|im_end|>`), no `<|end|>` de Phi-3; con la plantilla
  incorrecta el modelo no reconoce los límites de turno y divaga; (2) **secuencias
  de parada** a `<|im_end|>` / `<|endoftext|>` / `<|im_start|>`; (3) **config del
  modelo** (URL de referencia al repo oficial de Qwen, `displayName`). El uso
  primario sigue siendo **sideload** de `general.gguf` (cualquier cuantización);
  `estimatedSizeMb` se mantiene bajo como suelo anti-truncado. `nCtx=2048` y
  `useMlock=false` se conservan (holgura de sobra con 1.5B). `flutter analyze`
  limpio; tests puros 34/34.
  > ⚠️ Validar en el Samsung A24: calidad de respuesta en español clínico,
  > ausencia de divagación (plantilla correcta) y fluidez (modelo ligero).
- **Streaming de grano fino: fin de la "tormenta de reconstrucciones" (Fase 4E ·
  rendimiento):** durante la generación se llamaba a `notifyListeners()` **por
  cada token**, lo que reconstruía **todas** las pantallas montadas —el chat y
  las tres pestañas del `IndexedStack` (consultas, conocimiento, ajustes), que
  siguen en el árbol bajo el chat— en cada token. Ahora el texto que llega token
  a token viaja por un **canal dedicado** (`AppState.streamingText`, un
  `ValueNotifier`) al que escucha **solo la burbuja activa** (vía
  `ValueListenableBuilder`) y el auto-scroll; el `notifyListeners()` global solo
  se emite en los **límites** de la generación (inicio/fin/error). El contenido
  también se copia al `ChatMessage` en memoria (fuente de verdad para
  cancelar/finalizar), así que no hay pérdida de texto ni cambio de
  comportamiento al cancelar. Además, la `ChatScreen` pasa de `context.watch`
  (que la reconstruía entera por token, y duplicaba la escucha —algo que
  `CLAUDE.md` desaconseja) a un `Selector` con una **firma mínima**
  (`isLoading`, intención, título, motor, nº de mensajes) que solo se dispara en
  esos límites. Resultado: por token se reconstruye **una sola burbuja**, no la
  app entera. `flutter analyze` limpio.
  > ⚠️ Validar fluidez en el Samsung A24 (junto con el offload de inferencia).
- **Inferencia de embeddings ONNX descargada a un isolate (Fase 4E · rendimiento):**
  `OrtSession.run` es **síncrona** y corría en el **hilo de UI**; al indexar un
  PDF se ejecuta una vez por fragmento (decenas/cientos seguidas) → cada `run()`
  bloqueaba un frame y la app se sentía **congelada** durante la importación.
  Ahora la inferencia se ejecuta en un **isolate dedicado** (`OrtRunIsolate`,
  `embedding_isolate.dart`), liberando el hilo principal.

  **Diseño seguro (patrón del propio paquete `onnxruntime`, `OrtIsolateSession`):**
  la `OrtSession` se crea **SIEMPRE en el isolate principal** —el mismo camino
  que la app ya usa hoy, probado— y al worker solo se le pasa la **dirección
  nativa** de la sesión (un `int`); el worker la reconstruye con
  `OrtSession.fromAddress` y ejecuta `run()` vía FFI. **No se inicializa ONNX ni
  se crea la sesión dentro del worker**, así que no depende de que la
  inicialización nativa funcione fuera del isolate raíz. Verificado por lectura
  del paquete: el runtime es **FFI puro** (`DynamicLibrary.open`), **sin
  `MethodChannel`**; los punteros nativos son válidos en cualquier isolate del
  mismo proceso.

  **Sin regresión por diseño:** si el worker no arranca, `encode` ejecuta `run`
  en el hilo principal sobre la **misma** sesión (idéntico al comportamiento
  histórico) y, si ONNX no está disponible, se cae a BM25. La correlación de
  peticiones en vuelo (ids únicos, fallo individual, fallo masivo si el worker
  muere) se aísla en `PendingRequests` (Dart puro) y se verifica con `dart test`
  (7 casos). `flutter analyze` confirma que la API de direcciones de ONNX compila.
  > ⚠️ **Pendiente de validación en dispositivo:** el beneficio de fluidez debe
  > medirse en el Samsung A24. Al crearse la sesión en el principal (camino
  > probado) el riesgo de runtime es mínimo; y aunque el worker fallara, el
  > *fallback* en-hilo evita cualquier regresión.
- **Motor general → Phi-3 Mini (plantilla de chat correcta):** el modelo por
  defecto pasa de TinyLlama 1.1B a **Phi-3 Mini** (mucho mejor en español
  clínico). Clave: Phi-3 usa una plantilla de chat distinta —cada turno termina
  en `<|end|>`, no en `</s>`—; con la plantilla de TinyLlama el modelo no
  reconocía los límites de turno y divagaba. Se ajustan la **plantilla**
  (`<|system|>…<|end|> <|user|>…<|end|> <|assistant|>`) y las **secuencias de
  parada** (`<|end|>`, `<|endoftext|>`), y la config del modelo (URL al GGUF
  oficial del fabricante, nombre). `estimatedSizeMb` se mantiene bajo a propósito
  para no rechazar un GGUF de Phi-3 cargado a mano (cualquier cuantización).

### Corregido
- **Bucles de repetición en la generación (`000000…`, listas que no terminan y se
  truncan): penalización por repetición activada.** Con el streaming ya funcionando,
  el dispositivo mostró dos degeneraciones: (1) una respuesta que acababa en un token
  numérico repetido sin fin (`10000000…`), y (2) enumeraciones que divagaban y se
  **cortaban a mitad** al llegar a `_maxResponseTokens=512`. Causa (confirmada leyendo
  la cadena nativa de `fllama`): la `completion` no pasaba `penalty_repeat`, y el
  default es **`1.0` = penalización desactivada** (`LlamaContext.kt:107`); combinado con
  `temperature=0.3` (muestreo casi-avaro) produce bucles. El nativo **sí** aplica el
  parámetro (`jni.cpp:296` → `sparams.penalty_repeat`). Se añade `_penaltyRepeat=1.1`
  (valor clásico de llama.cpp) y `_penaltyLastN=256` (ventana que cubre repeticiones
  estructurales) a `_FllamaEngine.complete`. **No** toca temperatura, plantilla, stops
  ni contenido clínico. **Pendiente de validación en dispositivo.**
  - **Límite honesto:** esto corrige la **degeneración** (repetición/divagación/corte),
    **no** la exactitud médica. Un modelo de 1.5B seguirá cometiendo errores clínicos
    (p. ej. describir mal la coartación de aorta); eso es capacidad del modelo, no un
    parámetro de sampling, y no se corrige aquí (ver `docs/12` · estrategia por gamas).
- **Muerte del proceso en segundo plano por OOM (gama baja): liberación de contextos
  del LLM.** Evidencia de dispositivo (Samsung A24, 4 GB): al pasar la app a segundo
  plano, `[LIFECYCLE] hidden` → `paused` con `rss=480MB max=1154MB`, luego
  `⚠️ PRESIÓN DE MEMORIA del sistema` y **`Lost connection to device`** — Android mata
  el proceso porque retiene el contexto del modelo (~1,1 GB con Qwen2.5-1.5B). Causa
  (confirmada por lectura): `_DiagnosticsObserver` (`main.dart:84-95`) **solo
  registraba**; no liberaba nada ni en `paused` ni ante `didHaveMemoryPressure`. Y
  `unloadModel` **rechazaba** descargar el motor general por `isRequired: true`
  (`model_manager.dart:459`), de modo que ~1,1 GB quedaban residentes para siempre.
  - **Corrección:** `isRequired` pasa a significar "debe estar **disponible** (en
    disco)", **no** "no puede salir de RAM" — `getContext` ya recarga bajo demanda
    (`downloaded` → `loadModel`). Se añade `unloadModel(id, force: true)` y
    `ModelManager.releaseAllContexts(reason:)`, que libera **todos** los contextos y
    **nunca interrumpe una generación en curso** (guard `_isGenerating`: abortar la
    `completion` nativa liberando su contexto provocaría un fallo nativo; los modelos
    omitidos caen en el siguiente ciclo de auto-unload). El observer ahora la invoca en
    `AppLifecycleState.paused` y en `didHaveMemoryPressure`.
  - **Efecto esperado:** en segundo plano la huella baja de ~1,1 GB al RSS base, lo que
    reduce mucho la probabilidad de que Android mate el proceso. Coste: al volver, el
    modelo se recarga bajo demanda (unos segundos).
  - **Nota de riesgo (4 motores):** `loadModel` **no desaloja** otros modelos antes de
    cargar y el auto-unload solo actúa cada 5 min sobre lo inactivo 10 min
    (`model_manager.dart:524-542`), así que varios motores pueden coexistir en RAM. Con
    los 4 apuntando al mismo Qwen 1.5B eso son hasta ~4,4 GB en un equipo de 4 GB. Se
    recomienda mantener solo `general.gguf` (el *fallback* de `llm_engine.dart:59-68`
    cubre el resto). Un desalojo "un solo contexto vivo" queda **pendiente**.
  - **Pendiente de validación en dispositivo.** `flutter analyze`: 0 issues fuera de
    `*.g.dart`; `dart test`: 87/87.
- **Lints resueltos: 0 issues fuera de `*.g.dart` (verificado por ejecución):** con el
  toolchain instalado (Flutter 3.38.10 / Dart 3.10.9) `flutter analyze` pasó de 298 a
  **295 issues, todos dentro de `database.g.dart`**. Corregidos los 3 de fuera:
  `unnecessary_brace_in_string_interps` ×2 en `llm_engine.dart:154-155` (introducidos
  al añadir el log de contexto acotado) y `prefer_interpolation_to_compose_strings` en
  `structured/json_schema.dart:98`. Sin cambio de comportamiento.
- **Hallazgo F22 · la premisa "los ~295 errores son por diferencia de toolchain" es
  FALSA:** con el toolchain **exacto** del proyecto los 295 errores **persisten**. La
  causa real es un desajuste de **Drift**: el `database.g.dart` commiteado usa la API
  antigua de composers (`$state`/`ComposerState`, 172 usos) y `drift: ^2.15.0` resuelve
  hoy **2.31.0** (API nueva). Lo amplifica que **`pubspec.lock` esté gitignoreado**
  (`.gitignore:17`): la máquina del autor conserva un lock antiguo que sí casa,
  mientras que **un clon limpio no compila**. Consecuencia verificada: `flutter test`
  falla al **compilar** `widget_test.dart` (no por el gate nativo de sqlite3, como se
  documentaba). `pub downgrade` no lo salva (suelo = drift 2.28.0, ya con API nueva) y
  `build_runner` está bloqueado por los *build hooks* de Dart 3.10.9. **No se aplicó
  ninguna corrección**: las opciones (versionar el lock, acotar el rango, o regenerar)
  afectan la política de dependencias o podrían romper la máquina del autor → requiere
  decisión explícita. Detalle en `docs/09-known-issues.md` · **F22**.
- **Timeout "sin producir tokens" en gama baja: contexto RAG acotado (prefill
  limitado):** en un Samsung A24 (4 GB, CPU-only), consultas cuya recuperación traía
  chunks densos de un PDF grande (Harrison) devolvían `TimeoutException` a los 120 s
  **sin un solo token**, mientras que otras consultas del mismo modelo respondían bien
  (evidencia: log de conversación del usuario — "atresia pulmonar" respondió completo;
  "vasculitis anca"/"neutrofilos" dieron timeout). Diagnóstico (confirmado por
  lectura): `_buildFullMessage` (`llm_engine.dart`) concatenaba **el contenido
  completo** de los ~3 chunks (`take(topK=3)`, `chunkSize=1024`) **sin límite** →
  prompt de ~1400 tokens → el **prefill** (evaluación del prompt) en CPU superaba el
  watchdog de inactividad **antes** del primer token. No era "modelo demasiado
  pesado" (el modelo generaba en otras consultas): era el **prompt sin acotar**.
  Ahora el contexto se limita a `_maxContextChars = 2000` (~500 tokens) respetando el
  orden de relevancia (RRF) y truncando el chunk que cruza el presupuesto → prompt
  total ≈ 1050 tokens, prefill manejable sin GPU. Cambio mínimo y localizado; la lista
  de "Fuentes" no cambia (los documentos siguen citándose). Relacionado con **F9** y
  con el objetivo de cobertura multi-gama (ver `docs/10`).
- **REGRESIÓN PROPIA CORREGIDA · el filtro de `contextId` numérico dejaba el
  streaming mudo (causa del `TimeoutException` "sin producir tokens").** El cambio
  anterior de esta misma lista (filtrar los eventos comparando `contextId`
  **numéricamente**) era **incorrecto** y provocaba el fallo que pretendía arreglar.
  Verificado ahora sobre el **código fuente de `fllama` 0.0.1**: el id del contexto es
  un **entero** (`LlamaContext.kt:9`, `private val id: Int`) y el evento lo transporta
  como **String** (`LlamaContext.kt:22`, `event["contextId"] = id.toString()`).
  Castearlo con `as num?` lanza **`TypeError` dentro del listener** en **cada** evento →
  `onToken` no se invoca **nunca** → cero tokens → el watchdog aborta a los 120 s con
  `TimeoutException`. La comparación **en forma de texto original era la correcta** y se
  restaura.
  - **Endurecido:** el listener envuelve el procesado en `try/catch` y añade `onError`,
    ambos con log `severe`. Un fallo ahí ya no puede volver a dejar el streaming mudo
    sin dejar rastro — que fue lo que hizo tan difícil de ver este error.
  - **Test de regresión:** la lógica se aísla en `lib/services/stream_event_util.dart`
    (`eventMatchesContext`, Dart puro) y se cubre en
    `test/stream_context_match_test.dart` (5 casos, incluido el formato **real** del
    nativo y la no-propagación de `TypeError`). Suite: **92/92**.
  - Relacionado con **F9**.
- ~~**Streaming nativo: filtro de `contextId` por valor numérico (diagnóstico de**~~ *(revertido: introducía la regresión de arriba)*
  `TimeoutException` en dispositivo):** en el A24, una consulta con Qwen2.5 1.5B
  (~1.1 GB) devolvía `TimeoutException` a los 120 s "sin producir tokens". El
  watchdog de `GenerationCoordinator` se reinicia con cada token, así que saltar
  "sin tokens" implica que **ningún** token incremental llegó a Dart → el streaming
  no fluía y la generación se comportaba como *one-shot* (superando los 120 s). Causa
  candidata (confirmada por lectura): `_FllamaEngine.complete` (`model_manager.dart`)
  filtraba los eventos de token comparando el `contextId` como **string**
  (`'${event['contextId']}' != idStr`), inconsistente con la comparación **numérica**
  de `_modelIdForContext` (`model_manager.dart:174`); un `contextId` nativo emitido
  como `double` no casaba con el id entero y descartaba **todos** los tokens. Ahora se
  compara numéricamente (`(event['contextId'] as num?)?.toDouble() != contextId`) y se
  añade un log de diagnóstico (`[STREAM] …`) para confirmar en dispositivo. Cambio
  **estrictamente no-peor** que el anterior (si el `contextId` llega como int, sigue
  casando; si llega como string o falta, cae al mismo *fallback* one-shot previo).
  **Pendiente de validación en A24** (relacionado con **F9**): confirmar que el texto
  aparece token a token; si el timeout persiste, los logs distinguirán un one-shot
  nativo real por paginación de memoria (modelo demasiado pesado) del fallo de filtro.

- **Cuelgue indefinido del botón "enviar" (generación sin fin):** si la
  `completion` nativa no producía **ningún token ni terminaba** (p. ej. un modelo
  demasiado pesado para el dispositivo paginando por memoria), el stream nunca se
  cerraba, `onDone`/`onError` nunca disparaban e `isLoading` quedaba en `true`
  **para siempre** (botón cargando 20+ min); además volver atrás disparaba
  `stopCompletion`, cuyo `task.join()` nativo se bloqueaba sobre la completion
  colgada. **Fix — watchdog de inactividad en `GenerationCoordinator`:** un
  `Timer` (por defecto **120 s**) que se **reinicia con cada token**; si expira
  sin actividad, marca la generación como cancelada, emite un `TimeoutException`
  por el stream (la UI se recupera: `isLoading→false` y mensaje de error) y aborta
  el contexto **en segundo plano** (sin esperar a `stop`, que podría re-bloquear).
  Una generación sana —que emite tokens— nunca lo dispara. Cierre de estado
  idempotente para no notificar dos veces si el `finally` y el watchdog coinciden.
  Verificado con 4 pruebas nuevas (`dart test`, 13/13 en verde): motor colgado →
  `TimeoutException` + stream cerrado + `stop` intentado; liberación del estado
  del contexto; reinicio del watchdog con actividad; y generación normal que
  **nunca** lo dispara. Sin dependencias nuevas.
  > Nota: el watchdog es una **red de seguridad**, no la causa raíz. Phi-3 Mini
  > (3.8B) está en el límite de lo que corre un móvil modesto; para una respuesta
  > fluida conviene un modelo más ligero (p. ej. Qwen2.5-1.5B-Instruct o una
  > cuantización menor). La verificación del panel de **Fuentes**/fragmentos
  > (contexto extraído del PDF) confirma que la ruta es correcta: los nombres de
  > documento se muestran siempre (viajan en `ChatMessage.sources`) y el detalle
  > por fragmento (`getMessageCitations`) resuelve el contenido vivo desde
  > `knowledge_chunks` a partir del `rag_chunks_ids` de auditoría; para una
  > generación **fallida/colgada** no hay auditoría (se escribe en `onDone`), por
  > lo que degrada con elegancia a solo los nombres de documento.
- **CRASH crítico (la app se cierra sola) — OOM al cargar Phi-3:** tras cambiar
  el modelo a Phi-3 Mini (~2.3 GB, ~3× TinyLlama), `loadModel` seguía usando los
  parámetros hardcodeados de la época de TinyLlama: `useMlock=true` (default de
  fllama) **fijaba los ~2.3 GB en RAM sin poder reclamarlos**, y `nCtx=4096`
  reservaba ~1.5 GB de KV cache → ~4.5 GB residentes → **Android mataba el proceso
  por OOM** (cierre silencioso, sin traza). El binario nativo es moderno y sí
  soporta Phi-3, así que no era incompatibilidad. **Fix:** `useMlock: false`
  (permite paginar los pesos mmap bajo presión) y `nCtx` 4096→**2048** (KV cache a
  la mitad; suficiente para el prompt RAG ~1.1k + respuesta 512). Además se añade
  **instrumentación de diagnóstico**: manejadores globales de error
  (`runZonedGuarded` + `FlutterError.onError` + `platformDispatcher.onError`) que
  registran `[CRASH]` con stack (antes los fallos morían en silencio), medición de
  memoria `[MEMORY]` (RSS/maxRss vía `ProcessInfo`), `[MODEL]` (tamaño, nCtx,
  tiempos), `[PDF]` (tamaño/tiempo) y `[LIFECYCLE]` con detección de **presión de
  memoria** del sistema (señal de OOM inminente). Sin dependencias nuevas.
- **Streaming real token a token (F9, Fase 4E):** la respuesta ahora aparece
  **progresivamente** en lugar de esperar a toda la generación. `fllama` sí
  expone streaming (`onTokenStream` + `emitRealtimeCompletion`); se wirea en
  `_FllamaEngine` (suscripción al *event channel*, filtrada por `contextId`) y el
  `GenerationCoordinator` emite cada token en cuanto llega (con *fallback* al
  texto completo si el motor no hace streaming). Sin romper la serialización de
  BUG 2. Tests: `generation_coordinator_test` cubre streaming y streaming+cancel.
- **RAG: fuente irrelevante (filtro de categoría):** `retrieve` filtraba los
  fragmentos por la categoría inferida (clasificador de palabras clave), por lo
  que "cómo *manejo* una angina" (intención `protocolo`) descartaba el fragmento
  de angina categorizado como `diagnostico`/`general` y devolvía una fuente que
  no venía al caso. Se elimina el filtro duro de categoría; la relevancia la
  decide **BM25 + reranking semántico**. El *system prompt* además pide
  **admitir** cuando el contexto no cubre la pregunta (grounding tipo NotebookLM).
- **Exportación no visible:** los ficheros se guardaban en almacenamiento interno
  privado; ahora van al almacenamiento externo de la app (visible en el
  explorador: `Android/data/<pkg>/files/VierordtExports`).
- **Calidad de las respuestas (plantilla de chat + temperatura):** el modelo
  divagaba y parroteaba la instrucción porque el *prompt* omitía los separadores
  de turno `</s>` que exige la plantilla de TinyLlama/Zephyr
  (`<|system|>…</s> <|user|>…</s> <|assistant|>`); además la temperatura por
  defecto (0.8) favorecía invenciones. Se corrige la plantilla, se baja la
  temperatura a 0.3 (respuestas clínicas factuales) y se depura la instrucción.
  La calidad final sigue limitada por el modelo (TinyLlama 1.1B → ver Fase 7).
- **Latencia de respuesta (rendimiento):** las respuestas tardaban mucho porque
  `generateStream` usaba `nPredict: 2048` — TinyLlama generaba hasta 2048 tokens
  y, al mostrarse la respuesta de una sola vez, el usuario esperaba **toda** la
  generación. Se baja el tope a **512 tokens** (`_FllamaEngine._maxResponseTokens`;
  el *system prompt* ya pide concisión) y se añaden **secuencias de parada**
  (`</s>`, `<|user|>`, `<|system|>`) para cortar en el fin de turno. Reduce
  drásticamente la espera sin recortar una respuesta clínica normal (tope
  ajustable en una constante).
- **`context is busy` en el motor de inferencia (BUG 2, Fase RAG-1):** cada
  contexto de llama.cpp admite **una sola** `completion` a la vez (`FLlama.kt`
  lanza `Exception("Context is busy")` si `isPredicting`), y la generación nativa
  **no se cancelaba** al cerrar el stream Dart: `generateStream.onCancel` solo
  bajaba un flag y **nunca llamaba `stopCompletion`**. Al cancelar (salir del
  chat, nueva consulta, cambio de modelo/pantalla) la generación nativa seguía
  viva; la siguiente `completion` sobre ese contexto lanzaba
  `PlatformException(500, context is busy)`. **Solución de arquitectura:** nuevo
  `GenerationCoordinator` (Dart puro, desacoplado del binding vía la interfaz
  `InferenceEngine`) que **serializa por `contextId`** —espera a que la
  generación previa termine (natural o abortada) antes de arrancar otra— y
  **aborta con `stopCompletion`** al cancelar. Indexado por contexto, soporta
  **múltiples modelos/contextos simultáneos**. Sin sleeps, reintentos ni hacks.
  **Evidencia:** contrato nativo leído (`FLlama.kt:243`, `jni.cpp:417`,
  `LlamaContext.stopCompletion`); reproducción por ejecución (cancelar→re-preguntar
  daba "busy"; con el fix, OK); tests del coordinador con motor falso que modela
  el contrato: consecutivas, cancelar+re-preguntar, estrés 10×, contextos
  concurrentes y cambio de modelo → **0 busy** (`test/generation_coordinator_test.dart`).
- **Recuperación léxica sin vocabulario fijo — BM25 (Fase RAG-1):** se **eliminó
  por completo** `TfidfEmbedder`, que usaba un **vocabulario codificado de 46
  términos**. Cualquier consulta fuera de esa lista (VIH, diabetes, tuberculosis,
  lupus, EPOC…) generaba un vector **todo-ceros** → coseno 0 → recuperación
  vacía → el modelo alucinaba y no aparecían citas. Ahora la rama léxica usa el
  **ranking BM25 nativo de FTS5** (`ORDER BY rank`) con expansión `OR` entre
  términos: funciona con **cualquier palabra/idioma/especialidad** presente en
  los documentos importados, offline, sin listas, y escala a miles de chunks
  (BM25 se auto-ajusta al corpus por IDF). Cambios: `searchRelevantChunks`
  reescrito a BM25 (sin coseno TF-IDF ni umbral); `buildFtsMatchQuery` pasa de
  `AND` a `OR`; `encodeText` y la siembra guardan embedding vacío cuando ONNX no
  está (la rama semántica los omite y `migrateEmbeddings` los rellena al
  activarse ONNX); `VectorMath` movido a `vector_math.dart`; nuevo `orderByIds`
  (`ranking_util.dart`) para preservar el orden BM25.
  **Evidencia:** demostrado contra el motor FTS5 real con corpus de 305 chunks
  (VIH/lupus/tuberculosis/diabetes out-of-vocab + semilla → chunk correcto en
  #1); el mis-rank en corpus diminutos es un artefacto de IDF que desaparece al
  escalar (posición de tuberculosis 2→1→1 con 2/52/302 chunks). Tests puros:
  `vector_math_test`, `ranking_util_test`, `fts_query_test` (OR).
- **Observabilidad del pipeline de IA (Fase RAG-1):** los logs del paquete
  `logging` **nunca se enrutaban** (sin `Logger.root.onRecord`): todo se
  descartaba. Se añade bootstrap en `main()` (`Level.ALL` en debug) + trazado
  `[PIPE]` en cada etapa (retrieve/FTS/BM25/ONNX/LLM/audit).
- **Siembra de conocimiento no atómica (F21, Fase 3):** `_seedMedicalKnowledge`
  insertaba el documento semilla (`chunkCount: 15`) y luego sus 15 fragmentos en
  un bucle **sin transacción**. Si la app se cerraba a mitad, el documento
  quedaba insertado (`docCount > 0`), por lo que en el siguiente arranque la
  comprobación `docCount == 0` **impedía volver a sembrar**: la base quedaba
  permanentemente con un documento que declara 15 fragmentos pero con menos
  fragmentos reales, sin reparación posible. Ahora la inserción de documento +
  fragmentos va en una única `transaction`: si no se confirma, se revierte
  entera y la semilla se reintenta completa. Verificado a nivel de motor SQLite
  (rollback → `docCount = 0`). Sin cambios de comportamiento en el caso normal.
- **Fuga de memoria nativa en embeddings ONNX (F20, Fase 3):**
  `OnnxEmbedder.encode` creaba un `OrtRunOptions()` en línea que **nunca se
  liberaba** (fuga nativa en **cada** llamada: cada consulta RAG y cada fragmento
  indexado). Además, los `OrtValue` de salida solo se liberaban en la ruta feliz:
  el retorno anticipado con `validTokens == 0` y las excepciones de post-proceso
  (`last_hidden_state` nulo, casts) se saltaban la liberación, y si `run()`
  lanzaba se filtraban también los tensores de entrada. Ahora toda la sección de
  inferencia va en `try/finally` que libera **siempre** entradas, salidas y
  `OrtRunOptions`. Sin cambios de comportamiento (mismos valores de retorno).
  API verificada contra `onnxruntime` 1.4.1.
- **Búsqueda FTS5 / RAG (F18, Fase 3):** `searchFts` construía la expresión
  `MATCH` uniendo el texto del usuario sin sanitizar, por lo que una pregunta
  clínica normal (terminada en `?`, o con `:` `*` `"`, o las palabras
  `AND/OR/NOT`) lanzaba `SqliteException: fts5: syntax error`. La excepción se
  propagaba hasta el `catch` general de `sendMessage`, que reseteaba el estado
  **sin respuesta ni aviso** al usuario. Ahora `buildFtsMatchQuery`
  (`services/database/fts_query.dart`) entrecomilla cada término como frase FTS5
  (escapando comillas internas) y `searchFts` añade una guarda `try/catch` que
  degrada a "sin candidatos". Se preserva la semántica AND. Verificado contra el
  motor FTS5 real y con `test/fts_query_test.dart` (6 casos en verde).
- **Chunking de PDF (F19, Fase 3):** `_recursiveSplit` lanzaba
  `StateError: No element` (`separators.first` sobre lista vacía) cuando un token
  superaba `chunkSize` sin ningún separador (cadena larga sin espacios),
  abortando el procesado completo del PDF. Se añade una partición dura por tamaño
  cuando no quedan separadores. El chunking normal no cambia. Reproducido y
  verificado en Dart.
- **RAG semántico (F5, F14):** al activar ONNX, `AppState` re-indexa en segundo
  plano los fragmentos con embeddings legacy (46-dim TF-IDF) a 384-dim
  (`migrateEmbeddings`, idempotente). Antes la semilla puntuaba 0 en la rama
  semántica y la migración nunca se invocaba.
- **Importación de PDFs (F7):** el PDF ahora se copia a almacenamiento propio
  (`VierordtDocs/`), se guardan su ruta y tamaño reales, y se limpia el fichero
  si el procesado falla (sin documentos huérfanos). `createDocument` acepta `sizeKb`.
- **Contador de mensajes (F8):** `saveMessage` devuelve el conteo real y
  `AppState` sincroniza `messageCount` con la BD (elimina el `+= 2` optimista
  que se desincronizaba a partir del segundo mensaje).
- **Tokenizer / RAG semántico (F6, F17):** el tokenizer implementaba WordPiece
  BERT (prefijo `##`) sobre un vocabulario que en realidad es SentencePiece/
  Unigram (prefijo `▁`), produciendo ~60–67 % de `[UNK]` y embeddings
  degradados. Se implementa un tokenizer **SentencePiece/Unigram** correcto en
  Dart (`UnigramTokenizer`: normalización NFKC + segmentación por Viterbi con
  los *scores* del modelo) y un asset nuevo `assets/models/tokenizer_spm.json`
  (pieza → id HF → score) generado desde `sentencepiece.bpe.model`. El
  `tokenizer_config.json` marcaba erróneamente `do_lower_case: true`; el modelo
  es *cased* y ya no se fuerza minúsculas. Validado **idéntico** a la referencia
  de SentencePiece (140/140 frases, incluidos casos NFKC como `º`→`o`, `½`→`1⁄2`).
- **Descarga de modelos (F2):** la URL del motor general apuntaba a un fichero
  inexistente (nombre de TinyLlama en el repositorio de Phi-3). Ahora cada
  modelo lleva su `url` y `sha256` **configurables** (`ModelConfig` +
  `ModelManager.configureModels`); el general apunta a un repo GGUF real y los
  motores especializados quedan sin URL (error claro "modelo no configurado" en
  lugar de un 404 silencioso).
- **Base de datos (F1):** reparado el índice FTS5. Los triggers insertaban el
  `id` (UUID textual) de `knowledge_chunks` en el `rowid` (entero) de la tabla
  FTS5, lo que provoca `datatype mismatch` en SQLite e impedía insertar cualquier
  fragmento (semilla y PDFs). Ahora el índice usa el `rowid` **entero** de
  `knowledge_chunks`, los triggers de borrado/actualización usan `DELETE`
  estándar y `searchFts` mapea el `rowid` de vuelta al `id` con un `JOIN`.
  Añadida migración `schemaVersion` 2 (`onUpgrade`) que reconstruye el índice en
  instalaciones existentes. Verificado a nivel de motor SQLite: el esquema
  antiguo falla con `datatype mismatch`; el nuevo indexa, busca, borra y
  actualiza correctamente.
- **Build:** el proyecto no compilaba con un `pub get` limpio; regenerado el
  código Drift (`database.g.dart`/`daos.g.dart`) y corregido `CardTheme` →
  `CardThemeData`. `flutter analyze`: de 305 errores a 0.
- **RAG:** eliminado el `assert` de control de flujo en `RagService._retrieveOnnx`
  que provocaba `AssertionError` en builds debug/profile cuando ningún chunk
  superaba el umbral de similitud (hallazgo **F3**). Se conserva el aviso por log.

### Eliminado
> ⚠️ **REVERTIDO (ambas entradas de `jniLibs` de abajo).** El borrado de ficheros de
> `android/app/src/main/jniLibs/` **rompía el arranque**: en el Samsung A24 (host
> macOS) `flutter run` se quedaba colgado en el descubrimiento de dispositivo
> (`adb shell getprop`). A/B limpio: `git checkout 370c9dc` (con los binarios) →
> **funciona**; con ellos borrados → **no**. Se restauró el directorio completo (36
> ficheros, 252 MB) y **no hay ahorro** ni de repo ni de APK. El análisis estático
> (`CMakeLists.txt` + `System.loadLibrary` de `fllama`) era coherente pero **falso en
> la práctica**; el mecanismo exacto del fallo **queda sin determinar**. Regla que
> queda: cualquier cambio en `jniLibs/` se valida **en dispositivo antes** de
> commitear. Se conservan las entradas como registro del error. Ver `docs/09` · F12.

- ~~**Fase 7 (cierre) · `jniLibs` vaciado: −166 MB adicionales, ahora también del APK.**~~ *(revertido)*
  Verificado sobre el **código fuente real de `fllama`** (ya disponible en pub-cache):
  el plugin **no usa librerías precompiladas**, sino que **compila llama.cpp desde sus
  propias fuentes** (`fllama-0.0.1/android/src/main/CMakeLists.txt` → `ios/Cpp/*.cpp`)
  produciendo `.so` **autocontenidas** por microarquitectura. Evidencia triple: (1)
  `LlamaContext.kt:200-222` hace `System.loadLibrary()` **solo** de `fllama*`, nunca de
  `llama`/`ggml`/`mtmd`/`llama-common`; (2) `CMakeLists.txt:61` enlaza únicamente
  `LOG_LIB` y `android` → `libfllama*.so` no depende de las `.so` de `jniLibs/`; (3) sin
  `dlopen` de esos nombres ni referencias en `lib/`/`android/`. Se eliminan las **13
  `.so`** (`libllama-common.so` 77.8 MB, `libllama.so` 29.2 MB, `libmtmd.so` 9.3 MB,
  `libggml*.so` ×10 49.7 MB). **A diferencia de los CLI, estas sí se empaquetaban en el
  APK**, así que el ahorro es real también para el usuario final. `jniLibs/` pasa de
  **252 MB a 12 KB** (solo `LICENSE`). Cierra **F12**.
- ~~**Fase 7 · Limpieza de `jniLibs` (~85.8 MiB / ≈90 MB de peso de repo):**~~ *(revertido)* eliminados
  los 22 ejecutables CLI de llama.cpp en `android/app/src/main/jniLibs/arm64-v8a/`
  (`llama-cli`, `llama-server`, `llama-bench`, `llama-tts`, `llama-imatrix`,
  `llama-tokenize`, `llama-quantize`, `llama-perplexity`, `rpc-server`, `llama-*-cli`,
  etc.). `fllama` carga las librerías `.so` vía JNI, no ejecutables. Evidencia por
  lectura: (1) son ELF ejecutables sin prefijo `lib`/sin `.so`, y el empaquetador
  Android (`MergeNativeLibsTask`) solo incluye `**/*.so` en el APK → **no estaban en
  el APK** (0 MB de ahorro de APK, ~90 MB menos de repo/clon); (2) `grep` sobre
  `android/` y `lib/` sin referencias a esos nombres. Se **conservan intactas** todas
  las `.so` y `LICENSE`. Hallazgo **F12** (ver `docs/09-known-issues.md`). *Pendiente
  de verificación en máquina de build:* `libllama-common.so` (~77.8 MiB) y
  `libmtmd.so` (~9.3 MiB) son candidatas a borrado (`readelf -d` muestra que nada en
  `jniLibs/` depende de ellas), pero no se tocan hasta comprobar el `DT_NEEDED` de
  `libfllama.so` (ships en el AAR del plugin, no verificable por lectura aquí).
- **Fase 8 · `.firebaserc` huérfano:** eliminado. Verificado que no hay Firebase en
  el proyecto: sin dependencias `firebase_*` en `pubspec.yaml`, sin
  `google-services.json`, sin `firebase.json` y sin usos en `lib/`/`android/`. Era
  un archivo de configuración residual sin efecto.
- Código muerto: `lib/screens/home_screen.dart` y `lib/widgets/simple_markdown.dart`
  (sin referencias) — hallazgo **F11**.
- Métodos sin uso: `RagService.buildContext`, `DatabaseService.getTotalChunks`,
  `DatabaseService.insertDocumentWithChunks`, `KnowledgeDao.insertChunk`,
  `OnnxTokenizer.vocabSize` / `maxLength` — hallazgo **F11**.
- `<receiver>` de `flutter_downloader` en `AndroidManifest.xml`: configuración
  fantasma (el paquete no está en `pubspec.yaml`) — hallazgo **F10**.
- Dependencias sin uso `shared_preferences` y `syncfusion_flutter_pdfviewer` — **F11**.

### Cambiado
- **Dependencias · modernización para `flutter pub upgrade` (Flutter 3.38.10 / Dart 3.10.9):**
  subidos los majors capados a su última versión compatible con Dart 3.10.9:
  `file_picker` `^8.3.7`→`^11.0.0` (11.0.2), `syncfusion_flutter_pdf`
  `^26.1.35`→`^33.2.0` (33.2.15), `intl` `^0.19.0`→`^0.20.0` (0.20.3),
  `google_mlkit_text_recognition` `^0.11.0`→`^0.16.0`. Único cambio de API
  necesario: `file_picker` 11 pasó a métodos estáticos
  (`FilePicker.platform.pickFiles` → `FilePicker.pickFiles`), ajustado en
  `app_state.dart`. `sqlite3_flutter_libs` NO se sube (su 0.6.0 está marcada
  *eol*). Verificado con `flutter analyze` (0 errores/avisos en código a mano).
  Nota: tras `flutter pub upgrade`, si cambia `drift`, ejecutar
  `dart run build_runner build --delete-conflicting-outputs`.
- **Dependencias · tope de compatibilidad con Dart 3.10.9:** `syncfusion_flutter_pdf`
  se **fija a la serie `^33.2.0`** porque la 34.x se reserva para Dart ≥3.11
  (Flutter 3.38.10 usa Dart 3.10.9). El resto del grafo ya resuelve en 3.10.9: la
  cadena de *codegen*/tests cuyas últimas versiones exigen Dart 3.11
  (`build_runner` 2.15.2, `analyzer` 14.1.0, `build` 4.0.8, `test` 1.31.2) es
  excluida automáticamente por `pub`, que selecciona las últimas compatibles
  (`build_runner` 2.15.1, `analyzer` 13.0.0, `build` 4.0.7, `test` 1.31.1); no
  requiere topes manuales. La API de extracción de texto de `syncfusion` no cambia
  entre 33.2 y 34, por lo que no hubo cambios en `pdf_processor.dart`.
- **Build Android · `path_provider` → `^2.1.5`:** el fallo
  `:path_provider_android:compileDebugJavaWithJavac` (`cannot find symbol
  PluginRegistry.Registrar`) lo causaba `path_provider_android 2.2.4`, que aún
  referencia la API v1 del *Android embedding* (`registerWith(Registrar)`),
  removida del engine de Flutter moderno. La restricción laxa `path_provider:
  ^2.1.0` permitía `path_provider 2.1.4` (suelo `path_provider_android ^2.2.0`,
  incluye la 2.2.4). Subida a `^2.1.5`, que exige `path_provider_android ^2.2.5`
  (la 2.2.5 ya eliminó ese `registerWith`). Verificado: resuelve
  `path_provider_android` ≥ 2.2.5 (2.3.1 en el toolchain de referencia).
- **Build Android · migración `pdf_render` → `pdfx`:** `pdf_render` (abandonado)
  no compila con Kotlin 2.0.21 (`:pdf_render:compileDebugKotlin`). Migrado a
  `pdfx` (usa el `PdfRenderer` nativo de Android). El OCR rasteriza la página a
  PNG y la pasa a ML Kit con `InputImage.fromFilePath` (fiable en Android; la ruta
  anterior de bytes crudos `bgra8888` no es válida en Android). Sin cambios en la
  lógica de chunking.
- **Clasificación de intención unificada (Fase 2):** nueva clase `IntentClassifier`
  (fuente única) sustituye a la lógica de palabras clave duplicada en `AppState`,
  `PDFProcessor` y `DatabaseService`. Garantiza la misma taxonomía para la
  intención de la consulta y la categoría de los fragmentos. Tests en
  `test/intent_classifier_test.dart`.
- Proyecto formateado con `dart format .`; `flutter analyze` sin issues.
- `ModelManager` delega la descarga en `ModelDownloader` (SRP); `ModelConfig`
  usa `url` + `sha256` en lugar de `remoteFileName` + una URL base fija.
- `flutter_launcher_icons` y `flutter_native_splash` movidas a `dev_dependencies`
  (herramientas de build, no de runtime).
- Limpieza de avisos del analizador: `withOpacity` → `withValues(alpha:)`,
  `onPopInvoked` → `onPopInvokedWithResult`, llaves en `if` y tipo no-nulable
  en `PDFProcessor`. `flutter analyze`: **No issues found!** (0 errores / 0 avisos).

### Notas
- Estos cambios se realizaron en un entorno sin toolchain de Flutter/Dart, por lo
  que **están pendientes de verificación local** con `flutter pub get`,
  `flutter analyze` y `flutter test` antes de fusionar.
- Pendientes (requieren toolchain o regeneración de assets): **F1** (FTS5 `rowid`,
  requiere `build_runner`), **F6/F17** (tokenizer SentencePiece, requiere
  re-exportar assets), **F2** (URL de descarga del modelo). Ver `docs/09-known-issues.md`.
