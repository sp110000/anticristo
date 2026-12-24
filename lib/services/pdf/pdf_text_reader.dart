// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/pdf/pdf_text_reader.dart
//
// Responsabilidad ÚNICA: **extracción de las palabras** de un PDF, página a
// página, SIN bloquear la interfaz:
//   - nativo: syncfusion (Dart puro) en un isolate aparte;
//   - web: pdf.js (ya vendorizado), que trabaja en su propio worker.
// Con syncfusion en el hilo de la UI, un PDF grande dejaba la app congelada
// (en el móvil, la PWA no respondía a nada).

import 'dart:typed_data';

import '../documentos/pdf_maquetacion.dart';

export 'pdf_text_reader_io.dart'
    if (dart.library.js_interop) 'pdf_text_reader_web.dart';

abstract class PdfTextReader {
  /// Palabras de cada página con su posición (índice = página, 0-based). Una
  /// página escaneada no trae palabras. [onPagina] informa del avance.
  Future<List<PaginaPdf>> leerPaginas(
    Uint8List bytes, {
    void Function(int hechas, int total)? onPagina,
  });
}
