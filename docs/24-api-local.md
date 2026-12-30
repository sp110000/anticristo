# API local

Intelligence puede prestar su modelo a otros programas del mismo equipo (Cline, Continue,
OpenCode o cualquiera que hable con la API de OpenAI). Está apagada hasta que la activas.

| Dónde | Cómo se abre |
| --- | --- |
| App de escritorio | Ajustes → servidor local. Usa el modelo cargado en la app |
| Terminal (Linux) | `intelligence-code serve <modelo.gguf> [puerto]` |

- Dirección: `http://127.0.0.1:8765/v1`
- Clave: la que enseña Ajustes o la terminal (`ANTICRISTO_TOKEN` la fija)
- Modelo: `vierordt`

En la terminal, `ANTICRISTO_CTX` cambia la ventana (16384 tokens si no se dice). Los
agentes externos mandan instrucciones de miles de tokens: con menos de 16384 suelen
quedarse sin sitio.

## Qué admite

- `GET /v1/models`, `POST /v1/chat/completions` y `POST /v1/responses`, con `stream` y sin él.
- `usage` en cada respuesta (en flujo, si se pide con `stream_options`).
- `tools` y `tool_choice`, `response_format`, `temperature`, `top_p`, `seed`, `stop`,
  `max_tokens` y `max_completion_tokens`.
- Dos peticiones a la vez esperan su turno. Si el programa se desconecta, el modelo para.

**Las herramientas las ejecuta el programa conectado**, con sus permisos. Intelligence solo
devuelve lo que pide el modelo.

## Cada modelo, en su formato

Cada familia aprendió a pedir herramientas a su manera: Qwen2.5 con JSON, Qwen3.5 con
etiquetas, Gemma 4 con marcas propias. En Android, Windows, Linux y macOS el servidor le
pasa la petición al motor sin traducir (`vllm_chat`, `src/conversacion.cpp`), y allí:

- la plantilla del propio modelo escribe el prompt, con las herramientas donde las espera;
- una gramática hace que la llamada sea válida: nombre que existe y argumentos del esquema;
- con `tool_choice: required` la llamada empieza ya. Sin eso, un modelo pequeño escribía
  texto hasta agotar los tokens;
- `response_format` obliga la forma de la respuesta (si no se piden también herramientas);
- lo que viene de la persona o de un archivo es solo texto: un archivo que contenga
  `<|im_end|>` no puede cerrar el turno ni hacerse pasar por el sistema.

Si la plantilla del modelo no admite herramientas, y siempre en iOS, se usa el formato de
Hermes, igual para todos. El registro lo dice: «sin formato propio de herramientas».

El modelo no razona antes de contestar salvo que se pida con
`"chat_template_kwargs": {"enable_thinking": true}`: sin tarjeta gráfica son minutos.

Probado con Qwen3.5 0.8B, Qwen2.5 Coder 1.5B y Gemma 4 E2B
(`packages/vierordt_llm/test/conversacion_e2e_test.dart`). Y dentro de OpenCode 1.19.6 con
Qwen3.5 0.8B, el mismo encargo y 100 segundos: antes no llegó a usar ninguna herramienta;
ahora once, entre órdenes, lecturas y una edición. Eso mide la conexión: un modelo tan pequeño
no termina el encargo.

## Codex

Codex solo habla con `/v1/responses`. En `~/.codex/config.toml`:

```toml
model = "vierordt"
model_provider = "intelligence"
model_context_window = 16384
web_search = "disabled"

[model_providers.intelligence]
name = "Intelligence"
base_url = "http://127.0.0.1:8765/v1"
env_key = "INTELLIGENCE_TOKEN"
wire_api = "responses"
```

y `INTELLIGENCE_TOKEN=<clave> codex`. Probado con Codex 0.180.0: pide una orden, recibe su
resultado y termina. La prueba usa respuestas fijas, así que mide la conexión, no lo bien que
trabaja un modelo pequeño dentro de Codex: sus instrucciones ocupan unos 35 000 caracteres.

El servidor no guarda conversaciones. Codex manda todo cada vez; a un programa que use
`previous_response_id` se le contesta con un error que lo explica. Las herramientas que
ejecutaría el servidor (`web_search`…) no se le ofrecen al modelo.

## Protecciones

Escucha solo en `127.0.0.1`, exige la clave, y rechaza las peticiones con cabecera
`Origin` (páginas web) o con un `Host` que no sea de este equipo.

## Código

| Archivo | Qué hace |
| --- | --- |
| `lib/services/server/servidor_openai.dart` | El servidor, sin Flutter |
| `lib/services/server/local_api_server_io.dart` | Lo une a la app y guarda la clave |
| `lib/services/server/api_openai.dart` | Mensajes, herramientas y parámetros |
| `lib/services/server/api_respuestas.dart` | `/v1/responses`: la traduce a la de chat y cuenta sus eventos |
| `lib/services/server/formatos_api.dart` | Cómo se cuenta una generación en cada API |
| `test/local_api_server_test.dart` | Pruebas |
