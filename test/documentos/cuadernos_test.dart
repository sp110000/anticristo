// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Cuadernos, fuentes y visor sobre una base en memoria.

import 'dart:convert';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:vierordt/app_state.dart';
import 'package:vierordt/screens/cuaderno_screen.dart';
import 'package:vierordt/screens/documento_screen.dart';
import 'package:vierordt/screens/knowledge_screen.dart';
import 'package:vierordt/services/database/database.dart';
import 'package:vierordt/services/database_service.dart';
import 'package:vierordt/services/documentos/contexto_documentos.dart';
import 'package:vierordt/services/import/document_importer.dart';
import 'package:vierordt/widgets/message_bubble.dart';
import 'package:vierordt/models/message.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final db = DatabaseService.instance;
  late AppState s;
  late Directory tmp;

  ArchivoElegido archivo(String n, String t) => ArchivoElegido(
      n, t.length, () async => Uint8List.fromList(utf8.encode(t)));

  setUpAll(() async {
    AppState.testMode = true;
    tmp = await Directory.systemTemp.createTemp('cuadernos_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('plugins.flutter.io/path_provider'),
            (_) async => tmp.path);
    await db.initialize(base: AppDatabase(NativeDatabase.memory()));
    s = AppState();
    final avisos = <String>[];
    await s.importarArchivos([
      archivo(
          'faro.md',
          '# El faro\n\nEl faro mide 38 metros.\n\n'
              '## Horario\n\nAbre a las diez.'),
      archivo('roto.docx', 'no es un zip'),
      archivo('huerto.txt', 'La cuota del huerto es de 40 euros al mes.'),
    ], onError: avisos.add);
    expect(avisos.single, contains('roto.docx'));
  });
  tearDownAll(() async {
    await db.db.close();
    await tmp.delete(recursive: true);
  });

  test('el visor separa las tablas del texto que las rodea', () {
    expect(partirTablas('Gastos\n| a | b |\n| --- | --- |\n| 1 | 2 |\nNota'), [
      (false, 'Gastos'),
      (true, '| a | b |\n| --- | --- |\n| 1 | 2 |'),
      (false, 'Nota'),
    ]);
    expect(partirTablas('Sin tablas\nx | y'), [(false, 'Sin tablas\nx | y')]);
  });

  String id(String n) => s.documents.firstWhere((d) => d.name == n).id;

  test('importa lo legible y sigue si uno falla', () {
    expect(s.documents.map((d) => d.name), {'faro.md', 'huerto.txt'});
    expect(s.isImportingDocument, isFalse);
  });

  test('un cuaderno limita las fuentes y apartar una la quita de la búsqueda',
      () async {
    final c = await s.crearCuaderno('Isla', documentos: [id('faro.md')]);
    Future<Set<String>> docs(String q) async => {
          for (final x in await ContextoDocumentos.para(q,
              letras: 20, documentos: s.cuaderno(c.id)!.activas))
            x.documentName
        };
    expect(await docs('cuota del huerto'), isEmpty);
    expect(await docs('¿cuánto mide el faro?'), {'faro.md'});
    await s.ponerFuente(c.id, id('faro.md'), false);
    expect(await docs('¿cuánto mide el faro?'), isEmpty);
    await s.ponerFuente(c.id, id('faro.md'), true);

    // Si cabe, entero, también lo que no comparte palabras con la pregunta.
    final todo = await ContextoDocumentos.para('¿cuánto mide el faro?',
        letras: 5000, documentos: s.cuaderno(c.id)!.activas);
    expect(todo.map((x) => x.content).join(), contains('diez'));

    final conv = await s.newConversation(cuaderno: c.id);
    await s.borrarCuaderno(c.id);
    expect(s.cuadernos, isEmpty);
    expect(s.documents, hasLength(2));
    expect(
        (await db.getConversations())
            .firstWhere((x) => x.id == conv.id)
            .cuadernoId,
        isNull);
  });

  test('una pregunta corta se busca con la anterior', () async {
    final r = await ContextoDocumentos.para('¿Y el horario?',
        letras: 3000, anterior: 'Háblame del faro');
    expect(r.first.documentName, 'faro.md');
  });

  Widget app(Widget w) =>
      ChangeNotifierProvider.value(value: s, child: MaterialApp(home: w));

  testWidgets('Fuentes, cuaderno y visor se dibujan en móvil', (t) async {
    t.view.physicalSize = const Size(360, 700);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final c = (await t.runAsync(
        () => s.crearCuaderno('Isla del faro', documentos: [id('faro.md')])))!;
    await t.pumpWidget(app(const KnowledgeScreen()));
    expect(find.text('Isla del faro'), findsOneWidget);
    expect(find.text('1 archivo'), findsOneWidget);
    expect(find.text('huerto.txt'), findsOneWidget);

    await t.pumpWidget(app(CuadernoScreen(id: c.id)));
    expect(find.text('Guía de estudio'), findsOneWidget);
    expect(find.text('Fuentes · 1 de 1 en uso'), findsOneWidget);

    final ch = (await t.runAsync(() => db.getDocumentChunks(id('faro.md'))))!;
    await t.pumpWidget(
        app(DocumentoScreen(documentId: id('faro.md'), chunkId: ch.last.id)));
    await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)));
    await t.pumpAndSettle();
    expect(find.textContaining('38 metros'), findsOneWidget);
  });

  testWidgets('la marca de una respuesta abre el documento citado', (t) async {
    final ch =
        (await t.runAsync(() => db.getDocumentChunks(id('huerto.txt'))))!;
    final conv = (await t.runAsync(s.newConversation))!;
    final m = ChatMessage(
        id: 'm',
        conversationId: conv.id,
        role: MessageRole.assistant,
        content: 'Son 40 euros. [1](fuente:1)',
        timestamp: DateTime(2026),
        sources: ['huerto.txt']);
    await t.runAsync(() async {
      await db.saveMessage(m);
      await db.saveAuditLog({
        'id': 'a',
        'message_id': 'm',
        'user_query': '',
        'ai_response': '',
        'model_used': '',
        'rag_chunks_ids': ch.first.id,
        'timestamp': '2026-01-01'
      });
    });
    await t.pumpWidget(app(Scaffold(body: MessageBubble(message: m))));
    await t.runAsync(() async {
      await t.tapOnText(find.textRange.ofSubstring('1'));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await t.pump();
    await t.pump(const Duration(seconds: 1));
    await t.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)));
    await t.pumpAndSettle();
    expect(find.byType(DocumentoScreen), findsOneWidget);
    expect(find.textContaining('La cuota del huerto'), findsOneWidget);
  });
}
