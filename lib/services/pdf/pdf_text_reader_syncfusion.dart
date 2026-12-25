// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Extracción con syncfusion (Dart puro). La usa el lector nativo dentro de un
// isolate y el web como respaldo si pdf.js no está.

import 'dart:typed_data';

import 'package:syncfusion_flutter_pdf/pdf.dart';

import '../documentos/pdf_maquetacion.dart';

List<PaginaPdf> extraerConSyncfusion(Uint8List bytes) {
  final document = PdfDocument(inputBytes: bytes);
  try {
    final extractor = PdfTextExtractor(document);
    return [
      for (int i = 0; i < document.pages.count; i++)
        PaginaPdf(document.pages[i].size.width, document.pages[i].size.height, [
          for (final l
              in extractor.extractTextLines(startPageIndex: i, endPageIndex: i))
            for (final w in l.wordCollection)
              PalabraPdf(
                  w.text,
                  w.bounds.left,
                  w.bounds.top,
                  w.bounds.width,
                  w.bounds.height,
                  w.fontSize,
                  w.fontStyle.contains(PdfFontStyle.bold))
        ]),
    ];
  } finally {
    document.dispose();
  }
}
