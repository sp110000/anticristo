import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vierordt/services/model_manager.dart';
import 'package:vierordt/services/platform/trabajo_en_curso.dart';
import 'package:vierordt/services/uso_modelo.dart';

void main() {
  final enlace = TestWidgetsFlutterBinding.ensureInitialized();
  final t = TrabajoEnCurso.instance;
  final llamadas = <MethodCall>[];
  Object? falla;

  setUp(() {
    llamadas.clear();
    falla = null;
    enlace.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('anticristo/trabajo'), (c) async {
      llamadas.add(c);
      if (falla != null) throw falla!;
      return null;
    });
  });

  test('el aviso dice qué se hace, sin datos de la persona', () {
    expect(TrabajoEnCurso.motivo(UsuarioModelo.code, ModelState.ready),
        'Intelligence Code está trabajando');
    expect(TrabajoEnCurso.motivo(null, ModelState.downloading), 'Descargando el modelo');
    expect(TrabajoEnCurso.motivo(null, ModelState.ready), isNull);
  });

  test('empieza y termina una vez con cada reserva del modelo', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    final m = ModelManager.instance;
    t.vigilar(m);
    expect(m.uso.ocupar(UsuarioModelo.code), isTrue);
    expect(t.activo, isTrue);
    expect(m.uso.ocupar(UsuarioModelo.chat), isFalse);
    m.uso.liberar(UsuarioModelo.chat); // no es suyo: sin efecto
    expect(t.activo, isTrue);
    m.uso.liberar(UsuarioModelo.code);
    expect(t.activo, isFalse);
    await pumpEventQueue();
    expect(llamadas.map((c) => c.method), ['empezar', 'terminar']);
    expect(llamadas.first.arguments['pedir'], isTrue);
  });

  test('para una respuesta corta del chat no pide el permiso de avisos', () async {
    t.cambiar(TrabajoEnCurso.motivo(UsuarioModelo.chat, ModelState.ready));
    t.cambiar(null);
    await pumpEventQueue();
    expect(llamadas.first.arguments['pedir'], isFalse);
  });

  test('si Android no deja, todo sigue como antes: se suelta el modelo al salir', () async {
    falla = PlatformException(code: 'segundo_plano');
    t.cambiar('x');
    await pumpEventQueue();
    expect(t.activo, isFalse);
  });
}
