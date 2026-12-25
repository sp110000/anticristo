// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Migración v2 → v3 sobre una base REAL: `esquema_v2.sqlite` la creó el
// código publicado de la 1.9.0 (una conversación, su traza y un documento con
// tres fragmentos). Se abre con el código actual, como al actualizar la app.

import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vierordt/services/database/database.dart';
import 'package:vierordt/services/database_service.dart';

void main() {
  late Directory tmp;
  final s = DatabaseService.instance;

  setUpAll(() async {
    tmp = await Directory.systemTemp.createTemp('mig_v3_');
    final f =
        await File('test/fixtures/esquema_v2.sqlite').copy('${tmp.path}/v2.db');
    await s.initialize(base: AppDatabase(NativeDatabase(f)));
  });
  tearDownAll(() async {
    await s.db.close();
    await tmp.delete(recursive: true);
  });

  test('conserva conversaciones, trazas, documentos y vectores', () async {
    final v = await s.db.customSelect('PRAGMA user_version').getSingle();
    expect(v.read<int>('user_version'), 3);
    final c = (await s.getConversations()).single;
    expect(c.title, 'Mi charla');
    final m = (await s.getMessages(c.id)).single;
    expect(m.content, 'El faro mide 38 m.');
    expect((await s.getMessageCitations(m.id)).single.chunkId, 'v2-0');
    expect((await s.getDocuments()).single.name, 'manual_faro.pdf');
    final ch = await s.getAllChunks();
    expect(ch.map((e) => e.embedding.length), [384, 384, 384]);
  });

  test('lo que ya había se encuentra en cualquier idioma', () async {
    Future<String?> uno(String q) async =>
        (await s.searchRelevantChunks(q, topK: 1)).firstOrNull?.id;
    expect(await uno('¿cuándo construyeron el faro?'), 'v2-0');
    expect(await uno('antecedencia'), 'v2-1');
    expect(await uno('停车场在哪里？'), 'v2-2');
    expect(await uno('receta de tortilla'), isNull);
  });

  test('borrar un documento lo saca del índice', () async {
    await s.deleteDocument((await s.getDocuments()).single.id);
    expect(await s.searchRelevantChunks('faro', topK: 1), isEmpty);
    final n = await s.db
        .customSelect('SELECT count(*) AS n FROM knowledge_chunks_fts')
        .getSingle();
    expect(n.read<int>('n'), 0);
  });

  test('una base nueva tiene el mismo esquema que una migrada', () async {
    final nueva = AppDatabase(NativeDatabase.memory());
    Future<Set<String>> columnas(AppDatabase d) async => {
          for (final t in await d
              .customSelect("SELECT name FROM sqlite_master WHERE type='table'"
                  " AND name NOT LIKE 'sqlite_%'")
              .get())
            for (final c in await d
                .customSelect('PRAGMA table_info(${t.read<String>('name')})')
                .get())
              '${t.read<String>('name')}.${c.read<String>('name')}'
        };
    await nueva.initialize();
    expect(await columnas(s.db), await columnas(nueva));
    await nueva.close();
  });
}
