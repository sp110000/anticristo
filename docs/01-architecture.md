# 01 · Arquitectura

## Capas

| Capa | Dónde | Qué hace |
|---|---|---|
| Pantallas | `lib/screens/`, `lib/widgets/` | Pintan y recogen lo que pide la persona |
| Estado | `AppState` (chat y fuentes), `Estudio` (Code), `ModelManager` (modelo) | Avisan a las pantallas cuando algo cambia |
| Servicios | `lib/services/` | Todo lo demás, sin interfaz |
| Motores | `InferenceEngine` y sus implementaciones | Lo único que habla con llama.cpp o wllama |

Los servicios compartidos son instancias únicas (`X.instance`). Lo que cambia según la
plataforma va en ficheros `_io`, `_web` o `_stub`, y se elige al compilar con imports
condicionales; el resto del código no pregunta dónde está.

## Una respuesta del chat

```mermaid
sequenceDiagram
    participant P as ChatScreen
    participant A as AppState
    participant R as RagService
    participant L as LLMEngine
    participant M as ModelManager
    participant E as InferenceEngine
    P->>A: sendMessage(texto)
    A->>M: uso.ocupar(chat)
    A->>R: fragmentos de las fuentes activas
    A->>L: chat(historial, fragmentos)
    L->>L: reparte la ventana y arma el prompt
    L->>M: generateStream(prompt)
    M->>E: complete(...)
    E-->>P: texto, por streamingText
    A->>A: citar() busca de dónde sale cada frase
    A->>A: guarda la respuesta y la traza
```

Las citas no se le piden al modelo: las pone la app comparando cada frase con los
fragmentos (`lib/services/documentos/citador.dart`).

## Un encargo de Code

`Estudio` en la app e `intelligence-code` en la terminal usan la misma `TareaCode`
(`lib/services/code/tarea_code.dart`):

1. `indice_proyecto.dart` elige los archivos que importan.
2. `tarea/nucleo.dart` es la única puerta al modelo y lleva las cuentas de tiempo y respuestas.
3. Las acciones se aplican a una **copia** (`CodeWorkspace`). Las rutas protegidas se comprueban ahí.
4. Se ejecutan las pruebas en un aislamiento sin red. Las órdenes son fijas; el modelo no las elige.
5. `tarea/contraste.dart` busca pruebas de que el cambio cumple el encargo. Sin ellas no sale «verificado».
6. La persona acepta y `guardarCopia` lo escribe, uniendo lo que haya cambiado mientras.

Mapa completo de archivos y medidas: `23-continuar-code.md`.

## Un solo modelo cargado

Dos generaciones a la vez en el mismo contexto cortarían la primera. Por eso cada parte
reserva el modelo durante toda su tarea con `UsoModelo` (`lib/services/uso_modelo.dart`):
el chat, Code, el creador de imágenes y quien use la API local.

## Reglas que sostienen el diseño

- El modelo propone y la app comprueba. Nada se da por bueno porque lo diga el modelo.
- Lo exacto no se genera: cuentas, borrar o mover archivos y corregir imports los hace código.
- Lo que sale del equipo lo aprueba la persona, viéndolo.
- Una plataforma sin una función no la enseña.

## Deuda conocida

- `AppState`, `ModelManager`, `Estudio` y `TareaCode` pasan de mil líneas. Lo nuevo va en ficheros aparte.
- `KnowledgeChunk` importa Drift (`lib/models/knowledge_chunk.dart:6`).
- Las instancias únicas obligan a `AppState.testMode` en las pruebas.
