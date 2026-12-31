# 11 · Reglas de desarrollo

Las obligatorias están en `CLAUDE.md`. Aquí, cómo se trabaja.

## Convenciones

- Comentarios e interfaz en español. Un comentario dice por qué, no qué.
- `Logger('Clase')`, nunca `print`. Sin textos de la persona en el registro de lo que use la red.
- Colores de `AppColors`; no dentro de un `const`, porque cambian con el tema.
- Servicios compartidos: `static final instance` y constructor privado.
- Lo que depende de la plataforma, en `_io` / `_web` / `_stub` con la misma interfaz.
- `assert` no controla nada: en la versión publicada desaparece.

## Antes de entregar

```bash
flutter analyze      # 0 avisos
flutter test
```

| Si tocas | Además |
|---|---|
| `lib/services/database/` | Regenerar Drift. Cambiar el esquema pide subir `schemaVersion`, un paso en `onUpgrade` y una prueba con una base antigua |
| El agente de Code | `tool/banco_code.py` antes y después (reglas en `30`) |
| La búsqueda en documentos | `test/rag_eval/` antes y después (`21`) |
| `web/wllama_glue.js`, `web/wllama/` | `bash scripts/e2e_web.sh` |
| Algo de la web | Compilar con `scripts/build_web.sh` y abrirlo **también en debug** |
| `packages/vierordt_llm/src/` | Sus pruebas con un modelo real (`README.md` del paquete) |
| Un lenguaje de Code | Su caso en `test/lenguajes_test.dart` |

## Pruebas

- La lógica va fuera de los widgets, para probarla sin pantalla.
- Un fallo se arregla con una prueba que falle sin el arreglo.
- Se prueban también los fallos: disco lleno, archivo cambiado por fuera, respuesta cortada, cancelar a medias.
- No se afloja una prueba para que pase. Si el comportamiento cambió a propósito, se dice.

## Datos de la persona

Las conversaciones y la traza de cada respuesta (`AuditLogs`) se guardan sin cifrar en el
dispositivo (`09`, F15). No salen de él ni se escriben en el registro.
