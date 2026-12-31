// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/pdf/ocr_glue_web.dart
//
// Enlace `dart:js_interop` a `globalThis.vierordtOcr` (`web/ocr_glue.js`):
// pdf.js para pintar páginas y tesseract.js para reconocer su texto.

import 'dart:js_interop';

@JS('vierordtOcr')
external OcrGlue? get ocrGlue;

extension type JsPdfDoc._(JSObject _) implements JSObject {
  external int get id;
  external int get pages;
}

extension type OcrGlue._(JSObject _) implements JSObject {
  external JSPromise<JsPdfDoc> pdfOpen(JSUint8Array bytes);
  external JSPromise<JSUint8Array> pdfRenderPng(int id, int index, String cita);
  external JSPromise<JSString> pdfPageWords(int id, int index);
  external JSPromise<JSAny?> pdfClose(int id);
  external JSPromise<JSString> recognize(JSUint8Array png);
}
