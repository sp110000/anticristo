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

1. **Code con archivos largos y modelos pequeños.** Cambiar solo la función afectada en vez del archivo.
   Con fallos reales de bibliotecas ajenas resuelve 1 de 36, igual que OpenCode (`23`). Además, menos tiempo cuando el modelo repite la misma respuesta, y
   comprobar también cambios en varios archivos (V4 de `30`). Medido antes y después.
2. **Terminal en Windows y macOS.** Editar y revisar primero; ejecutar pruebas solo donde el
   aislamiento esté comprobado.
3. **iOS.** Pasar de `fllama` a `vierordt_llm` para tener los mismos modelos y herramientas.
4. **Cifrar la base de datos** (F15), sin que perder la clave signifique perder las conversaciones.
5. **Hojas de cálculo y Documentos** (`32`): varias hojas, gráficos y ordenar; imágenes en los documentos.
6. **Dividir** `Estudio`, `AppState` y `ModelManager` cuando se vaya a trabajar en ellos.

## Decidido que no, por ahora

- Usar el modelo de otro equipo (`26`) y mover máquinas reales (`27`): hechos hasta donde dice
  su documento y apagados hasta que el propietario lo pida.
- Imágenes con servicios de fuera (`31`).
- Contenido médico, legal o financiero en el núcleo. Podría volver como paquete aparte.
