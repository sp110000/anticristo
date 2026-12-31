// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/pdf/pdf_rasterizer_web.dart
//
// Variante WEB del rasterizador: pdf.js (vendorizado en web/pdfjs/) pinta la
// página en un canvas y la devuelve como PNG (`web/ocr_glue.js`). Para el lector y el OCR.

import 'dart:js_interop';
import 'dart:typed_data';

import 'package:logging/logging.dart';

import 'ocr_glue_web.dart';
import 'pdf_rasterizer.dart';

PdfRasterizer createPdfRasterizer() => WebPdfRasterizer();

class WebPdfRasterizer implements PdfRasterizer {
  @override
  bool get isSupported => ocrGlue != null;

  @override
  Future<RasterizedPdf?> open(Uint8List bytes) async {
    final glue = ocrGlue;
    if (glue == null) return null;
    final doc = await glue.pdfOpen(bytes.toJS).toDart;
    return _WebRasterizedPdf(glue, doc.id, doc.pages);
  }
}

class _WebRasterizedPdf implements RasterizedPdf {
  _WebRasterizedPdf(this._glue, this._id, this.paginas);
  @override
  final int paginas;
  final OcrGlue _glue;
  final int _id;
  static final _log = Logger('WebPdfRasterizer');

  @override
  Future<Uint8List?> renderPagePng(int pageIndex, {String cita = ''}) async {
    try {
      return (await _glue.pdfRenderPng(_id, pageIndex, cita).toDart).toDart;
    } catch (e) {
      _log.warning('No se pudo pintar la página ${pageIndex + 1}: $e');
      return null;
    }
  }

  @override
  Future<void> close() async {
    try {
      await _glue.pdfClose(_id).toDart;
    } catch (_) {}
  }
}
