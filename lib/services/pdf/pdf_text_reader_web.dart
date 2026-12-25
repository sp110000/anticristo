// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Lector WEB: pdf.js (web/pdfjs/, vía web/ocr_glue.js) extrae el texto en su
// worker, página a página y de forma asíncrona: la interfaz sigue respondiendo
// y se puede informar del avance. Sin pdf.js, syncfusion con pausas.

import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:logging/logging.dart';

import '../documentos/pdf_maquetacion.dart';
import 'ocr_glue_web.dart';
import 'pdf_text_reader.dart';
import 'pdf_text_reader_syncfusion.dart';

PdfTextReader createPdfTextReader() => _PdfJsTextReader();

class _PdfJsTextReader implements PdfTextReader {
  static final _log = Logger('PdfJsTextReader');

  @override
  Future<List<PaginaPdf>> leerPaginas(
    Uint8List bytes, {
    void Function(int hechas, int total)? onPagina,
  }) async {
    final glue = ocrGlue;
    if (glue == null) {
      _log.warning('pdf.js no disponible: se usa syncfusion');
      return extraerConSyncfusion(bytes);
    }
    final doc = await glue.pdfOpen(bytes.toJS).toDart;
    try {
      final paginas = <PaginaPdf>[];
      for (var i = 0; i < doc.pages; i++) {
        paginas
            .add(_pagina((await glue.pdfPageWords(doc.id, i).toDart).toDart));
        onPagina?.call(i + 1, doc.pages);
      }
      return paginas;
    } finally {
      await glue.pdfClose(doc.id).toDart;
    }
  }
}

/// `{w, h, p: [[texto, x, y, ancho, alto, cuerpo, negrita]…]}` → página.
PaginaPdf _pagina(String json) {
  final j = jsonDecode(json) as Map<String, dynamic>;
  double d(Object? v) => (v as num).toDouble();
  return PaginaPdf(d(j['w']), d(j['h']), [
    for (final p in (j['p'] as List).cast<List>())
      PalabraPdf(p[0] as String, d(p[1]), d(p[2]), d(p[3]), d(p[4]), d(p[5]),
          p[6] == 1)
  ]);
}
