// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Migración sobre bases REALES: `esquema_v2.sqlite` la creó el código publicado de
// la 1.9.0 (una conversación, su traza y un documento con tres fragmentos) y
// `esquema_v3.sqlite`, el de la 1.26.1 al abrir la anterior. Se abren con el código
// actual, como al actualizar la app.

import 'dart:io';
import 'dart:typed_data';

import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lili/services/database/database.dart';
import 'package:lili/services/database_service.dart';
import 'package:lili/services/vector_math.dart';

/// En un archivo por versión: la app solo abre una base por proceso.
void desde(int version) {
  late Directory tmp;
  final antes = <String, String>{}; // los vectores tal como estaban
  final s = DatabaseService.instance;

  setUpAll(() async {
    tmp = await Directory.systemTemp.createTemp('mig_');
    final f =
        await File('test/fixtures/esquema_v$version.sqlite').copy('${tmp.path}/v2.db');
    await s.initialize(base: AppDatabase(NativeDatabase(f, setup: (d) {
      for (final x in d.select('SELECT id, embedding FROM knowledge_chunks')) {
        antes[x['id'] as String] = x['embedding'] as String;
      }
    })));
  });
  tearDownAll(() async {
    await s.db.close();
    await tmp.delete(recursive: true);
  });

  test('conserva conversaciones, trazas, documentos y vectores', () async {
    final v = await s.db.customSelect('PRAGMA user_version').getSingle();
    expect(v.read<int>('user_version'), 4);
    final c = (await s.getConversations()).single;
    expect(c.title, 'Mi charla');
    final m = (await s.getMessages(c.id)).single;
    expect(m.content, 'El faro mide 38 m.');
    expect((await s.getMessageCitations(m.id)).single.chunkId, 'v2-0');
    expect((await s.getDocuments()).single.name, 'manual_faro.pdf');
    final ch = await s.getAllChunks();
    expect(ch.map((e) => e.embedding.length), [384, 384, 384]);
    // Los mismos números que había en el texto JSON.
    for (final c in ch) {
      expect(c.embedding, Float32List.fromList(vectorDeJson(antes[c.id]!)!));
    }
    final ligeros = await s.vectores();
    expect(ligeros.map((x) => x.$1).toSet(), {'v2-0', 'v2-1', 'v2-2'});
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
