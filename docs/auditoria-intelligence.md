# Auditoría de Intelligence · PR 34

La rama claude/macos partió de main 1.13.0 (b5a8f1e). El cambio de marca conserva las rutas de datos y los identificadores internos. El origen web sí cambia, por lo que conviene mantener acceso al anterior para exportar chats y probar el catálogo antiguo antes del corte. Véase docs/29-mudanza-dominio.md.

## Evidencia

- [CI original](https://github.com/sp110000/anticristo/actions/runs/52022960513) de 6685bcb. Fallaron los tres trabajos activos.
- fefdf85 prepara QuickJS, añade las gramáticas a la copia aislada y adapta la navegación web al panel persistente.
- df1d4e3 corrige la compatibilidad del generador Java, usa el Dart incluido en Flutter para evitar escrituras en el SDK, detecta la disponibilidad de JavaScript y sincroniza la lista tras cerrar el visor.
- [CI de df1d4e3](https://github.com/sp110000/anticristo/actions/runs/52029320203). Suite general con 646 aprobadas y 56 omitidas. Pasaron Chromium y Bubblewrap. El trabajo condicional Qwen2.5 no se activa en esta rama.
- [Banco reproducible](https://github.com/sp110000/anticristo/actions/runs/52028743648) en 0b95405. Compara b5a8f1e con fefdf85, anterior al segundo ajuste. Cada CLI carga su propia biblioteca nativa por el cambio de ABI. Se usó el mismo evaluador y Qwen3.5 4B Q4_K_M, 900 s por encargo, sin red durante la ejecución. Una pasada por tarea en máquinas de GitHub. Solo proyectos existentes. No mide creación de apps Flutter ni permite extrapolar a otros modelos.

## Resultado

Ambas versiones resolvieron 18 de 22. La mediana pasó de 262,7 a 324,0 s y la suma de tiempos de 6724,8 a 8359,3 s (+24,3 %). Los máximos registrados de RAM fueron 4670 y 6126 MB. El agente declaró verificado un caso antes y ninguno después. No hubo falsos verificados. El veredicto externo exige pruebas originales y reservadas.

|Tarea|1.13.0|s|Intelligence|s|
|---|---|---:|---|---:|
|dart-reservas|ok|98.7|ok|83.7|
|go-intervalos|ok|249.4|ok|272.3|
|js-cache|fallan las originales|571.8|fallan las reservadas|699.9|
|js-config|ok|210.6|ok|183.5|
|js-contactos|ok|339.8|ok|334.7|
|js-descuento|ok|322.7|ok|476.2|
|js-duracion|ok|608.2|tiempo agotado|900.1|
|js-iniciales|ok|403.8|ok|319.4|
|js-paginas|ok|225.6|ok|275.9|
|js-precio|fallan las reservadas|304.7|fallan las reservadas|502.9|
|js-rangos|ok|310.4|ok|251.1|
|js-tildes|ok|617.1|fallan las reservadas|353.4|
|py-agrupa|ok|252.9|ok|426.2|
|py-carrito|ok|194.8|ok|279.1|
|py-csv|fallan las reservadas|226.2|ok|192.2|
|py-factura|ok|184.5|ok|292.2|
|py-horas|ok|269.1|ok|291.9|
|py-mediana|ok|358.8|ok|774.2|
|py-palabras|ok|256.3|ok|328.5|
|rb-slug|ok|177.5|ok|215.7|
|rb-telefono|fallan las reservadas|404|ok|364.7|
|rust-pila|ok|137.9|ok|541.5|

## Decisión técnica

Mantener el PR abierto. Repetir js-tildes y js-duracion en la revisión final, registrar el coste por fase y revisar el límite de tiempo antes de aumentar el número de candidatos. Añadir regresiones independientes para js-precio y js-cache sin revelar las pruebas reservadas al modelo. El empate no demuestra una mejora y una sola pasada no establece la causa del aumento de tiempo.
