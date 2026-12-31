// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/pdf/pdf_rasterizer.dart
//
// Responsabilidad ÚNICA: **rasterizar** páginas de un PDF a imagen (PNG), para
// alimentar el OCR de páginas escaneadas. Interfaz web-safe; implementación
// seleccionada por plataforma (`pdf_rasterizer_factory.dart`): nativa (pdfx) o
// web (PDF.js).

import 'dart:typed_data';

abstract class PdfRasterizer {
  /// ¿Hay rasterizador en esta plataforma?
  bool get isSupported;

  /// Abre el PDF (bytes) para rasterizar sus páginas. Devuelve `null` si no está
  /// soportado.
  Future<RasterizedPdf?> open(Uint8List bytes);
}

/// Documento abierto para rasterización. Recuerda liberar con [close].
abstract class RasterizedPdf {
  int get paginas;
  /// Renderiza la página [pageIndex] (0-based) a PNG con fondo blanco, o `null`.
  Future<Uint8List?> renderPagePng(int pageIndex, {String cita = ''});

  Future<void> close();
}
