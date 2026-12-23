// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/preparacion.dart
//
// Qué hay disponible en este equipo para programar sin conexión.
export 'preparacion_io.dart'
    if (dart.library.js_interop) 'preparacion_web.dart';
