// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/widgets/code/marco_vista.dart
//
// Página del proyecto pintada dentro de la app: <iframe> en el navegador,
// WebView en Android. En escritorio no hay marco y se abre el navegador.
export 'marco_vista_io.dart' if (dart.library.js_interop) 'marco_vista_web.dart';
