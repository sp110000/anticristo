// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
import 'dart:convert';
import 'dart:io';

import 'package:anticristo_cuerpo/anticristo_cuerpo.dart';
import 'package:test/test.dart';

import 'mision_test.dart' show ficha;

void main() {
  const bueno = '{"motivo":"ver el campo","pasos":[{"accion":"despegar","altura":10},{"accion":"ir","x":10,"y":10},{"accion":"volver"}]}';
  const lejos = '{"pasos":[{"accion":"despegar","altura":10},{"accion":"ir","x":500,"y":10},{"accion":"volver"}]}';
  late List<List<Map<String, String>>> visto;
  Planificador con(List<String> respuestas) {
    visto = [];
    var i = 0;
    return Planificador(ficha('dron'), (m) async {
      visto.add([...m]);
      return respuestas[i < respuestas.length ? i++ : respuestas.length - 1];
    });
  }

  test('las instrucciones dicen lo que la ficha permite, y nada de otras máquinas', () {
    final d = Planificador(ficha('dron'), (_) async => '').instrucciones;
    expect(d, allOf(contains('(40, 0)'), contains('menos de 16 m'), contains('de 2 a 40 m'), contains('aterrizar')));
    final a = Planificador(ficha('auto'), (_) async => '').instrucciones;
    expect(a, allOf(isNot(contains('despegar')), isNot(contains('altura')), contains('parar')));
  });

  test('a la primera', () async {
    final p = await con([bueno]).planea('da una vuelta');
    expect(p.mision!.pasos, hasLength(3));
    expect(p.intentos, 1);
  });

  test('se le dice qué está mal y lo corrige', () async {
    final p = await con([lejos, bueno]).planea('da una vuelta');
    expect(p.mision, isNotNull);
    expect(p.intentos, 2);
    expect(visto[1].last['content'], allOf(contains('Paso 2'), contains('zona permitida')));
    expect(visto[1], hasLength(4));
  });

  test('si no lo arregla, no hay misión', () async {
    final p = await con([lejos]).planea('vete lejos');
    expect(p.mision, isNull);
    expect(p.intentos, 4);
    expect(p.errores.single, contains('zona permitida'));
    expect(visto.last, hasLength(4), reason: 'no se acumulan los intentos');
  });

  test('puede decir que no, pero se le pregunta dos veces', () async {
    var p = await con(['{"no_puedo":"no tiene cámara"}']).planea('haz una foto');
    expect(p.noPuedo, 'no tiene cámara');
    expect(p.mision, isNull);
    expect(p.intentos, 2);
    // Se negó por una cuenta mal hecha y al insistir sale.
    p = await con(['{"no_puedo":"queda a menos de 16 m"}', bueno]).planea('da una vuelta');
    expect(p.mision, isNotNull);
    expect(visto[1].last['content'], contains('las comprueba el programa'));
  });

  test('lo que sobra tras «volver» se quita solo si no significa nada', () async {
    String plan(String fin) => '{"pasos":[{"accion":"despegar","altura":10},{"accion":"ir","x":10,"y":10},$fin]}';
    for (final fin in [
      '{"accion":"volver"},{"accion":"aterrizar"}',
      '{"accion":"volver","x":0,"y":0,"altura":10,"velocidad":5}',
      '{"accion":"volver"},{"accion":"parar"}',
    ]) {
      expect((await con([plan(fin)]).planea('x')).mision!.pasos, hasLength(3), reason: fin);
    }
    for (final fin in [
      '{"accion":"volver","x":20,"y":0}', // quiere ir a otro sitio
      '{"accion":"volver"},{"accion":"ir","x":5,"y":5}',
      '{"accion":"aterrizar"},{"accion":"volver"}', // bajar y volver a subir
      '{"accion":"aterrizar","x":20,"y":0}',
    ]) {
      expect((await con([plan(fin)]).planea('x')).mision, isNull, reason: fin);
    }
  });

  test('avisa de los números del encargo que no están en el plan', () async {
    var p = await con([bueno]).planea('Sube a 300 metros, ve a x=10, y=10 y vuelve');
    expect(p.avisos.single, contains('300'));
    p = await con([bueno]).planea('Sube a 10 metros, ve 10,0 al este y vuelve');
    expect(p.avisos, isEmpty);
  });

  test('avisa si se pide algo que la máquina no hace, diga lo que diga el modelo', () async {
    for (final e in ['Suelta la carga en x=10, y=10', 'Drop the box at 10, 10', 'Graba un vídeo a 10 metros',
        'Persigue a esa persona']) {
      expect((await con([bueno]).planea(e)).avisos, anyElement(contains('solo se mueve')), reason: e);
    }
    for (final e in ['Sube a 10 metros, espera y vuelve', 'Ve al norte 10 metros a dejarte ver y vuelve', 'Vuela hacia el este']) {
      expect((await con([bueno]).planea(e)).avisos, isEmpty, reason: e);
    }
    const plan = '{"pasos":[{"accion":"despegar","altura":60},{"accion":"ir","x":100,"y":100},{"accion":"volver"}]}';
    Future<Plan> planea(String e) => Planificador(ficha('planeador'), (_) async => plan).planea(e);
    final p = await planea('Aterriza en x=100, y=100');
    expect(p.mision, isNotNull, reason: '${p.errores}');
    expect(p.avisos, anyElement(contains('en la base')));
    expect((await planea('Pasa por x=100, y=100 y aterriza en la base')).avisos, isEmpty);
  });

  test('si una zona prohibida corta el paso, dice por dónde rodearla, y vale', () async {
    String por(List<(int, int)> l) => jsonEncode({
          'pasos': [
            {'accion': 'despegar', 'altura': 12},
            for (final (x, y) in l) {'accion': 'ir', 'x': x, 'y': y},
            {'accion': 'volver'},
          ]
        });
    await con([por([(75, 0)])]).planea('x');
    final m = RegExp(r'Pasa antes por x=(-?\d+), y=(-?\d+)').firstMatch(visto[1].last['content']!)!;
    final r = (int.parse(m[1]!), int.parse(m[2]!));
    final p = await con([por([r, (75, 0), r])]).planea('x');
    expect(p.mision, isNotNull, reason: '$r ${p.errores}');
  });

  test('borradores, texto alrededor y llaves dentro de cadenas', () async {
    final p = await con(['<think>quizá $lejos o { mal</think>\n```json\n${bueno.replaceFirst('ver el campo', r'ver } y \" {')}\n```']).planea('x');
    expect(p.mision!.motivo, 'ver } y " {');
  });

  test('respuestas rotas', () async {
    for (final r in ['', '{', '{"pasos":', 'null', '[1,2]', '{"pasos":{"a":1}}', '"' * 5000]) {
      final p = await con([r]).planea('x');
      expect(p.mision, isNull, reason: r);
      expect(p.errores, isNotEmpty);
    }
  });

  test('solo pregunta a un modelo de este equipo', () async {
    expect(() => modeloLocal(Uri.parse('https://api.example.com/v1')), throwsArgumentError);
    expect(() => modeloLocal(Uri.parse('http://192.168.1.5:8080/v1')), throwsArgumentError);
    final s = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    s.listen((q) async {
      final c = jsonDecode(await utf8.decodeStream(q)) as Map;
      final bien = q.uri.path == '/v1/chat/completions' && q.headers.value('authorization') == 'Bearer abc' && c['messages'] is List;
      q.response.statusCode = bien ? 200 : 400;
      q.response.headers.contentType = ContentType.json;
      q.response.write(jsonEncode({'choices': [{'message': {'content': bueno}}]}));
      await q.response.close();
    });
    addTearDown(() => s.close(force: true));
    final p = await Planificador(ficha('dron'), modeloLocal(Uri.parse('http://127.0.0.1:${s.port}/v1'), clave: 'abc')).planea('x');
    expect(p.mision, isNotNull);
    final sin = modeloLocal(Uri.parse('http://127.0.0.1:${s.port}/v1'));
    expect(sin(const []), throwsA(isA<HttpException>()));
  });
}
