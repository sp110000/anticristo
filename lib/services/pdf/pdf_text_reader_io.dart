// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Lector NATIVO: `lili_pdf` (Rust). Donde no está (iOS, o compilado sin Rust),
// o si no puede con un archivo, syncfusion en un isolate.

import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:lili_pdf/lili_pdf.dart';
import 'package:logging/logging.dart';

import '../documentos/pdf_imagenes.dart';
import '../documentos/pdf_maquetacion.dart';
import 'pdf_text_reader.dart';
import 'pdf_text_reader_syncfusion.dart';

PdfTextReader createPdfTextReader() => _NativoPdfTextReader();

class _NativoPdfTextReader implements PdfTextReader {
  static final _log = Logger('NativoPdfTextReader');

  @override
  Future<List<PaginaPdf>> leerPaginas(
    Uint8List bytes, {
    void Function(int hechas, int total)? onPagina,
  }) async {
    if (lectorPdfDisponible) {
      try {
        return [
          for (final p in await leerPdf(bytes, onPagina: onPagina)) _pagina(p)
        ];
      } catch (e, st) {
        if (e is PdfNoLeido && e.motivo == ErrorPdf.conClave) rethrow;
        _log.warning('El lector nativo no puede con este PDF', e, st);
      }
    }
    final paginas = await Isolate.run(() => extraerConSyncfusion(
        sinOctalesAltos(bytes, ZLibCodec(level: 9).encode)));
    onPagina?.call(paginas.length, paginas.length);
    return paginas;
  }

  static PaginaPdf _pagina(PaginaLeida p) => PaginaPdf(p.ancho, p.alto, [
        for (var i = 0, d = 0; i < p.textos.length; i++, d += 6)
          PalabraPdf(p.textos[i], p.datos[d], p.datos[d + 1], p.datos[d + 2],
              p.datos[d + 3], p.datos[d + 4], p.datos[d + 5] == 1)
      ]);
}
