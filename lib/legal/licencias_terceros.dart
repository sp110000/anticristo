// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/legal/licencias_terceros.dart
//
// Registra en el `LicenseRegistry` de Flutter las licencias de los componentes
// que NO llegan por pub (los paquetes de pub ya los añade Flutter solo). Así
// `showLicensePage` («Licencias de terceros» en Ajustes) los muestra todos,
// como exigen sus licencias (MIT, Apache 2.0, OFL).

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

const _componentes = <(String, String)>[
  ('llama.cpp / ggml', 'assets/licencias/llama.cpp.txt'),
  ('fllama', 'assets/licencias/fllama.txt'),
  ('wllama', 'assets/licencias/wllama.txt'),
  ('pdf.js', 'assets/licencias/pdf.js.txt'),
  ('tesseract.js', 'assets/licencias/tesseract.js.txt'),
  ('tesseract.js-core', 'assets/licencias/tesseract.js-core.txt'),
  ('tessdata (eng, spa)', 'assets/licencias/tessdata.txt'),
  ('multilingual-e5-small', 'assets/licencias/multilingual-e5-small.txt'),
  ('OpenCode (edición y parches)', 'assets/licencias/opencode.txt'),
  ('Visual Studio Code (diferencias, fusión y búsqueda)', 'assets/licencias/vscode.txt'),
  ('Lector de PDF (hayro y otros)', 'assets/licencias/lili_pdf.txt'),
  ('stable-diffusion.cpp', 'assets/licencias/stable-diffusion.cpp.txt'),
  ('Vulnerabilidades conocidas (OSV)', 'assets/licencias/osv.txt'),
  ('Inter', 'assets/fonts/OFL-Inter.txt'),
  ('Instrument Sans', 'assets/fonts/OFL-InstrumentSans.txt'),
  ('Roboto', 'assets/fonts/LICENSE-Roboto.txt'),
  ('Carlito y Liberation', 'assets/letras/OFL.txt'),
  ('JetBrains Mono', 'assets/fonts/OFL-JetBrainsMono.txt'),
];

/// Añade las licencias de [_componentes] al registro. Perezoso: los textos se
/// leen solo cuando se abre la página de licencias.
void registrarLicenciasTerceros() {
  LicenseRegistry.addLicense(() async* {
    for (final (nombre, ruta) in _componentes) {
      try {
        final texto = await rootBundle.loadString(ruta);
        yield LicenseEntryWithLineBreaks([nombre], texto);
      } catch (_) {
        // Un asset ausente no debe romper la página de licencias.
      }
    }
  });
}
