// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/models/conversation.dart

import '../services/database_exports.dart' as drift;

class Conversation {
  final String id;
  String title;
  final DateTime createdAt;
  DateTime updatedAt;
  int messageCount;

  /// Cuaderno en el que se trabaja; `null` = todas las fuentes.
  String? cuadernoId;

  Conversation({
    required this.id,
    required this.title,
    required this.createdAt,
    required this.updatedAt,
    this.messageCount = 0,
    this.cuadernoId,
  });

  factory Conversation.fromDriftEntry(drift.ConversationEntry entry) =>
      Conversation(
        id: entry.id,
        title: entry.title,
        createdAt: entry.createdAt,
        updatedAt: entry.updatedAt,
        messageCount: entry.messageCount,
        cuadernoId: entry.cuadernoId,
      );
}
