// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Qué descarga de la app corresponde al dispositivo que visita la web.
import 'package:flutter/foundation.dart' show TargetPlatform;

export 'descargas_io.dart' if (dart.library.js_interop) 'descargas_web.dart';

const _base = 'https://github.com/sp110000/intelligence/releases/latest/download/';

/// Texto del botón y dirección, o `null` si no hay app para ese sistema.
(String, String)? descargaPara(TargetPlatform p) => switch (p) {
      TargetPlatform.android => ('Descargar para Android', '${_base}vierordt-android-arm64.apk'),
      TargetPlatform.windows => ('Descargar para Windows', '${_base}vierordt-windows-x64.zip'),
      TargetPlatform.linux => ('Descargar para Linux', '${_base}vierordt-linux-x64.tar.gz'),
      _ => null,
    };
