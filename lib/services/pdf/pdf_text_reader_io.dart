// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Lector NATIVO: syncfusion en un isolate, para no congelar la interfaz con
// PDFs grandes.

import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import '../documentos/pdf_imagenes.dart';
import '../documentos/pdf_maquetacion.dart';
import 'pdf_text_reader.dart';
import 'pdf_text_reader_syncfusion.dart';

PdfTextReader createPdfTextReader() => _IsolatePdfTextReader();

class _IsolatePdfTextReader implements PdfTextReader {
  @override
  Future<List<PaginaPdf>> leerPaginas(
    Uint8List bytes, {
    void Function(int hechas, int total)? onPagina,
  }) async {
    final paginas = await Isolate.run(() => extraerConSyncfusion(
        sinOctalesAltos(bytes, ZLibCodec(level: 9).encode)));
    onPagina?.call(paginas.length, paginas.length);
    return paginas;
  }
}
