// El enlace dentro de la app. Se pasa de las dos formas:
//   flutter test test/enlace_app_test.dart                                    (apagado)
//   flutter test --dart-define=ANTICRISTO_ENLACE=true test/enlace_app_test.dart
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:vierordt/app_state.dart';
import 'package:vierordt/services/code/estudio.dart';
import 'package:vierordt/widgets/code/terminal_code.dart';
import 'package:vierordt/screens/settings_screen.dart';
import 'package:vierordt/services/chat_template.dart';
import 'package:vierordt/services/enlace/cliente_enlace.dart';
import 'package:vierordt/services/enlace/enlace.dart';
import 'package:vierordt/services/enlace/enlace_app.dart';
import 'package:vierordt/services/enlace/servidor_enlace.dart';
import 'package:vierordt/services/generation_coordinator.dart';
import 'package:vierordt/services/model_manager.dart';
import 'package:vierordt/services/server/local_api_server.dart';
import 'package:vierordt/services/uso_modelo.dart';

void main() {
  late Directory tmp;
  setUp(() {
    AppState.testMode = true;
    tmp = Directory.systemTemp.createTempSync('enlace_app');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'), (_) async => tmp.path);
  });
  tearDown(() => tmp.deleteSync(recursive: true));
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Ajustes solo lo enseña con el interruptor', (t) async {
    tester(Widget w) => t.pumpWidget(ChangeNotifierProvider(create: (_) => AppState(), child: MaterialApp(home: w)));
    t.view.physicalSize = const Size(900, 6000);
    addTearDown(t.view.reset);
    await tester(const SettingsScreen());
    await t.pump();
    expect(find.text('Otro equipo'), enlaceHabilitado ? findsOneWidget : findsNothing);
    if (enlaceHabilitado) {
      await t.tap(find.text('Otro equipo'));
      await t.pump();
      await t.pump(const Duration(milliseconds: 500));
      expect(find.text('Vincular solo para pruebas de Code'), findsOneWidget);
    }
    expect(find.textContaining('Conectar con mi PC'), enlaceHabilitado ? findsOneWidget : findsNothing);
    expect(find.textContaining('servidor propio'), enlaceHabilitado ? findsOneWidget : findsNothing);
    await t.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('Code solo ofrece el PC en la edición Enlace', (t) async {
    final estudio = Estudio();
    addTearDown(estudio.dispose);
    await t.pumpWidget(MaterialApp(home: Scaffold(body:
        TerminalCode(estudio: estudio, alPreparar: (_) {}))));
    expect(find.byTooltip('Probar en mi PC'), enlaceHabilitado ? findsOneWidget : findsNothing);
  });

  final m = ModelManager.instance;
  test('apagado, la app se niega a usar otro equipo', () async {
    await expectLater(
        m.usarRemoto(DestinoRemoto(nombre: 'x', url: Uri.parse('https://127.0.0.1:1'), token: 'k')),
        throwsA(isA<StateError>().having((e) => e.message, 'mensaje', contains('apagado'))));
  }, skip: enlaceHabilitado);

  test('encendido: el modelo del PC se usa como uno propio', () async {
    HttpOverrides.global = null;
    var ficha = <String, Object?>{'modelo': 'Llama', 'plantilla': 'llama3', 'ventana': 16384};
    String? recibido;
    final pc = ServidorEnlace(
      carpeta: Directory('${tmp.path}/pc'),
      ficha: () => ficha,
      motor: () async => (aviso: null, plantilla: ChatTemplate.llama3, generar: (p, o) async* {
        recibido = p;
        yield 'desde el PC';
      }),
    );
    await pc.abrir(puerto: 0, en: InternetAddress.loopbackIPv4);
    addTearDown(pc.cerrar);
    final d = await ClienteEnlace.emparejar(
        direccion: '127.0.0.1:${pc.puerto}', codigo: pc.emparejador.abrir(), nombre: 'móvil');
    await EnlaceApp.guardar(d);
    await EnlaceApp.guardar(d);
    expect((await EnlaceApp.destinos()).single.token, d.token);
    if (Platform.isLinux) {
      expect(File('${tmp.path}/enlace/destinos.json').statSync().modeString(), 'rw-------');
    }

    await m.usarRemoto(d);
    expect((m.activeModelName, m.activeTemplate, m.contextSize), ('Llama · PC', ChatTemplate.llama3, 16384));
    expect(m.isModelReady(ModelId.general), true);
    Future<String> generar() async => m.generateStream(
        contextId: await m.getContext(ModelId.general), prompt: 'pregunta').join();
    expect(await generar(), 'desde el PC');
    expect(recibido, 'pregunta');

    // Una plantilla que la app no conoce viaja entera.
    ficha = {'modelo': 'Rara', 'plantilla': 'propia', 'ventana': 4096, 'bos': '<s>', 'eos': '</s>',
        'jinja': "{{ bos_token }}{% for m in messages %}[{{ m['role'] }}]{{ m['content'] }}{{ eos_token }}{% endfor %}[assistant]"};
    await m.usarRemoto(d);
    expect((m.activeTemplate, m.contextSize), (ChatTemplate.propia, 4096));
    expect(formatChat(m.activeTemplate, const [TemplateTurn('user', 'hola')]), contains('[user]hola</s>[assistant]'));

    // Mientras responde a otro programa o equipo, el chat espera en vez de cortarlo.
    final motor = await LocalApiServer.instance.motor();
    final visto = <UsuarioModelo?>[];
    await for (final _ in motor.generar('x', const GenerationOptions())) {
      visto.add(m.uso.titular);
      expect(m.uso.impedimento(UsuarioModelo.chat), contains('Otro programa o equipo'));
    }
    expect(visto, [UsuarioModelo.otro]);
    expect(m.uso.titular, null);

    // Se libera y vuelve solo, como un modelo local.
    await m.liberarMemoria();
    expect(await generar(), 'desde el PC');

    // Este equipo no comparte lo que a su vez recibe de otro.
    final app = EnlaceApp.instance;
    app.servidor = null;
    await app.compartir();
    addTearDown(app.dejarDeCompartir);
    final otro = await ClienteEnlace.emparejar(direccion: '127.0.0.1:${app.servidor!.puerto}',
        codigo: app.servidor!.emparejador.abrir(), nombre: 'otro');
    final c = ClienteEnlace(otro);
    final f = await c.ficha();
    await expectLater(
        c.completar('x', modelo: f.modelo, paradas: const [], corte: Future.any(const [])),
        throwsA(isA<EnlaceException>().having((e) => e.mensaje, 'mensaje', contains('también está usando'))));

    // Si el PC se apaga, se dice; y se puede volver a un modelo propio.
    await pc.cerrar();
    await expectLater(generar(), throwsA(anything));
    await EnlaceApp.olvidar(d);
    expect(await EnlaceApp.destinos(), isEmpty);
  }, skip: !enlaceHabilitado);
}
