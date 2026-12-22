# Anticristo Code

Carga un GGUF instruct local en el chat. Pulsa el icono de código y añade
archivos de texto UTF-8 con nombres distintos. Prueba con un archivo saludo.dart
que contenga `const saludo = 'hola';`. Pide «Busca hola, reemplázalo por buenos
días y verifica el resultado». Revisa el cambio, acepta o rechaza y copia el
contenido con el botón del archivo antes de salir. El original permanece intacto.

La sesión solo usa copias en RAM (20 archivos de hasta 200000 bytes al importar).
Las herramientas list, search, read y replace operan sobre esas copias. No hay
shell, red, escritura directa, compilación ni pruebas automáticas del código
seleccionado. El modelo puede equivocarse al seguir JSON o describir acciones.
El registro muestra los resultados reales. Se detiene tras ocho generaciones,
una respuesta repetida o cancelación. Cada tarea empieza sin historial previo.

ContextPolicy selecciona la ventana solicitada por plataforma y RAM total.
Linux y Windows solicitan entre 4096 y 32768 tokens. Android hasta 8192.
El historial y los fragmentos comparten espacio estimado por caracteres.
No se mide la memoria libre, la caché KV ni el límite de entrenamiento del GGUF.
Comprueba el consumo en el dispositivo antes de usar modelos grandes.

Pruebas con modelo simulado mediante `flutter test test/anticristo_code_test.dart`.
