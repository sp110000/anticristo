# 00 · Visión general

**LILI** es una app de IA que funciona en el dispositivo de la persona: programa,
conversa e investiga con modelos abiertos en formato GGUF. Con el modelo descargado no
necesita internet. Un solo código en Flutter para Android, web, Windows y Linux; macOS
compila y se prueba en la CI, pero no se publica; iOS compila con otro motor y tampoco.

La versión está en `lib/app_version.dart`, y qué cambió en cada una, en `CHANGELOG.md`.

## Qué hace

| Parte | Qué es | Detalle |
|---|---|---|
| Chat | Conversación con el modelo, con memoria y herramientas exactas (cuentas, fechas) | `05` |
| Code | Agente que edita un proyecto en una copia, lo prueba y espera a que la persona acepte. También como orden de terminal, `lili-code` | `lili-code.md`, `23` |
| Fuentes | Preguntas sobre documentos propios, con citas que abren la página | `04` |
| Internet | Búsqueda apagada por defecto; la persona aprueba cada texto que sale | `lib/services/internet/` |
| Imágenes | Crear y retocar, en Windows y Linux | `31` |
| API local | El modelo, para otros programas del mismo equipo | `24` |

Apagado y sin publicar: usar el modelo de otro equipo (`26`) y el control de máquinas en
simulador (`27`).

## Con qué está hecho

| Pieza | Tecnología |
|---|---|
| Interfaz y estado | Flutter 3.38.10, Material 3, `provider` |
| Motor en Android, Windows, Linux y macOS | llama.cpp, dentro de `packages/lili_llm` |
| Motor web | wllama (llama.cpp en WebAssembly), `web/wllama/` |
| Motor iOS | `fllama`, copiado en `third_party/fllama` |
| Base de datos | Drift sobre SQLite, con búsqueda FTS5 |
| Búsqueda por significado | multilingual-e5-small o EmbeddingGemma, en GGUF y con el mismo motor |
| Leer imágenes | PaddleOCR-VL en GGUF, opcional; si no, ML Kit en Android e iOS y Tesseract en la web |
| Crear imágenes | stable-diffusion.cpp sobre el mismo ggml |
| JavaScript aislado | QuickJS (`packages/lili_js`) |
| Lectura de PDF | `packages/lili_pdf` (Rust); pdf.js en web; syncfusion en iOS |

Las versiones exactas están en `pubspec.lock`, que se versiona.

## Lo que no hace

No tiene cuentas ni telemetría. No simula respuestas: sin modelo, lo dice. No lleva
contenido médico, legal ni financiero en el prompt.
