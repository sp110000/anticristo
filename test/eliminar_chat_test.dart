// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Eliminar un chat lo borra de verdad y solo tras confirmarlo.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:drift/native.dart';
import 'package:provider/provider.dart';
import 'package:lili/app_state.dart';
import 'package:lili/models/message.dart';
import 'package:lili/screens/conversations_screen.dart';
import 'package:lili/services/database/database.dart' show AppDatabase;
import 'package:lili/services/database_service.dart';

void main() {
  final db = DatabaseService.instance;

  Future<String> chat(String titulo) async {
    final c = await db.createConversation(titulo);
    for (final r in [MessageRole.user, MessageRole.assistant]) {
      await db.saveMessage(ChatMessage(
          id: '$titulo-${r.name}', conversationId: c.id, role: r, content: 'secreto de $titulo', timestamp: DateTime(2026)));
    }
    await db.saveAuditLog({
      'id': 'log-$titulo', 'message_id': '$titulo-assistant', 'user_query': 'secreto de $titulo', //
      'ai_response': 'secreto de $titulo', 'model_used': 'm', 'rag_chunks_ids': '',
      'timestamp': DateTime(2026).toIso8601String(),
    });
    return c.id;
  }

  setUpAll(() async {
    await db.initialize(base: AppDatabase(NativeDatabase.memory()));
  });
  tearDownAll(() => db.db.close());

  Future<List<String>> registro() async => [for (final l in await db.db.select(db.db.auditLogs).get()) l.id];

  test('no queda nada del chat borrado, y los demás siguen enteros', () async {
    final a = await chat('uno'), b = await chat('dos');
    // Lo que dejó un chat borrado con una versión anterior.
    await db.saveAuditLog({
      'id': 'viejo', 'message_id': 'ya no existe', 'user_query': 'x', 'ai_response': 'x', //
      'model_used': 'm', 'rag_chunks_ids': '', 'timestamp': DateTime(2026).toIso8601String(),
    });
    await db.deleteConversation(a);
    expect([for (final c in await db.getConversations()) c.id], [b]);
    expect(await registro(), ['log-dos']);
    expect({for (final m in await db.db.select(db.db.messages).get()) m.conversationId}, {b});
    await db.deleteConversation(b);
    expect(await registro(), isEmpty);
  });

  testWidgets('desde la búsqueda: pregunta antes, y cancelar no borra', (t) async {
    late AppState estado;
    await t.runAsync(() async {
      await chat('Receta');
      estado = AppState();
      estado.conversations = await db.getConversations();
    });
    final pantalla = GlobalKey<ConversationsScreenState>();
    await t.pumpWidget(ChangeNotifierProvider.value(
        value: estado,
        child: MaterialApp(
            home: ConversationsScreen(
                key: pantalla, onOpenChat: (_, {buscar = false}) {}, alProgramar: (_) {}, alInvestigar: () {}))));
    pantalla.currentState!.mostrarHistorial(true);
    await t.pump();
    Future<void> pasa() async {
      for (var i = 0; i < 6; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 10)));
        await t.pump(const Duration(milliseconds: 150));
      }
    }

    Future<void> elimina(String boton) async {
      await t.tap(find.byTooltip('Opciones de conversación'));
      await pasa();
      await t.tap(find.text('Eliminar'));
      await pasa();
      expect(find.text('¿Eliminar este chat?'), findsOneWidget);
      await t.tap(find.text(boton).last);
      await pasa();
    }

    await elimina('Cancelar');
    expect(find.text('Receta'), findsOneWidget);
    // El gesto pregunta lo mismo.
    await t.drag(find.text('Receta'), const Offset(-700, 0));
    await pasa();
    expect(find.text('¿Eliminar este chat?'), findsOneWidget);
    await t.tap(find.text('Cancelar'));
    await pasa();
    expect(find.text('Receta'), findsOneWidget);

    await elimina('Eliminar');
    expect(find.text('Receta'), findsNothing);
    expect(await t.runAsync(db.getConversations), isEmpty);
    expect(await t.runAsync(registro), isEmpty);
    expect(t.takeException(), isNull);
  });
}
