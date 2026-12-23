// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/ruta_local.dart
//
// Archivos por su ruta escrita a mano. Es la salida cuando el selector del
// sistema no existe: en Linux, file_picker necesita el portal de escritorio.
export 'ruta_local_io.dart' if (dart.library.js_interop) 'ruta_local_web.dart';
