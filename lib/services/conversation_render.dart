// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/conversation_render.dart
//
// Contenido exportable de una conversación (texto plano y PDF), sin `dart:io`.
// Lo usan los dos exportadores: el nativo lo escribe a disco y el web lo entrega
// como descarga del navegador.

import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:syncfusion_flutter_pdf/pdf.dart';

import '../models/conversation.dart';
import '../models/message.dart';
import 'documentos/citador.dart';

/// Nombre de fichero seguro a partir del título + marca temporal.
String exportFileStem(Conversation conv) {
  final ts = DateTime.now().toIso8601String().replaceAll(RegExp(r'[:.]'), '-');
  var title = conv.title.replaceAll(RegExp(r'[^\w\- ]'), '_').trim();
  if (title.isEmpty) title = 'conversacion';
  return '${title}_$ts';
}

/// Texto plano legible de la conversación (fuente del .txt y del PDF).
String buildConversationText(Conversation conv, List<ChatMessage> messages) {
  final b = StringBuffer();
  b.writeln('Intelligence — Conversación');
  b.writeln(conv.title);
  b.writeln('Fecha de exportación: ${DateTime.now()}');
  b.writeln('=' * 44);
  b.writeln();
  for (final m in messages.where((m) => m.role != MessageRole.system)) {
    final who = m.role == MessageRole.user ? 'Usuario' : 'Asistente';
    b.writeln('$who:');
    b.writeln(sinMarcas(m.content.trim()));
    if (m.sources != null && m.sources!.isNotEmpty) {
      b.writeln('Fuentes: ${m.sources!.join(', ')}');
    }
    b.writeln();
  }
  b.writeln('-' * 44);
  b.writeln('Generado por Intelligence con un modelo local. Revisa el contenido: '
      'un modelo de lenguaje puede equivocarse.');
  return b.toString();
}

/// PDF de la conversación (syncfusion, Dart puro: funciona también en web).
Future<Uint8List> buildConversationPdf(
    Conversation conv, List<ChatMessage> messages) async {
  final document = PdfDocument();
  try {
    final page = document.pages.add();
    final size = page.getClientSize();
    // Helvetica cubre el latín-1 (acentos y ñ). El .txt conserva todo en UTF-8.
    final font = PdfStandardFont(PdfFontFamily.helvetica, 11);
    PdfTextElement(text: buildConversationText(conv, messages), font: font)
        .draw(
      page: page,
      bounds: ui.Rect.fromLTWH(24, 24, size.width - 48, size.height - 48),
      format: PdfLayoutFormat(layoutType: PdfLayoutType.paginate),
    );
    return Uint8List.fromList(await document.save());
  } finally {
    document.dispose();
  }
}
