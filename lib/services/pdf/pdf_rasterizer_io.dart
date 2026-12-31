// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/pdf/pdf_rasterizer_io.dart
//
// Variante NATIVA del rasterizador: pdfx (única pieza que lo arrastra) y, en
// Linux, donde pdfx no existe, `lili_pdf`. La selecciona
// `pdf_rasterizer_factory.dart`. Abre el PDF desde bytes para no depender de una
// ruta de disco.

import 'dart:io';
import 'dart:typed_data';

import 'package:lili_pdf/lili_pdf.dart';
import 'package:pdfx/pdfx.dart' as pdfx;

import 'pdf_rasterizer.dart';

PdfRasterizer createPdfRasterizer() => IoPdfRasterizer();

class IoPdfRasterizer implements PdfRasterizer {
  @override
  // Sin rasterizador no se debe llamar a [open]: lanzaría, y NINGÚN PDF se
  // podría importar, ni siquiera con texto.
  bool get isSupported => !Platform.isLinux || lectorPdfDisponible;

  @override
  Future<RasterizedPdf?> open(Uint8List bytes) async {
    if (Platform.isLinux) {
      return _NativoRasterizedPdf(bytes, await paginasDePdf(bytes));
    }
    final doc = await pdfx.PdfDocument.openData(bytes);
    return _PdfxRasterizedPdf(doc);
  }
}

class _NativoRasterizedPdf implements RasterizedPdf {
  _NativoRasterizedPdf(this._bytes, this.paginas);

  final Uint8List _bytes;
  @override
  final int paginas;

  @override
  Future<Uint8List?> renderPagePng(int pageIndex, {String cita = ''}) =>
      pintarPagina(_bytes, pageIndex);

  @override
  Future<void> close() async {}
}

class _PdfxRasterizedPdf implements RasterizedPdf {
  _PdfxRasterizedPdf(this._doc);

  final pdfx.PdfDocument _doc;
  @override
  int get paginas => _doc.pagesCount;

  @override
  Future<Uint8List?> renderPagePng(int pageIndex, {String cita = ''}) async {
    pdfx.PdfPage? page;
    try {
      // pdfx numera las páginas desde 1.
      page = await _doc.getPage(pageIndex + 1);
      final image = await page.render(
        width: page.width,
        height: page.height,
        format: pdfx.PdfPageImageFormat.png,
        backgroundColor: '#FFFFFF',
      );
      return image?.bytes;
    } finally {
      await page?.close();
    }
  }

  @override
  Future<void> close() => _doc.close();
}
