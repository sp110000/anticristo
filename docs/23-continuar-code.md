# Continuar Anticristo Code

Estado de la rama `claude/code-estudio` (1.7.0, PR sin fusionar). Uso:
[anticristo-code.md](anticristo-code.md).

> Fusionar en `main` **publica**: `release.yml` crea la release y `pages.yml`
> actualiza la web. Hazlo solo con permiso expreso del propietario.

## Dónde está cada cosa

| Qué | Archivo |
|---|---|
| Flujo del agente (plan, edición, pruebas, repaso) | `lib/services/code/tarea_code.dart` |
| Leer acciones del modelo y cortar bucles | `lib/services/code/accion_modelo.dart` |
| Colocar código parcial en su archivo | `lib/services/code/injerto.dart` |
| Qué pruebas se ejecutan y con qué orden | `lib/services/code/herramientas_proyecto.dart` |
| Aislamiento en Linux | `lib/services/code/repository_io.dart` |
| Archivos incluidos y secretos excluidos | `lib/services/code/filtro_fuentes.dart` |
| Estado de la pantalla y sesión guardada | `lib/services/code/estudio.dart` |
| Plantillas de familias desconocidas | `lib/services/mini_jinja.dart`, `plantilla_jinja.dart` |
| JavaScript sin Node | `packages/anticristo_js`, `lib/services/code/suite_js.dart` |

La suite de JavaScript está en `tool/code_web/suite.js`. Tras tocar
`tool/code_web/`, ejecuta `bash scripts/vendor_code_web.sh`.

## Medidas

Contenedor Linux de 4 vCPU y 15 GB, sin GPU y sin red. Doce encargos de
`tool/banco_code.py`, juzgados con pruebas reservadas que el modelo no ve.

RESULTADOS

## Reproducir

```sh
python3 tool/banco_code.py anticristo-code medidas.json modelo.gguf --segundos 600
python3 tool/autorreparar.py anticristo-code modelo.gguf informe.json
python3 tool/acceptance_linux16.py anticristo-code modelo.gguf task
```

`ANTICRISTO_TRACE=archivo` guarda cada petición y respuesta del modelo. La
traza contiene el código del proyecto: no la compartas.

## Pendiente

PENDIENTE
