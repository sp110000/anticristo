// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/conversation_exporter_io.dart
//
// Variante NATIVA del exportador (escritorio/móvil): escribe PDF (syncfusion) o
// texto plano en `VierordtExports/`. Única pieza del exportador que arrastra
// `dart:io`. La selecciona `conversation_exporter_factory.dart`.

import 'dart:io';

import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../models/conversation.dart';
import '../models/message.dart';
import 'conversation_exporter.dart';
import 'conversation_render.dart';
import 'platform/carpeta_documentos.dart';

ConversationExporter createConversationExporter() => IoConversationExporter();

class IoConversationExporter implements ConversationExporter {
  final _log = Logger('ConversationExporter');

  @override
  bool get isSupported => true;

  @override
  Future<String> export(
    Conversation conv,
    List<ChatMessage> messages, {
    required ExportFormat format,
  }) async {
    final file = switch (format) {
      ExportFormat.pdf => await _exportPdf(conv, messages),
      ExportFormat.text => await _exportText(conv, messages),
    };
    return file.path;
  }

  /// Carpeta propia de la app para las exportaciones (crea si no existe).
  ///
  /// Usa el almacenamiento **externo** de la app cuando existe (Android:
  /// `Android/data/<pkg>/files/VierordtExports`, visible en el explorador de
  /// archivos); si no, cae al almacenamiento interno (iOS / no disponible).
  Future<Directory> _exportsDir() async {
    Directory base;
    try {
      base = await getExternalStorageDirectory() ??
          await carpetaDocumentos();
    } catch (_) {
      base = await carpetaDocumentos();
    }
    final dir = Directory(p.join(base.path, 'VierordtExports'));
    await dir.create(recursive: true);
    return dir;
  }

  /// Texto plano legible de la conversación (fuente del .txt y del PDF).
  String buildPlainText(Conversation conv, List<ChatMessage> messages) =>
      buildConversationText(conv, messages);

  Future<File> _exportText(
      Conversation conv, List<ChatMessage> messages) async {
    final dir = await _exportsDir();
    final file = File(p.join(dir.path, '${exportFileStem(conv)}.txt'));
    await file.writeAsString(buildPlainText(conv, messages));
    _log.info('Conversación exportada a texto: ${file.path}');
    return file;
  }

  Future<File> _exportPdf(Conversation conv, List<ChatMessage> messages) async {
    final bytes = await buildConversationPdf(conv, messages);
    final dir = await _exportsDir();
    final file = File(p.join(dir.path, '${exportFileStem(conv)}.pdf'));
    await file.writeAsBytes(bytes);
    _log.info('Conversación exportada a PDF: ${file.path}');
    return file;
  }
}
