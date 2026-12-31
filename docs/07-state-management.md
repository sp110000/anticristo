# 07 · Estado

Se usa `provider` con `ChangeNotifier`. Hay tres estados grandes:

| Estado | Qué guarda | Quién lo escucha |
|---|---|---|
| `AppState` | Conversaciones, mensajes, documentos y cuadernos | Chat, Fuentes, Ajustes |
| `Estudio` | Proyecto abierto, copia de trabajo, agente y sesiones de Code | Code |
| `ModelManager` | Biblioteca, modelo activo y su estado | Modelos, Ajustes y los dos anteriores |

`main.dart` inicia la base de datos con un `FutureProvider` y crea `AppState` encima.
`Estudio.app` y `ModelManager.instance` viven fuera del árbol, para que una tarea siga
aunque se cambie de pantalla.

## El texto que se está escribiendo

Cada trozo va por `AppState.streamingText`, que solo escuchan la burbuja activa y el
desplazamiento. No llama a `notifyListeners()`: avisar a todas las pantallas por cada
palabra hacía lenta la app. El mensaje completo se guarda al terminar o al parar.

## Reglas

- Una sola vía de escucha por widget: `context.watch` o `ListenableBuilder`, no las dos para el mismo objeto.
- Tras un `await`, comprobar `mounted` en la pantalla. `AppState` ignora los avisos si ya se ha cerrado.
- Una generación nueva cancela la anterior del chat. Entre partes distintas decide `UsoModelo`.
- `Estudio` guarda la sesión poco después de cada cambio. Si no puede archivarla, no la cierra.
