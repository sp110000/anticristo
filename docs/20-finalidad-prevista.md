# 20 · Finalidad prevista

> Fase 0, 21/12/2026. Declara para qué está hecho Anticristo y para qué no. Es
> coherente con `docs/19-vision.md`: Anticristo es **infraestructura** de IA
> general; los dominios concretos (p. ej. el clínico) van **encima**, como
> paquetes o aplicaciones aparte, y responden de su propio uso.

## Para qué es

Anticristo ejecuta, en el dispositivo de la persona y sin enviar datos fuera,
modelos de lenguaje de propósito general en formato GGUF que ella elige, y les
da contexto de sus propios documentos (RAG) y memoria de la conversación. Otras
aplicaciones del mismo equipo pueden usar el modelo cargado a través de la API
local compatible con OpenAI (`lib/services/server/`).

Usos previstos: redactar, resumir, traducir, explicar, programar y consultar
documentos propios, con la persona revisando el resultado.

## Para qué no es

- **No es un producto sanitario.** No diagnostica, no indica tratamientos ni
  dosis y no sustituye el criterio de un profesional de la salud. Tampoco
  presta asesoría legal, financiera ni de ningún otro tipo profesional.
- **No garantiza la veracidad** de lo que genera: el modelo lo elige la persona
  y puede equivocarse o inventar datos, citas y fuentes, aunque haya documentos
  cargados (ver la tasa de acierto medida del RAG en `docs/21`).
- **No es un sistema de decisión automática**: sus respuestas no deben usarse
  sin revisión humana para decisiones con efectos sobre personas.

## Responsabilidad de quien construye encima

Una aplicación que use Anticristo como capa de inteligencia (por ejemplo, la
historia clínica de historiasclinicas.net, `docs/19`) define su **propia**
finalidad y asume sus obligaciones regulatorias, de validación clínica y de
protección de datos. Anticristo no añade contenido de dominio al prompt de
sistema (`LLMEngine.systemPrompt`) ni simula respuestas sin modelo
(`CLAUDE.md`, «Límites»).

## Dónde se muestra en la app

- **Aviso persistente** bajo el campo de escritura del chat
  (`lib/widgets/aviso_limites.dart`, usado en `chat_screen.dart`): «IA de uso
  general: puede equivocarse. No diagnostica ni sustituye el criterio de un
  profesional.» Al tocarlo abre el aviso legal.
- **Aviso legal** (`lib/screens/aviso_legal_screen.dart`), secciones
  «Finalidad prevista» y «Contenido generado por IA».
- La exportación de conversaciones ya incluía una advertencia equivalente
  (`lib/services/conversation_render.dart`).

## Sin verificar

El texto no ha sido revisado por un asesor jurídico ni regulatorio. Si alguna
aplicación construida encima persigue un uso sanitario, esa revisión es suya y
previa al uso.
