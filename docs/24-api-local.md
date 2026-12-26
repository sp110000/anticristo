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

- `GET /v1/models` y `POST /v1/chat/completions`, con `stream` y sin él.
- `tools` y `tool_choice`, `response_format`, `temperature`, `top_p`, `seed`, `stop`,
  `max_tokens` y `max_completion_tokens`. `response_format` solo se le pide al modelo: no
  se obliga la forma de la respuesta.
- Dos peticiones a la vez esperan su turno. Si el programa se desconecta, el modelo para.

**Las herramientas las ejecuta el programa conectado**, con sus permisos. Intelligence solo
devuelve lo que pide el modelo.

## Protecciones

Escucha solo en `127.0.0.1`, exige la clave, y rechaza las peticiones con cabecera
`Origin` (páginas web) o con un `Host` que no sea de este equipo.

## Código

| Archivo | Qué hace |
| --- | --- |
| `lib/services/server/servidor_openai.dart` | El servidor, sin Flutter |
| `lib/services/server/local_api_server_io.dart` | Lo une a la app y guarda la clave |
| `lib/services/server/api_openai.dart` | Mensajes, herramientas y parámetros |
| `test/local_api_server_test.dart` | Pruebas |
