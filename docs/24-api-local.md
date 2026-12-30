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
  `max_tokens` y `max_completion_tokens`. `response_format` solo se le pide al modelo: no
  se obliga la forma de la respuesta.
- Dos peticiones a la vez esperan su turno. Si el programa se desconecta, el modelo para.

**Las herramientas las ejecuta el programa conectado**, con sus permisos. Intelligence solo
devuelve lo que pide el modelo.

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
