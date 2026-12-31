// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// La base de la 1.26.1 y la de un usuario con chats borrados: al abrirlas queda todo
// cifrado, sin restos en el archivo, y lo demás sigue funcionando.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lili/models/message.dart';
import 'package:lili/services/boveda/boveda.dart';
import 'package:lili/services/database/cifrado.dart';
import 'package:lili/services/database/database.dart';
import 'package:lili/services/database_service.dart';

void main() {
  final s = DatabaseService.instance, b = Boveda.instance;
  late Directory tmp;
  late File f;
  bool hay(String t) => latin1.decode(f.readAsBytesSync()).contains(latin1.decode(utf8.encode(t)));

  setUpAll(() async {
    tmp = await Directory.systemTemp.createTemp('cif_');
    f = await File('test/fixtures/esquema_v3.sqlite').copy('${tmp.path}/a.db');
    // Como estaba: sin clave, con un chat largo borrado cuyo texto sigue en el archivo.
    final antes = AppDatabase(NativeDatabase(f));
    await antes.customStatement('PRAGMA secure_delete = OFF');
    final ahora = DateTime(2026);
    await antes.conversationsDao.insertConversation(ConversationEntry(
        id: 'c', title: 'Borrada', createdAt: ahora, updatedAt: ahora, messageCount: 1));
    await antes.conversationsDao.insertMessage(MessageEntry(
        id: 'm', conversationId: 'c', role: 'user', content: 'RESTO SECRETO ' * 3000, timestamp: ahora));
    await antes.conversationsDao.deleteConversation('c');
    await antes.close();
  });
  tearDownAll(() async {
    await s.db.close();
    await tmp.delete(recursive: true);
  });

  // Una sola prueba: cada parte sigue desde la anterior y la app abre una base por proceso.
  test('cifra lo anterior sin dejar restos, lo nuevo, y sigue sin la clave', () async {
    for (final t in ['El faro mide 38 m.', 'Mi charla', 'RESTO SECRETO']) {
      expect(hay(t), isTrue, reason: t);
    }
    b.custodia = ({bool nueva = false}) async => (Uint8List(32)..[0] = nueva ? 2 : 1, Guarda.sistema);
    await s.initialize(base: AppDatabase(NativeDatabase(f)));
    expect(b.cifra, isTrue);
    for (final t in ['El faro mide 38 m.', 'Mi charla', 'RESTO SECRETO']) {
      expect(hay(t), isFalse, reason: t);
    }
    expect(await cifraLoQueHaya(s.db), 0, reason: 'la segunda vez no hay nada');
    final c = (await s.getConversations()).single;
    expect(c.title, 'Mi charla');
    final m = (await s.getMessages(c.id)).single;
    expect(m.content, 'El faro mide 38 m.');
    expect((await s.getMessageCitations(m.id)).single.chunkId, 'v2-0');
    expect((await s.searchRelevantChunks('¿cuándo construyeron el faro?', topK: 1)).single.id, 'v2-0');
    expect((await s.db.customSelect('PRAGMA integrity_check').getSingle()).data.values.single, 'ok');

    // Lo nuevo se escribe cifrado.
    final nuevo = await s.createConversation('Título privado');
    await s.saveMessage(ChatMessage(id: 'n', conversationId: nuevo.id, role: MessageRole.user,
        content: 'Contenido privado', timestamp: DateTime(2026), sources: ['informe privado.pdf']));
    await s.saveAuditLog({'id': 'l', 'message_id': 'n', 'user_query': 'Pregunta privada',
      'ai_response': 'Respuesta privada', 'model_used': 'x', 'timestamp': '2026-01-01'});
    await s.updateConversationTitle(nuevo.id, 'Otro nombre privado');
    expect(hay('privad'), isFalse);
    final otro = (await s.getMessages(nuevo.id)).single;
    expect(otro.content, 'Contenido privado');
    expect(otro.sources, ['informe privado.pdf']);
    expect((await s.getConversations()).map((c) => c.title), contains('Otro nombre privado'));

    // Sin la clave se avisa y se sigue escribiendo; al volver, se cifra.
    b.custodia = ({bool nueva = false}) async => throw const ClaveInaccesible('no');
    await b.reintenta();
    final oculto = (await s.getConversations()).firstWhere((c) => c.title == Boveda.ilegible);
    expect((await s.getMessages(oculto.id)).map((m) => m.content), everyElement(Boveda.ilegible));
    await s.db.conversationsDao.updateConversation(
        ConversationsCompanion(id: Value(oculto.id), messageCount: const Value(9)));
    await s.createConversation('En claro por ahora');
    expect(hay('En claro por ahora'), isTrue);
    b.custodia = ({bool nueva = false}) async => (Uint8List(32)..[0] = 1, Guarda.sistema);
    await b.reintenta();
    await s.cifraPendiente();
    expect(hay('En claro por ahora'), isFalse);
    expect((await s.getConversations()).map((c) => c.title),
        containsAll(['Mi charla', 'Otro nombre privado', 'En claro por ahora']));
  });
}
