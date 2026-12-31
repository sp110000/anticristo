# 05 · Modelos y generación

## Quién hace qué

| Pieza | Responsabilidad |
|---|---|
| `ModelManager` | Biblioteca, descarga, carga y descarga de memoria |
| `ModelCatalog` | Modelos recomendados, con dirección, tamaño y SHA-256 comprobados |
| `ModelStore` | Dónde se guardan: carpeta de la app, u OPFS en la web |
| `InferenceEngine` | Interfaz común de los motores |
| `GenerationCoordinator` | Una generación por contexto, con límites de tiempo y parada |
| `ContextPolicy` | Tamaño de la ventana y cómo se reparte |
| `PromptBuilder`, `chat_template.dart` | El prompt, en el formato de cada familia de modelos |
| `LLMEngine` | Instrucciones y contexto del chat |

## Motores

`createInferenceEngine()` elige uno al compilar: `LlamaCppEngine` (Android, Windows, Linux
y macOS), `FllamaEngine` (iOS) o `WebLlamaEngine` (navegador). Un motor que no sabe hacer
algo de `GenerationOptions` lo ignora.

Lo que solo tiene `LlamaCppEngine`: varias respuestas a la vez (`VariasRespuestas`),
gramáticas que cambian durante la respuesta y el formato de herramientas propio de cada
modelo (`ConversacionNativa`).

Dart solo conoce `packages/vierordt_llm/src/vierordt_llm.h`. Cómo se actualiza llama.cpp:
`packages/vierordt_llm/README.md`.

## De dónde sale un modelo

- **Catálogo.** Según la memoria del equipo se recomienda uno. La descarga se reanuda y
  comprueba el SHA-256 antes de darla por buena.
- **Archivo propio.** Se copia por trozos, sin cargarlo entero. Se rechaza si no empieza por `GGUF`.

Al cargarlo se detecta su formato de conversación: la plantilla del propio archivo, luego
su nombre y, si no, ChatML.

## Ventana

`ContextPolicy.elegir` toma la mayor que cabe en memoria con ese modelo: hasta 32 768
tokens en el ordenador y 8 192 en el teléfono, con un mínimo de 2 048. La persona puede
fijar otra en Ajustes. Se guarda sitio para la respuesta y el resto se reparte entre
documentos e historial; los turnos más antiguos salen primero.

## Tiempos

El primer token no llega hasta que se ha leído el prompt entero, así que hay dos límites:
180 s para el primero y 45 s entre uno y otro (15 y 2 minutos en la web). Cada petición
deja una traza `[GEN#n]`; cómo leerla está en `CLAUDE.md` y `14-informe-timeout-generacion.md`.

## Memoria

El modelo se suelta tras diez minutos sin uso si no es el principal, cuando el sistema
avisa de que falta memoria y al pasar la app a segundo plano. En Android, una tarea en
curso lo mantiene con un aviso (`TrabajoEnCurso`).

## Añadir

- **Un modelo al catálogo:** `ModelCatalog.bundled`, con tamaño y SHA-256 comprobados y una
  arquitectura que entiendan los motores donde se ofrezca.
- **Una familia nueva:** valor en `ChatTemplate`, su rama en `formatChat`, su detección y
  sus fines de turno en `allStopSequences`, con pruebas.
