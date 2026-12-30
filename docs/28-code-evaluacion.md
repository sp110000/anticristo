# Intelligence Code 2.0 · resultados del banco

Medición de la revisión [7dbc686](https://github.com/sp110000/intelligence/commit/7dbc6863c2c985f62f5f7222ccb760d65cabd395) en CPU con Qwen2.5 Instruct GGUF Q4_K_M. Los [datos por caso](code-rc2.csv) incluyen 600 ejecuciones de [la ruta normal](https://github.com/sp110000/intelligence/actions/runs/52676124448) y 80 del [experimento adicional](https://github.com/sp110000/intelligence/actions/runs/52676543185). La segunda serie desactiva únicamente el reconocimiento de la petición de renombrado en la copia de CI. El juez compara el conjunto de archivos y el texto final normalizado. En consultas exige el dato y la ausencia de cambios.

| Familia | Casos | 1.5B | 3B |
| --- | ---: | ---: | ---: |
| correccion | 60 | 60 | 47 |
| funcion | 50 | 1 | 26 |
| refactor | 40 | 40 | 40 |
| consulta | 40 | 40 | 40 |
| flutter | 30 | 29 | 30 |
| web | 30 | 24 | 30 |
| python | 20 | 20 | 19 |
| recuperacion | 15 | 15 | 15 |
| larga | 15 | 11 | 0 |
| Total | 300 | 240 | 247 |

## Cómo interpretar el resultado

- Ruta normal con las optimizaciones de Code. 240/300 (80 %) y 247/300 (82,3 %). Ambos resolvieron los 40 renombrados sin llamadas al modelo. Se contabilizaron 738 y 751 llamadas en total.
- Para exigir inferencia en los 300 casos de cada modelo, usar las 260 filas normales con llamadas positivas y las 40 filas sin atajo. Los 300 identificadores son únicos por modelo. Resultado de 200/300 y 207/300, con 862 y 908 llamadas respectivamente. Los renombrados sin atajo dieron 0/40 con ambos modelos.
- Los contratos son variaciones sintéticas de nueve familias. Una solución funcional puede diferir en comillas, espacios o redacción y fallar. Los 40 renombrados ya eran pruebas de regresión conocidas. Esta medición no demuestra rendimiento sobre tareas inéditas ni equivalencia con otros agentes.
- 1.5B solo cumplió 1/50 contratos de creación de función. 3B falló los 15 cambios de seis archivos y en 14 escenarios generó archivos inesperados con el prefijo de ejemplo `ruta/`. Se añadió protección posterior contra ese prefijo. El resultado histórico se conserva sin atribuir aciertos a esa corrección.
- Las pruebas posteriores de Python y TypeScript usan proyectos locales. El banco sintético en memoria no ejercita los analizadores instalados. Los tiempos en milisegundos incluyen procesamiento del agente y dependen del ejecutor.
