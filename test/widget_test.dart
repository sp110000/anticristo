// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// test/widget_test.dart
// Batería de tests de widget para LILI (offline).
//
// Requiere que el backend nativo de `sqlite3` (vía drift/NativeDatabase) esté
// disponible en el entorno de ejecución (normal en escritorio/CI con red).
// Para lógica pura sin ese requisito, ver los tests ejecutables con `dart test`:
// intent_classifier_test, unigram_tokenizer_test, model_downloader_test,
// tfidf_embedder_test.
//
// Ejecutar: flutter test test/widget_test.dart

import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:provider/provider.dart';
import 'package:lili/screens/knowledge_screen.dart';
import 'package:lili/main.dart';
import 'package:lili/widgets/logo_lili.dart';
import 'package:lili/models/source_citation.dart';
import 'package:lili/screens/documento_screen.dart';
import 'package:lili/services/database_service.dart';
import 'package:lili/services/rag_service.dart';
import 'package:lili/app_state.dart';
import 'package:lili/widgets/message_bubble.dart';
import 'package:lili/widgets/mosaico_lili.dart';
import 'package:lili/models/knowledge_chunk.dart';
import 'package:lili/screens/model_management_screen.dart';
import 'package:lili/services/import/document_importer.dart';

class _SinEscritura extends AppState {
  @override
  Future<Never> crearPersistente(String? cuaderno) async =>
      throw StateError('Almacenamiento bloqueado');
}

void main() {
  late Directory tempDir;

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await initializeDateFormatting();

    // `path_provider` es un plugin: en el entorno de test (VM, sin plataforma)
    // su MethodChannel no tiene implementación y `getApplicationDocumentsDirectory`
    // lanza `MissingPluginException`, que impedía siquiera abrir la BD. Se
    // resuelve a un directorio temporal, así los tests son herméticos y no
    // tocan datos reales.
    tempDir = await Directory.systemTemp.createTemp('lili_test_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => tempDir.path,
    );

    // Inicializa la base de datos (Drift/NativeDatabase). Requiere el binario
    // nativo de sqlite3 disponible en el entorno de test.
    await DatabaseService.instance.initialize();
  });

  tearDownAll(() async {
    try {
      await tempDir.delete(recursive: true);
    } catch (_) {/* limpieza best-effort */}
  });

  setUp(() async {
    // Limpiar la base de datos de conversaciones y mensajes para cada test
    final db = DatabaseService.instance.db;
    await db.delete(db.messages).go();
    await db.delete(db.conversations).go();
    await db.delete(db.knowledgeChunks).go();
    await db.delete(db.documents).go();
    // Reiniciar testMode para cada test
    AppState.testMode = true;
  });

  final preguntar = find.byTooltip('Nuevo chat');

  Future<void> launchApp(WidgetTester tester) async {
    AppState.testMode = true;
    await tester.runAsync(() async {
      runApp(LiliApp(databaseService: DatabaseService.instance));
    });
    await tester.pumpAndSettle();
  }

  // Documento propio sembrado en el test (la app ya no trae contenido semilla).
  Future<void> sembrarDocumento() async {
    final db = DatabaseService.instance;
    final doc = await db.createDocument('guia_prueba.pdf');
    await db.saveChunk(KnowledgeChunk(
      id: 'chunk-prueba-1',
      documentId: doc.id,
      documentName: doc.name,
      content: 'La fotosíntesis convierte la luz solar en energía química '
          'dentro de los cloroplastos de las plantas.',
      chunkIndex: 0,
      embedding: const [],
    ));
  }

  testWidgets('Fuentes permite abrir el importador mientras Chat genera', (t) async {
    final estado = AppState()..isLoading = true;
    addTearDown(estado.dispose);
    await t.pumpWidget(ChangeNotifierProvider.value(
        value: estado, child: const MaterialApp(home: KnowledgeScreen())));
    await t.tap(find.text('Añadir documentos'));
    await t.pump();
    await t.pump(const Duration(milliseconds: 500));
    expect(find.text('Documentos'), findsOneWidget);
    expect(find.text('Ficheros de código'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('El primer toque abre el teclado sin crear un chat', (t) async {
    await launchApp(t);
    final campo = find.byKey(const ValueKey('primer-mensaje'));
    await t.ensureVisible(campo);
    await t.tap(campo);
    await t.pump();
    expect(t.testTextInput.isVisible, isTrue);
    t.testTextInput.enterText('Hola desde inicio');
    await t.pump();
    expect(find.text('Hola desde inicio'), findsOneWidget);
    expect(find.text('Nueva conversación'), findsNothing);
  });

  testWidgets('Fallo de escritura: primer mensaje y aviso de chat temporal', (t) async {
    AppState.testMode = true;
    final estado = _SinEscritura();
    addTearDown(estado.dispose);
    await t.pumpWidget(ChangeNotifierProvider<AppState>.value(
        value: estado, child: const MaterialApp(home: MainScreen())));
    await t.pump();
    final campo = find.byKey(const ValueKey('primer-mensaje'));
    await t.ensureVisible(campo);
    await t.enterText(campo, 'Hola sin almacenamiento');
    await t.testTextInput.receiveAction(TextInputAction.send);
    for (var i = 0; i < 15; i++) {
      await t.pump(const Duration(milliseconds: 100));
    }
    expect(find.textContaining('Chat temporal'), findsOneWidget);
    expect(estado.activeMessages.first.content, 'Hola sin almacenamiento');
    final id = estado.conversations.single.id;
    await estado.loadMessages(id);
    expect(estado.activeMessages.first.content, 'Hola sin almacenamiento');
    expect(t.takeException(), isNull);
  });

  testWidgets('Inicio de escritorio: la flecha guarda el primer mensaje una sola vez', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1280, 636);
    addTearDown(t.view.reset);
    await launchApp(t);
    final campo = find.byKey(const ValueKey('primer-mensaje'));
    await t.ensureVisible(campo);
    await t.enterText(campo, 'jjj');
    await t.pump();
    final boton = find.byTooltip('Enviar mensaje');
    await t.ensureVisible(boton);
    await t.tap(boton);
    for (var i = 0; i < 30; i++) {
      await t.pump(const Duration(milliseconds: 100));
      if (find.byType(MessageBubble).evaluate().length >= 2) break;
    }
    expect(find.textContaining('Chat temporal'), findsNothing);
    final db = DatabaseService.instance;
    final chats = await db.getConversations();
    final mensajes = await db.getMessages(chats.single.id);
    expect(mensajes.where((m) => m.content == 'jjj'), hasLength(1));
    expect(t.takeException(), isNull);
  });

  testWidgets('Plegar el menú conserva el borrador de Code', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1280, 720);
    addTearDown(t.view.reset);
    await launchApp(t);
    expect(find.text('LILI'), findsOneWidget);
    expect(find.text('Biblioteca'), findsOneWidget);
    expect(find.text('Centro de tareas'), findsOneWidget);
    expect(find.text('Seleccionar proyecto'), findsOneWidget);
    expect(find.text('Explorar inspiración'), findsOneWidget);
    await t.tap(find.text('Más'));
    await t.pumpAndSettle();
    await t.tap(find.text('Code').first);
    await t.pumpAndSettle();
    final campo = find.byType(TextField).last;
    await t.enterText(campo, 'Explicame la pantalla code_screen.dart');
    final ancho = t.getSize(campo).width;
    await t.tap(find.byTooltip('Minimizar menú'));
    await t.pumpAndSettle();
    expect(t.getSize(campo).width, greaterThanOrEqualTo(ancho));
    expect(find.text('Explicame la pantalla code_screen.dart'), findsOneWidget);
    await t.tap(find.byTooltip('Expandir menú'));
    await t.pumpAndSettle();
    expect(find.byTooltip('Minimizar menú'), findsOneWidget);
    expect(find.text('Explicame la pantalla code_screen.dart'), findsOneWidget);
  });

  testWidgets('Una cita abre el lector junto al chat y se puede cerrar', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1200, 680);
    addTearDown(t.view.reset);
    final estado = AppState();
    addTearDown(estado.dispose);
    await sembrarDocumento();
    final doc = (await DatabaseService.instance.getDocuments()).single;
    final cita = SourceCitation(
        chunkId: 'chunk-prueba-1', documentId: doc.id, documentName: doc.name, content: '');
    await t.pumpWidget(ChangeNotifierProvider.value(
        value: estado,
        child: MaterialApp(
            home: Scaffold(
                body: LectorCitas(
                    child: Builder(
                        builder: (ctx) => TextButton(
                            onPressed: () => abrirCita(ctx, cita),
                            child: const Text('Ver cita'))))))));
    await t.tap(find.text('Ver cita'));
    await t.pumpAndSettle();
    expect(find.byType(DocumentoScreen), findsOneWidget);
    expect(find.text('Ver cita'), findsOneWidget);
    await t.tap(find.byTooltip('Cerrar fuente'));
    await t.pumpAndSettle();
    expect(find.byType(DocumentoScreen), findsNothing);
  });

  testWidgets('LILI conserva el borrador entre modos y lo entrega al agente sin enviarlo',
      (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(1280, 720);
    addTearDown(t.view.reset);
    await launchApp(t);
    final campo = find.byKey(const ValueKey('primer-mensaje'));
    await t.enterText(campo, 'Revisa mi proyecto');
    await t.tap(find.byTooltip('Cambiar modo'));
    await t.pumpAndSettle();
    await t.tap(find.text('Programar').last);
    await t.pumpAndSettle();
    expect(t.widget<TextField>(campo).controller!.text, 'Revisa mi proyecto');
    await t.tap(find.byTooltip('Enviar mensaje'));
    await t.pumpAndSettle();
    expect(t.widget<TextField>(find.byType(TextField).last).controller!.text,
        endsWith('Revisa mi proyecto'));
    expect(find.byTooltip('Ejecutar agente'), findsOneWidget);
    await t.tap(find.text('Nuevo chat'));
    await t.pumpAndSettle();
    expect(t.widget<TextField>(campo).controller!.text, isEmpty);
    expect(await DatabaseService.instance.getConversations(), isEmpty);
  });

  // ── V1: Smoke test ──────────────────────────────────────────
  testWidgets('V1 - App arranca y muestra pantalla principal', (tester) async {
    await launchApp(tester);
    expect(find.text('LILI'), findsOneWidget);
    expect(find.byType(LogoLili), findsOneWidget);
    expect(find.byType(NavigationBar), findsNothing);
  });

  testWidgets('El robot abre el menú compartido en móvil y conserva el borrador', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(393, 830);
    addTearDown(t.view.reset);
    await launchApp(t);
    await t.enterText(find.byType(TextField).first, 'Mi borrador');
    for (final opcion in ['Biblioteca', 'Mi LILI', 'Nuevo chat']) {
      await t.tap(find.byTooltip('Abrir menú'));
      await t.pumpAndSettle();
      expect(find.text('Centro de tareas'), findsOneWidget);
      expect(find.descendant(of: find.byType(Drawer), matching: find.byType(LogoLili)), findsNWidgets(2));
      await t.tap(find.text(opcion).first);
      await t.pumpAndSettle();
      expect(find.byType(Drawer), findsNothing);
      expect(find.byType(NavigationBar), findsNothing);
    }
    expect(find.text('Mi borrador'), findsOneWidget);
  });

  // ── V2: Crear conversación y navegar ────────────────────────
  testWidgets('V2 - Crear conversación y navegar', (tester) async {
    await launchApp(tester);

    expect(find.text('Pregunta lo que quieras...'), findsOneWidget);
    await tester.tap(preguntar);
    await tester.pumpAndSettle();

    expect(find.byType(TextField), findsOneWidget);
    expect(find.byType(LogoLili), findsNothing);

    await tester.tap(find.byIcon(Icons.arrow_back_ios_rounded));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Buscar chats'));
    await tester.pumpAndSettle();
    expect(find.text('Nueva conversación'), findsWidgets);
  });

  // ── V3: Enviar mensaje sin modelo: avisa, no simula ─────────
  testWidgets('V3 - Sin modelo, el chat dice qué falta (no simula respuesta)', (tester) async {
    await launchApp(tester);

    await tester.tap(preguntar);
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), '¿Qué es la fotosíntesis?');
    await tester.tap(find.byIcon(Icons.arrow_upward_rounded));
    await tester.pump();
    for (int i = 0; i < 100; i++) {
      if (find.textContaining('No hay ningún modelo').evaluate().isNotEmpty) {
        break;
      }
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.pumpAndSettle();

    expect(find.byType(MessageBubble), findsNWidgets(2));
    expect(find.textContaining('No hay ningún modelo'), findsOneWidget);
  });

  // ── V4: RAG unitario ────────────────────────────────────────
  test('V4 - RAG recupera fragmentos de los documentos del usuario', () async {
    await sembrarDocumento();
    final chunks = await RagService.instance.retrieve('¿cómo funciona la fotosíntesis?', topK: 3);
    expect(chunks.isNotEmpty, true);
    expect(chunks.first.content.toLowerCase(), contains('fotosíntesis'));
  });

  // ── V5: Estado del motor sin modelo ─────────────────────────
  test('V5 - AppState sin modelo lo dice', () async {
    AppState.testMode = true;
    final state = AppState();
    await state.init();
    expect(state.engineLabel, 'Sin modelo cargado');
  });

  // ── V6: Ajustes → Gestión de modelos ────────────────────────
  testWidgets('V6 - Ajustes y gestión de modelos se cargan sin errores', (tester) async {
    await launchApp(tester);

    await tester.tap(find.byTooltip('Abrir menú'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mi LILI'));
    await tester.pumpAndSettle();
    expect(find.text('IA inactiva'), findsOneWidget);
    expect(find.text('Motor activo'), findsNothing);
    await tester.tap(find.text('IA inactiva'));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    await tester.tapAt(const Offset(10, 10));
    await tester.pumpAndSettle();
    expect(find.text('CLAVE API'), findsNothing);

    expect(find.byType(MosaicoLili), findsOneWidget);
    await tester.tap(find.text('Ajustes'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ajustes del motor'));
    await tester.pumpAndSettle();
    expect(find.text('Hilos de CPU'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Catálogo de modelos'));
    await tester.pumpAndSettle();
    expect(find.byType(ModelManagementScreen), findsOneWidget);
    expect(find.text('Filtrar catálogo'), findsOneWidget);
  });

  // ── V7: Contador de mensajes se actualiza ───────────────────
  testWidgets('V7 - Contador de mensajes se actualiza tras enviar mensaje', (tester) async {
    await launchApp(tester);

    await tester.tap(preguntar);
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'Test de contador');
    await tester.tap(find.byIcon(Icons.arrow_upward_rounded));
    for (int i = 0; i < 100; i++) {
      if (find.textContaining('No hay ningún modelo').evaluate().isNotEmpty) {
        break;
      }
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.arrow_back_ios_rounded));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Buscar chats'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Test de contador'), findsOneWidget);
    expect(find.text('2 mensajes'), findsOneWidget);
  });

  // ── V8: FTS5 search ────────────────────────────────────────
  test('V8 - FTS5 encuentra fragmentos por palabra clave', () async {
    await sembrarDocumento();
    final chunks =
        await DatabaseService.instance.searchRelevantChunks('cloroplastos energía', topK: 1);
    expect(chunks.isNotEmpty, isTrue);
    expect(chunks.first.content.toLowerCase(), contains('cloroplastos'));
  });

  // ── V9: Código importado se encuentra por nombre de función ─
  test('V9 - código importado: se busca por nombre de función y fichero', () async {
    final imp = codeDocumentFrom('proyecto', {
      'lib/calculos.dart': 'int calcularIndiceMasa(double peso, double talla) {\n'
          '  return (peso / (talla * talla)).round();\n}\n',
      'lib/otra.py': 'def saludar():\n    return "hola"\n',
      'imagen.bin': 'PNG\u0000\u0000binario',
    });
    expect(imp.hasError, isFalse);
    expect(imp.chunks, hasLength(2));
    final db = DatabaseService.instance;
    final doc = await db.createDocument(imp.fileName);
    for (final c in imp.chunks) {
      await db.saveChunk(c.copyWith(documentId: doc.id));
    }
    final r = await db.searchRelevantChunks('calcularIndiceMasa', topK: 2);
    expect(r, isNotEmpty);
    expect(r.first.content, contains('Archivo: lib/calculos.dart'));
    expect(r.first.metadata?['lenguaje'], 'dart');
  });
}
