# Intelligence Code 2.0 · guía de uso

## Probar sin tocar el original

1. Abre un proyecto en Code y pulsa el icono de ajustes del agente. En **Impacto y rendimiento** se ven los importadores de la pestaña activa y los archivos modificados. La consola admite `doctor`, `impact ruta`, `review` y `metrics`.
2. Escribe `snapshot antes` para conservar el parche actual en memoria. Crea hasta ocho variantes y consulta `snapshots`. Con `restore antes` vuelves a esa versión y se invalida la verificación. Puedes deshacerlo. `forget antes` elimina ese punto. Se pierden al cerrar el proyecto, al guardar en disco o al recargar.
3. Abre **Cola de tareas**, añade objetivos concretos y pulsa **Ejecutar en orden**. También puedes usar `queue add Corrige la prueba en @src/precio.js`, `queue`, `queue run` y `queue drop`. Hasta doce objetivos. Las tareas usan el modo Programar. Mantén la aplicación abierta.
4. Cada paso declarado verificado se vuelve a probar. El análisis estático adicional es opcional y, si se exige, su ausencia pausa la cola. Una edición simultánea, cancelación, duda, fallo o pérdida de persistencia también la pausa. Revisa el parche parcial antes de reintentar o quitar el primer paso. No se guarda en disco, se publica ni se hace commit automáticamente.
5. Los pendientes se guardan con la sesión. Tras una interrupción se requiere iniciar la cola manualmente. Un corte durante el guardado puede dejar el último paso pendiente. Empezar otra sesión vacía la cola. Una carpeta recuperada de disco requiere verificar de nuevo.

## Herramientas y límites

- En Linux con Bubblewrap usa `git branches` o `git worktree list`. La orden manual `git worktree add experimento` escribe un checkout real separado bajo una carpeta oculta del proyecto, desde el HEAD confirmado y sin rama. La consola muestra su ruta. No incluye modificaciones sin confirmar ni copia dependencias instaladas. El agente no tiene esta orden. Abre la nueva carpeta para editarla. Para administrar un checkout enlazado usa Git desde la carpeta principal.
- El modelo puede usar `impact` y un campo `symbol` en las acciones `replace` o en cambios de `batch`. Con ancla se exige un símbolo único y texto literal dentro de la cabecera o cuerpo indentado. Los resultados se revisan antes de aplicar el lote. El mapa rastrea hasta cuatro saltos y 24 rutas por archivo. El índice usa patrones de declaraciones e importaciones y omite referencias dinámicas. No sustituye al compilador.
- En tareas de un único archivo corto nombrado explícitamente, tras dos rondas sin avance el editor pide un solo bloque de código. Si el modelo insiste en usar JSON, se admite una única edición explícita del mismo archivo. No acepta órdenes para operar sobre otra ruta y mantiene la revisión habitual.
- Si una prueba falla con valor esperado y obtenido, el agente busca un único retorno entero literal en el archivo nombrado. Contrasta la expectativa con una prueba preexistente, revisa el cambio y ejecuta la suite. Ante fallo descarta la hipótesis. Las exigencias adicionales pueden quedar sin demostrar.
- La memoria opcional recupera una petición anterior por coincidencias léxicas. La caché de respuesta solo considera una entrada idéntica a temperatura cero dentro de la tarea. El contador de prefijos KV aparece cuando lo aporta el motor nativo. Los caracteres no equivalen a tokens. Los especialistas reciben extractos del parche y el revisor de compatibilidad recibe rutas de impacto.
- Las llamadas MCP manuales requieren permiso individual y comprobación básica de argumentos. La cola no abre servidores. La terminal sigue usando órdenes delimitadas. Las pruebas dependen de los ejecutores instalados. La web no ejecuta un SDK Flutter local por abrir un ZIP.
- El índice conserva sus presupuestos de memoria. En la web se selecciona un subconjunto cuando las fuentes superan 5000 archivos o 64 MB. No hay garantía de tamaño ilimitado.

## Navegación con Dart

Abre una carpeta Dart o Flutter en Linux con Bubblewrap y el SDK local. En el editor, pulsa F12 sobre una llamada para ir a la definición. Prueba también `definition lib/main.dart:12:9` o `references lib/main.dart:12:9` en la consola. Las líneas y columnas comienzan en uno. Las columnas cuentan unidades UTF-16. Solo se muestran ubicaciones que existen en la copia, hasta 40 por consulta.

En una pregunta o un encargo puedes indicar una posición exacta, por ejemplo `Explica @lib/main.dart:12:9`. Si el SDK identifica una definición del proyecto, el agente recibe su ruta, posición y línea. Los intervalos `@ruta:10-20` conservan su comportamiento. El servidor de lenguaje se inicia por consulta sobre una copia temporal sin red. Puede tardar en proyectos grandes. Si no hay un SDK compatible, F12 conserva la búsqueda por nombre.

## Medición reproducible

`flutter test test/matriz_code_test.dart` comprueba 300 contratos con acciones de referencia y rechazo de cambios ajenos. Son variantes parametrizadas de nueve familias. No mide aciertos de un modelo. El juez exige equivalencia textual salvo fin de línea y espacios finales, y puede rechazar soluciones semánticamente equivalentes. Las tareas largas cubren seis archivos, sin simular jornadas enteras.

Para evaluar inferencia prepara el entorno de la tarea agent-gguf de CI (Dart, Node 22, node-llama-cpp 3 y un GGUF ChatML local). Desde la raíz:

```sh
CODE_MATRIX=consulta-7,python-6,correccion-9,flutter-3,web-4 bash scripts/agent_gguf.sh /ruta/modelo.gguf
CODE_MATRIX=all bash scripts/agent_gguf.sh /ruta/modelo.gguf
CODE_MATRIX=all CODE_SHARD=1/10 bash scripts/agent_gguf.sh /ruta/modelo.gguf
```

También puedes ejecutar el flujo **Banco GGUF local** manualmente o sincronizar una PR del mismo repositorio con el prefijo `[banco]` en el título. Son diez lotes por tamaño. Cada lote guarda sus resultados, verifica el número de casos y falla ante errores de ejecución. `CODE_REPORT_ONLY=1` permite medir desaciertos de los modelos sin confundirlos con fallos del banco. El marcador de éxito del flujo no mide precisión.

El modelo solo recibe el proyecto inicial y el objetivo. El evaluador compara la copia final, sin enviar el resultado de referencia al modelo. Se puede elegir una familia o varios identificadores. Cada línea CODE_MATRIX registra identificador, éxito, llamadas y tiempo. La ejecución completa puede tardar horas en CPU. El tiempo de cinco minutos por caso se comprueba entre operaciones. En CI se mide una muestra fija y una reparación Dart con prueba real y comparación exacta.

La base de comparación de la PR es el commit 6f878b3. En el fallo inyectado de Linux, ambos Qwen2.5 Instruct Q4_K_M a 4096 tokens hicieron cinco llamadas sin resolverlo por la ruta TareaCode. Este ensayo aislado no establece equivalencia con otros agentes ni representa la precisión global.

## Renombrar en la copia local

En Programar escribe `Renombra aforo por cupo en @datos/limites.ts y @ui/control.ts`. Code puede resolverlo sin solicitar tokens. Admite de dos a doce módulos planos .js, .mjs o .ts con una constante exportada e importaciones directas por ruta relativa con extensión. Las declaraciones deben ocupar una línea y terminar en punto y coma. El agente conserva los comentarios y las cadenas. Las pruebas o la comprobación disponible se ejecutan sobre la copia. Una regresión descarta el lote conservando las ediciones manuales.

La ruta rápida se limita a identificadores sencillos y módulos pequeños. Admite importaciones con alias explícito. Al renombrar `aforo` a `cupo`, `import { aforo as limite }` pasa a `import { cupo as limite }`. El uso local de `limite` se conserva, incluso si hay otra constante local llamada `aforo`. No resuelve ámbitos anidados, plantillas, importaciones dinámicas ni referencias fuera del proyecto abierto. Las colisiones y posibles referencias adicionales requieren revisión. Los encargos más complejos siguen el flujo del modelo. Las 40 variantes de renombrado del banco se usan como pruebas de regresión desde esta revisión, no como evaluación independiente.

## Comparación del agente

En una PR del mismo repositorio, el prefijo temporal `[real]` al subir un commit ejecuta la CLI de la base y la de la candidata sobre las mismas tareas con las mismas pruebas reservadas. El prefijo `[banco]` activa los 300 contratos por modelo. El éxito del flujo de medición indica que terminó la ejecución. Revisa los aciertos en los registros. Las variantes sintéticas comparan texto y pueden penalizar soluciones funcionalmente equivalentes.

## Python y TypeScript en Linux

En una carpeta local aislada con Bubblewrap, F12, el agente y la terminal pueden consultar la copia de trabajo sin guardar. En Debian y Ubuntu los paquetes del sistema son python3-jedi para Python y nodejs con node-typescript para TypeScript. La aplicación no instala dependencias ni necesita servicios externos.

Usa `definition uso.py:3:15` sobre un identificador o `references src/precio.ts:1:17` sobre su declaración. Las coordenadas empiezan en uno y las columnas cuentan unidades UTF-16. Los resultados están limitados a 40 posiciones de archivos de la copia.

Jedi busca módulos desde la raíz del proyecto. TypeScript admite .ts y .tsx con resolución Node y sin bibliotecas globales, complementos ni configuración de tsconfig. No se garantiza resolución de alias de rutas, paquetes externos ni importaciones dinámicas. Si faltan los analizadores se conserva el índice local y se puede usar `refs precio`.

Consulta los [resultados de la evaluación de RC2](28-code-evaluacion.md) y sus límites.
