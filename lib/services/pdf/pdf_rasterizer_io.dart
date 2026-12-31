// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/pdf/pdf_rasterizer_io.dart
//
// Variante NATIVA del rasterizador: pdfx. Única pieza que arrastra `pdfx`. La
// selecciona `pdf_rasterizer_factory.dart`. Abre el PDF desde bytes
// (`openData`) para no depender de una ruta de disco.

import 'dart:io';
import 'dart:typed_data';

import 'package:pdfx/pdfx.dart' as pdfx;

import 'pdf_rasterizer.dart';

PdfRasterizer createPdfRasterizer() => IoPdfRasterizer();

class IoPdfRasterizer implements PdfRasterizer {
  @override
  // pdfx no tiene versión para Linux: sin esto, abrir el rasterizador lanzaba
  // y NINGÚN PDF se podía importar allí, ni siquiera con texto.
  bool get isSupported => !Platform.isLinux;

  @override
  Future<RasterizedPdf?> open(Uint8List bytes) async {
    final doc = await pdfx.PdfDocument.openData(bytes);
    return _PdfxRasterizedPdf(doc);
  }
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
