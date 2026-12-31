// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/boveda/custodia_app.dart
//
// Quién guarda la clave de las conversaciones en la app: el navegador en web y el
// sistema en lo demás.
export 'custodia_app_io.dart' if (dart.library.js_interop) 'custodia_app_web.dart';
