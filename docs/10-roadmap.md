# 10 · Lo que falta

Lo hecho está en `CHANGELOG.md`; los fallos abiertos, en `09-known-issues.md`.

## Necesita al propietario

| Qué | Por qué |
|---|---|
| Clave de firma de Android | Sin ella, cada versión obliga a desinstalar la anterior y se pierden los datos (S3) |
| Certificado para Windows | Quita el aviso de SmartScreen (S2) |
| Probar en equipos reales | Tarjetas gráficas, voz, teléfono en segundo plano y Mac (V1, D1) |
| Abrir los archivos creados con otros programas de oficina | Aquí solo se han probado con LibreOffice (`32`) |
| Publicar en macOS | Pide una cuenta de desarrollador de Apple |

## Siguiente trabajo

1. **Code con fallos reales de proyectos ajenos.** Ya cambia solo las líneas afectadas y resuelve 5 de 36, antes
   0 (`23`); en archivos de más de mil líneas, ninguno. Medir con encargos nuevos, no con los usados al hacerlo, y
   comprobar también cambios en varios archivos (V4 de `30`). Medido antes y después.
2. **iOS.** Pasar de `fllama` a `lili_llm` para tener los mismos modelos y herramientas.
3. **Dividir** `Estudio`, `AppState` y `ModelManager` cuando se vaya a trabajar en ellos.

## Decidido que no, por ahora

- Usar el modelo de otro equipo (`26`) y mover máquinas reales (`27`): hechos hasta donde dice
  su documento y apagados hasta que el propietario lo pida.
- Imágenes con servicios de fuera (`31`).
- Contenido médico, legal o financiero en el núcleo. Podría volver como paquete aparte.
