import 'dart:convert';
import 'dart:io' show Directory;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:vierordt/models/message.dart';
import 'package:vierordt/services/internet/busqueda_internet.dart';
import 'package:vierordt/widgets/dialogo_internet.dart';
import 'package:vierordt/widgets/message_bubble.dart';

const _wiki = '{"query":{"pages":{"9":{"pageid":9,"index":2,"title":"B","extract":"dos"},'
    '"5":{"pageid":5,"index":1,"title":"Á [x]","extract":"uno\\n  más"}}}}';
const _alex = '{"results":[{"id":"https://openalex.org/W1","doi":"https://doi.org/10.1/x",'
    '"display_name":"<i>Hojas</i>","publication_year":2020,'
    '"abstract_inverted_index":{"verde":[1,3],"la":[0],"hoja":[2]}}]}';
const _stack = '{"items":[{"title":"A &amp; B","question_id":7,"excerpt":"List&lt;int&gt; x"}]}';

void main() {
  final b = BusquedaInternet.instance;
  final dir = Directory.systemTemp.createTempSync('internet-test-');
  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'),
            (_) async => dir.path);
  });
  tearDownAll(() => dir.deleteSync(recursive: true));
  tearDown(() async {
    if (b.activo) await b.cambiar(false);
  });

  test('apagada por defecto: no hace ninguna petición', () async {
    var n = 0;
    final c = MockClient((_) async => http.Response('${n++}', 200));
    await expectLater(
        b.buscar('hola', {...FuenteInternet.values}, cliente: c), throwsStateError);
    expect(n, 0);
  });

  test('solo consulta las fuentes marcadas y solo envía el texto aprobado', () async {
    await b.cambiar(true);
    final vistas = <Uri>[];
    final c = MockClient((r) async {
      vistas.add(r.url);
      return http.Response.bytes(utf8.encode(_wiki), 200);
    });
    final r = await b.buscar(' ¿qué es? & más ', {FuenteInternet.wikipedia}, cliente: c);
    expect(vistas.single.host, 'es.wikipedia.org');
    expect(vistas.single.queryParameters['gsrsearch'], '¿qué es? & más');
    expect(r.resultados.map((x) => (x.titulo, x.texto, x.url)), [
      ('Á [x]', 'uno más', 'https://es.wikipedia.org/?curid=5'),
      ('B', 'dos', 'https://es.wikipedia.org/?curid=9'),
    ]);
  });

  test('una fuente que falla se dice y no impide usar las demás', () async {
    await b.cambiar(true);
    final c = MockClient((r) async => switch (r.url.host) {
          'es.wikipedia.org' => http.Response('', 429),
          'api.openalex.org' => http.Response(_alex, 200),
          _ => http.Response('<html>', 200),
        });
    final r = await b.buscar('hojas', {...FuenteInternet.values}, cliente: c);
    expect(r.resultados.single.titulo, 'Hojas (2020)');
    expect(r.resultados.single.texto, 'la verde hoja verde');
    expect(r.fallos, [contains('demasiadas búsquedas'), contains('no reconocida')]);
  });

  test('texto de Stack Overflow, sin etiquetas ni entidades', () {
    final x = BusquedaInternet.leer(FuenteInternet.programacion, _stack).single;
    expect((x.titulo, x.texto, x.url),
        ('A & B', 'List<int> x', 'https://stackoverflow.com/q/7'));
  });

  test('los enlaces los pone la app y un título no puede romperlos', () {
    final c = BusquedaInternet.comoContexto(BusquedaInternet.leer(FuenteInternet.wikipedia, _wiki));
    expect(BusquedaInternet.enlaces(c), contains(r'1. [Á \[x\]](<https://es.wikipedia.org/?curid=5>)'));
    expect(BusquedaInternet.enlaces([]), '');
  });

  testWidgets('el diálogo enseña el texto y cancelar no envía nada', (t) async {
    await t.pumpWidget(MaterialApp(home: Scaffold(body: Builder(builder: (c) =>
        TextButton(onPressed: () => pedirBusqueda(c, 'mi duda'), child: const Text('ir'))))));
    await t.tap(find.text('ir'));
    await t.pumpAndSettle();
    expect(find.widgetWithText(TextField, 'mi duda'), findsOneWidget);
    expect(find.textContaining('Solo sale este texto'), findsOneWidget);
    await t.tap(find.text('Cancelar'));
    await t.pumpAndSettle();
    expect(find.byType(DialogoInternet), findsNothing);
  });

  testWidgets('las tres fuentes y el teclado caben en un teléfono pequeño', (t) async {
    t.view.devicePixelRatio = 1;
    t.view.physicalSize = const Size(320, 568);
    t.view.viewInsets = const FakeViewPadding(bottom: 250);
    addTearDown(t.view.reset);
    await t.pumpWidget(const MaterialApp(home: Scaffold(body: DialogoInternet(texto: 'x'))));
    await t.ensureVisible(find.textContaining('Stack Overflow'));
    expect(find.text('Buscar'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('activar exige decir que sí', (t) async {
    late BuildContext ctx;
    await t.pumpWidget(MaterialApp(home: Builder(builder: (c) {
      ctx = c;
      return const SizedBox();
    })));
    final r = activarInternet(ctx);
    await t.pumpAndSettle();
    await t.tap(find.text('Ahora no'));
    await t.pumpAndSettle();
    expect(await r, isFalse);
    expect(b.activo, isFalse);
  });

  testWidgets('una respuesta no puede cargar imágenes de la red', (t) async {
    await t.pumpWidget(MaterialApp(home: Scaffold(body: MessageBubble(
        message: ChatMessage(id: '1', conversationId: 'c', role: MessageRole.assistant,
            content: 'hola ![foto](https://malo.example/?d=secreto)', timestamp: DateTime(2026))))));
    // El logotipo de la burbuja sí es una imagen, pero empaquetada.
    expect(t.widgetList<Image>(find.byType(Image)).where((i) => i.image is NetworkImage), isEmpty);
    expect(find.textContaining('foto', findRichText: true), findsWidgets);
  });
}
