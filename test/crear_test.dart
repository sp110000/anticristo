// Guiones, mallas y archivos de presentaciones y objetos 3D. Con LILI_TEST_MODEL y
// LILI_LLM_LIB, además, un modelo real los escribe; CREAR_SALIDA guarda lo hecho.
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lili/services/chat_template.dart';
import 'package:lili/services/crear/escena3d.dart';
import 'package:lili/services/crear/presentacion.dart' show Presentacion;
import 'package:lili/services/prompt_builder.dart';
import 'package:lili_llm/lili_llm.dart';
import 'package:xml/xml.dart';

double volumen(Iterable<Cara> m) => m.fold(0, (s, t) {
      final (a, b, c) = (t.a, t.b, t.c);
      return s +
          (a.$1 * (b.$2 * c.$3 - b.$3 * c.$2) -
                  a.$2 * (b.$1 * c.$3 - b.$3 * c.$1) +
                  a.$3 * (b.$1 * c.$2 - b.$2 * c.$1)) /
              6;
    });

void main() {
  const guion =
      'título: Los volcanes\n\nlámina: Qué son\n- Salida de magma\n- «A» & <b>\nnotas: Saludar.\n\nlámina: Tipos\n- Escudo';

  test(
      'el guion de una presentación se lee, también a medias, y se vuelve a escribir igual',
      () {
    final p = Presentacion.leer(guion)!;
    expect(p.guion, guion);
    expect(p.laminas.map((l) => l.titulo), ['Los volcanes', 'Qué son', 'Tipos']);
    expect(p.laminas[1].puntos, ['Salida de magma', '«A» & <b>']);
    expect(Presentacion.leer('título: X'), isNull);
    expect(
        Presentacion.leer('título: X\nlámina: Y\n- uno\n- do')!
            .laminas
            .last
            .puntos,
        ['uno', 'do']);
    // Sin gramática (iOS) un modelo escribe a su manera.
    final libre = Presentacion.leer(
        '## Título: **X**\n**Lámina 1:** Y\n* uno\n**Notas:** ya')!;
    expect(
        (libre.titulo, libre.laminas.last.titulo, libre.laminas.last.notas),
        ('X', 'Y', 'ya'));
  });

  test('el PPTX tiene todas las piezas a las que apunta', () {
    final zip =
        ZipDecoder().decodeBytes(Presentacion.leer('$guion\u0001')!.pptx());
    final f = {
      for (final x in zip) x.name: utf8.decode(x.content as List<int>)
    };
    for (final e in f.entries) {
      final x = XmlDocument.parse(e.value);
      if (!e.key.endsWith('.rels')) continue;
      final base = Uri.parse(
          '/${e.key.replaceFirst('_rels/', '').replaceFirst('.rels', '')}');
      for (final r in x.findAllElements('Relationship')) {
        expect(f,
            contains(base.resolve(r.getAttribute('Target')!).path.substring(1)),
            reason: e.key);
      }
    }
    expect(
        f.keys.where((n) => RegExp(r'^ppt/slides/slide\d+\.xml$').hasMatch(n)),
        hasLength(3));
    expect(f['ppt/slides/slide2.xml'], contains('«A» &amp; &lt;b&gt;'));
    expect(f['ppt/notesSlides/notesSlide2.xml'], contains('Saludar.'));
  });

  test('cada pieza es un cuerpo cerrado y con las caras hacia fuera', () {
    const lleno = {
      Forma.caja: 1.0,
      Forma.esfera: .52,
      Forma.cilindro: .78,
      Forma.cono: .26,
      Forma.anillo: .39,
      Forma.rueda: .78,
      Forma.prisma: .5
    };
    for (final f in Forma.values) {
      final m = Escena3D('x', [
        Pieza('x', f, 0xff0000, const (2, 2, 2), gira: const (20, 30, 40))
      ]).malla;
      expect(volumen(m) / 8, closeTo(lleno[f]!, .05), reason: f.name);
      final bordes = <String, int>{};
      String p(V3 v) =>
          [v.$1, v.$2, v.$3].map((x) => (x * 1e6).round()).join(',');
      for (final t in m) {
        for (final (a, b) in [(t.a, t.b), (t.b, t.c), (t.c, t.a)]) {
          bordes['${p(a)}>${p(b)}'] = 1;
        }
      }
      for (final b in bordes.keys) {
        final [x, y] = b.split('>');
        expect(bordes, contains('$y>$x'), reason: f.name);
      }
    }
  });

  test('el guion 3D se lee y los archivos cuadran', () {
    const g =
        'título: Mesa\ntablero: caja marrón 4 0.2 2\npatas: cilindro #123456 0.2 2 0.2 cuatro debajo de tablero\n'
        'jarrón: cono rojo 0.5 1 0.5 encima de tablero derecha gira 0 45 0';
    final e = Escena3D.leer(
        '$g\nesto no es una pieza\ntapa: caja rojo 1\ntítulo: Otra\nx: caja rojo 1 1 1')!;
    expect(e.guion, g);
    expect(e.cuerpos, hasLength(6));
    final stl = e.stl();
    expect(stl.length, 84 + 50 * e.malla.length);
    final glb = e.glb();
    final d = ByteData.sublistView(glb);
    expect(d.getUint32(0, Endian.little), 0x46546C67);
    expect(d.getUint32(8, Endian.little), glb.length);
    expect(
        jsonDecode(
            utf8.decode(glb.sublist(20, 20 + d.getUint32(12, Endian.little)))),
        containsPair('scene', 0));
    expect(Escena3D.leer('hola'), isNull);
    expect(Escena3D.seRepite('$g\nx: caja rojo'), isFalse);
    expect(Escena3D.seRepite('$g\npatas: caja rojo 1 1 1 debajo de tablero\n'),
        isTrue);
    expect(Escena3D.seRepite('$g\npatas: caja rojo 1 1 1 encima de tablero\n'),
        isFalse);
  });

  test('las partes se colocan donde se dice y se tocan', () {
    List<Cuerpo> c(String s) =>
        Escena3D.leer('título: x\ncuerpo: caja gris 2 2 2\n$s')!
            .cuerpos
            .skip(1)
            .toList();
    // El cuerpo va de 0 a 2 de alto y de -1 a 1 en lo demás.
    final brazos = c(
        'brazos: caja gris 0.4 1 0.4 dos a los lados del cuerpo arriba'
            .replaceAll('del ', 'de el '));
    expect(brazos.map((b) => b.en.$1.sign), [1, -1]);
    expect(brazos.first.en.$1, closeTo(1.19, .01));
    expect(brazos.first.en.$2, closeTo(1.5, .01));
    final patas = c(
        'patas: cilindro gris 0.2 1 0.2 cuatro debajo de cuerpo\npies: esfera negro 0.3 0.2 0.3 cuatro debajo de patas');
    expect(patas, hasLength(8));
    expect({
      for (final p in patas.take(4))
        '${p.en.$1.toStringAsFixed(1)} ${p.en.$3.toStringAsFixed(1)}'
    }, {
      '0.9 0.9',
      '0.9 -0.9',
      '-0.9 0.9',
      '-0.9 -0.9'
    });
    expect(patas.last.en.$2, lessThan(patas.first.en.$2));
    // En una esfera los ojos van sobre la superficie, no delante de ella.
    final ojos = Escena3D.leer(
            'título: x\ncabeza: esfera gris 2 2 2\nojos: esfera negro 0.2 0.2 0.2 dos delante de cabeza arriba')!
        .cuerpos;
    expect(ojos.last.en.$3, inInclusiveRange(.7, 1));
    // El segundo «encima» va sobre el primero, y un nombre que no existe no lo pierde.
    final torre = c(
        'cuello: caja gris 1 1 1 encima de cuerpo\ncabeza: caja gris 1 1 1 encima de cuerpo\nluz: caja gris 1 1 1 encima de nada');
    expect(torre.map((t) => t.en.$2.round()), [2, 3, 4]);
    final dos = c(
        'brazo: caja gris 1 1 1 a la izquierda de cuerpo\nbrazo: caja gris 1 1 1 a la derecha de cuerpo\nmano: esfera gris 1 1 1 debajo de brazo');
    expect(dos.map((t) => t.en.$1.sign), [-1, 1, -1, 1]);
    // Encima de sí misma, varias veces: no se queda dando vueltas.
    c('a: caja gris 1 1 1 encima de a\na: caja gris 1 1 1 encima de cuerpo\nb: caja gris 1 1 1 encima de a\na: caja gris 1 1 1 encima de b');
    c('b: caja gris 1 1 1 encima de cuerpo\ncuerpo: caja gris 1 1 1 encima de b\nd: caja gris 1 1 1 encima de cuerpo');
    final arbol = c('tronco: cilindro marrón 0.3 1 0.3 junto a cuerpo');
    expect((arbol.single.en.$1 > 1.5, arbol.single.en.$2), (true, .5));
  });

  final modelo = Platform.environment['LILI_TEST_MODEL'];
  test('un modelo real escribe los dos guiones', () async {
    final m = await LlamaModel.load(modelo!, nCtx: 4096);
    addTearDown(m.dispose);
    Future<String> pide(String s, String g, String q) => m
        .generate(
            const PromptBuilder().build(
                systemPrompt: s,
                history: const [],
                userMessage: q,
                template: modelo.contains('gemma')
                    ? ChatTemplate.gemma
                    : ChatTemplate.chatml),
            sampling: LlamaSampling(
                temperature: .2,
                nPredict: 1536,
                repeatPenalty: 1,
                gramatica: g))
        .join();
    final salida = Directory(Platform.environment['CREAR_SALIDA'] ??
        Directory.systemTemp.createTempSync('crear').path);
    final p = await pide(Presentacion.instrucciones, Presentacion.gramatica,
        'Los volcanes, para niños de 10 años. Cuatro láminas.');
    debugPrint(p);
    expect(Presentacion.leer(p)!.laminas.length, inInclusiveRange(2, 8));
    File('${salida.path}/volcanes.pptx')
        .writeAsBytesSync(Presentacion.leer(p)!.pptx());
    for (final q in ['Un robot amistoso', 'Una casa con tejado rojo']) {
      final e = await pide(Escena3D.instrucciones, Escena3D.gramatica, q);
      debugPrint(e);
      expect(Escena3D.leer(e)!.piezas.length, greaterThan(2));
      File('${salida.path}/${q.split(' ')[1]}.txt').writeAsStringSync(e);
    }
  },
      skip: modelo == null ? 'define LILI_TEST_MODEL' : null,
      timeout: const Timeout(Duration(minutes: 8)));
}
