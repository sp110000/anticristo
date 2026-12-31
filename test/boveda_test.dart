// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// La clave la guarda el sistema, no se pierde ni se inventa otra, y lo hablado no se
// puede leer en el disco. Con LILI_LLAVERO=1 se exige el del sistema de verdad.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lili/screens/cifrado_screen.dart';
import 'package:lili/services/boveda/boveda.dart';
import 'package:lili/services/boveda/custodia_sistema.dart';
import 'package:lili/services/code/consola/sesiones.dart';
import 'package:lili/services/code/repository.dart';

class _Lleno implements Llavero {
  final File f;
  _Lleno(this.f);
  @override
  String? lee() => f.existsSync() ? f.readAsStringSync() : null;
  @override
  void guarda(String valor) => f.writeAsStringSync(valor);
}

class _Roto implements Llavero {
  @override
  String? lee() => throw StateError('no hay');
  @override
  void guarda(String valor) => throw StateError('no hay');
}

void main() {
  late Directory d;
  setUp(() => d = Directory.systemTemp.createTempSync('boveda_'));
  tearDown(() => d.deleteSync(recursive: true));
  File registro() => File('${d.path}/clave.json');
  final espera = throwsA(isA<ClaveInaccesible>());

  group('texto', () {
    Boveda con(int n) => Boveda()..custodia = ({bool nueva = false}) async => (Uint8List(32)..[0] = n, Guarda.sistema);

    test('va y vuelve, distinto cada vez, y solo con su clave', () async {
      final a = con(1), b = con(2), sin = Boveda();
      await Future.wait([a.abre(), b.abre(), sin.abre()]);
      for (final t in ['', 'hola', 'ñandú 日本 \u{1F600}', 'x' * 100000]) {
        final c = a.cierra(t);
        expect(Boveda.cifrado(c), isTrue);
        expect(c, isNot(a.cierra(t)));
        expect(a.abreTexto(c), t);
        expect(b.abreTexto(c), isNull);
        expect(sin.abreTexto(c), isNull);
      }
      final c = a.cierra('hola');
      final i = c.length ~/ 2;
      expect(a.abreTexto(c.replaceRange(i, i + 1, c[i] == 'A' ? 'B' : 'A')), isNull, reason: 'tocado');
    });

    test('lo que no va cifrado se lee igual, aunque lo parezca', () async {
      final a = con(1);
      await a.abre();
      for (final t in ['hola', 'lili1: es una marca', '{"v":2}']) {
        expect(a.abreTexto(t), t);
      }
      expect(Boveda().cierra('hola'), 'hola', reason: 'sin custodia no cambia nada');
    });

    test('sin la clave se guarda en claro y lo cifrado no se pisa', () async {
      final a = con(1);
      await a.abre();
      final c = a.cierra('hola');
      final b = Boveda()..custodia = ({bool nueva = false}) async => throw const ClaveInaccesible('no');
      await b.abre();
      expect((b.guarda, b.motivo, b.cierra('x')), (Guarda.bloqueada, 'no', 'x'));
      expect(b.protege(c), isTrue);
      expect(b.protege('en claro') || b.protege(null) || a.protege(c), isFalse);
    });
  });

  test('llavero: la clave está en él y no en los archivos', () async {
    final l = _Lleno(File('${d.path}/llavero'));
    final (k, g) = await CustodiaSistema(d, 'x', llavero: l).clave();
    expect(g, Guarda.sistema);
    expect(registro().readAsStringSync(), '{"donde":"llavero"}');
    expect((await CustodiaSistema(d, 'x', llavero: l).clave()).$1, k);
    // Desaparece, o deja de responder: se dice, no se crea otra.
    l.f.deleteSync();
    await expectLater(CustodiaSistema(d, 'x', llavero: l).clave(), espera);
    await expectLater(CustodiaSistema(d, 'x', llavero: _Roto()).clave(), espera);
    expect(l.f.existsSync(), isFalse);
    // Hasta que la persona lo pide.
    expect((await CustodiaSistema(d, 'x', llavero: l).clave(nueva: true)).$1, isNot(k));
  });

  test('sin llavero, en un archivo que solo lee su dueño', () async {
    final (k, g) = await CustodiaSistema(d, 'x', llavero: _Roto()).clave();
    expect(g, Guarda.archivo);
    if (!Platform.isWindows) expect(registro().statSync().modeString(), 'rw-------');
    expect((await CustodiaSistema(d, 'x', llavero: _Roto()).clave()).$1, k);
    registro().writeAsStringSync('{');
    await expectLater(CustodiaSistema(d, 'x', llavero: _Roto()).clave(), espera);
  });

  test('sello: en el archivo va cifrada', () async {
    Future<Uint8List> sello(bool c, Uint8List x) async => Uint8List.fromList([for (final b in x) b ^ 0x5a]);
    final (k, g) = await CustodiaSistema(d, 'x', sello: sello).clave();
    expect(g, Guarda.sistema);
    expect(registro().readAsStringSync(), isNot(contains(base64.encode(k))));
    expect((await CustodiaSistema(d, 'x', sello: sello).clave()).$1, k);
    await expectLater(CustodiaSistema(d, 'x', sello: (_, __) async => throw StateError('otro equipo')).clave(), espera);
  });

  test('las sesiones de la terminal: lo nuevo y lo anterior, cifrado', () async {
    Directory('${d.path}/p').createSync();
    File('${d.path}/p/a.py').writeAsStringSync('x = 1\n');
    final repo = await LocalRepo.open('${d.path}/p');
    final s = SesionesConsola('/p', datos: d.path);
    void guarda(String t) => s.guardar(s.nueva()..titulo = t..dicho.add((true, t)), repo);
    List<String> archivos() => [for (final f in s.carpeta.listSync()) File(f.path).readAsStringSync()];
    guarda('secreto uno');
    expect(archivos().single, contains('secreto uno'));
    Boveda.instance.custodia = ({bool nueva = false}) async => (Uint8List(32), Guarda.sistema);
    await Boveda.instance.reintenta();
    try {
      await Future<void>.delayed(const Duration(milliseconds: 2));
      guarda('secreto dos');
      expect(s.lista().map((x) => x.dicho.single.$2), ['secreto dos', 'secreto uno']);
      expect(archivos(), hasLength(2));
      expect(archivos().every(Boveda.cifrado), isTrue);
    } finally {
      Boveda.instance.custodia = null;
      await Boveda.instance.reintenta();
    }
  });

  test('dos a la vez acaban con la misma', () async {
    final l = _Lleno(File('${d.path}/llavero'));
    final ks = await Future.wait([for (var i = 0; i < 4; i++) CustodiaSistema(d, 'x', llavero: l).clave()]);
    expect({for (final k in ks) base64.encode(k.$1)}, hasLength(1));
  });

  test('el sistema de verdad', () async {
    final n = 'LILI prueba $pid';
    final (k, g) = await CustodiaSistema(d, n).clave();
    if (Platform.environment['LILI_LLAVERO'] == '1') expect(g, Guarda.sistema);
    final (k2, g2) = await CustodiaSistema(d, n).clave();
    expect(g2, g);
    expect(k2, k);
    if (g == Guarda.sistema) {
      expect(registro().readAsStringSync(), isNot(contains(base64.encode(k))));
      final (otra, _) = await CustodiaSistema(d, n).clave(nueva: true);
      expect(otra, isNot(k));
      expect((await CustodiaSistema(d, n).clave()).$1, otra);
    }
  });

  testWidgets('Ajustes dice cómo se guardan, y qué hacer sin la clave', (t) async {
    final b = Boveda.instance;
    t.view.physicalSize = const Size(320, 700);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    for (final (g, dice) in [
      (Guarda.sistema, 'Cifradas'),
      (Guarda.archivo, 'Cifradas, con la clave en un archivo'),
      (Guarda.bloqueada, 'Sin cifrar por ahora'),
    ]) {
      b.custodia = ({bool nueva = false}) async =>
          g == Guarda.bloqueada ? throw const ClaveInaccesible('El sistema no ha dado la clave.') : (Uint8List(32), g);
      await b.reintenta();
      await t.pumpWidget(MaterialApp(home: CifradoScreen(key: ValueKey(g))));
      await t.pumpAndSettle();
      expect(find.text(dice), findsOneWidget);
      expect(find.text('Reintentar'), g == Guarda.bloqueada ? findsOneWidget : findsNothing);
      expect(t.takeException(), isNull);
    }
    await t.tap(find.text('Crear otra clave'));
    await t.pumpAndSettle();
    expect(find.textContaining('no se podrá leer nunca más'), findsOneWidget);
    b.custodia = null;
    await b.reintenta();
  });
}
