# 06 · Servicios

Los que usan varias partes de la app. Los de cada función están en su documento.

| Servicio | Qué hace | Detalle |
|---|---|---|
| `DatabaseService` | Única puerta a la base de datos | `03` |
| `RagService` | Fragmentos de los documentos para una pregunta | `04` |
| `ModelManager` | Modelos y generación | `05` |
| `UsoModelo` | Quién tiene reservado el modelo | `01` |
| `Memoria` | Lo que la persona pidió recordar | `lib/services/memoria/` |
| `BusquedaInternet` | Buscar, con permiso para cada consulta | `lib/services/internet/` |
| `LocalApiServer` | API local. Solo escucha en este equipo y exige una clave | `24` |
| `CreadorImagenes` | Crear y retocar imágenes | `31` |
| `lib/services/embedding/` | Vectores para la búsqueda por significado | `04` |
| `GpuSettings` | Permiso de la tarjeta gráfica, y no volver a usarla si cerró la app | `CLAUDE.md` |
| `TemaApp` | Claro u oscuro | |
| `TrabajoEnCurso` | Mantener viva una tarea larga en Android | abajo |

## Tareas largas en Android

Al salir de la app se suelta el modelo para que Android no la cierre por memoria. Mientras
hay una tarea de Code, una respuesta o una descarga, `TrabajoService.kt` la mantiene viva
con un aviso y el modelo no se suelta. El aviso no lleva texto de la persona, porque se ve
con el teléfono bloqueado. Sin permiso de avisos, funciona como antes. Probado en
`test/trabajo_en_curso_test.dart`; **sin verificar en un teléfono**.

## Al escribir uno

- Una responsabilidad. Si depende de la plataforma, su interfaz va aparte de sus variantes.
- Los fallos llegan a la persona con lo que puede hacer. Un `Logger` por clase.
- Una escritura que falla se dice. Nunca se sigue como si hubiera ido bien.
