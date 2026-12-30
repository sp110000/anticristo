// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Varias propuestas a la vez: elige la ejecución, nunca el modelo ni el orden.
import 'package:test/test.dart';
import 'package:vierordt/services/code/context_policy.dart';
import 'package:vierordt/services/code/js_local.dart';
import 'package:vierordt/services/code/memory_repo.dart';
import 'package:vierordt/services/code/code_agent.dart';
import 'package:vierordt/services/code/tarea_code.dart';

const _f = '```';
String write(String ruta, String c) => '{"tool":"write","file":"$ruta"}\n$_f\n$c\n$_f\n';
String doble(String cuerpo) => write('src/doble.js', 'module.exports = function doble(n) {\n  $cuerpo\n};');

MemoryRepo proyecto() => MemoryRepo({
      'src/doble.js': 'module.exports = function doble(n) {\n  return n * 2;\n};\n',
      'test/doble.test.js': "const test = require('node:test');\nconst a = require('node:assert');\n"
          "const doble = require('../src/doble');\n"
          "test('doble', () => a.equal(doble(4), 8));\ntest('cero', () => a.equal(doble(0), 0));\n",
    });

void main() {
  final skip = JsLocal.disponible ? null : 'define ANTICRISTO_JS_LIB';
  const encargo = 'Haz que doble trate los textos numéricos como números';

  Future<(MemoryRepo, TareaCode, List<String>, List<List<double>>)> corre(
      List<String> propuestas, {bool cortadas = false, String pide = encargo, bool conVarios = true}) async {
    final r = proyecto(), registro = <String>[], pedidas = <List<double>>[];
    final t = TareaCode(r, const ContextPolicy(8192),
        (s, x, {maxTokens, temperatura}) async => x.contains('sin código, un plan')
            ? '1. Convertir n.'
            : doble('return n * 3;'), // rompe las pruebas originales
        registro.add, () => false,
        varios: !conVarios ? null : (s, x, temperaturas, {gramatica, maxTokens}) async {
          pedidas.add(temperaturas);
          return [for (final p in propuestas) (texto: p, cortada: cortadas)];
        })
      ..aFondo = false;
    await t.ejecutar(pide, ModoCode.programar);
    return (r, t, registro, pedidas);
  }

  test('gana la que pasa las pruebas, aunque no sea la primera', () async {
    final (r, t, registro, pedidas) = await corre([
      doble('return n +'), // no se puede ejecutar
      doble('return n * 5;'), // rompe
      doble('return Number(n) * 2;'),
    ]);
    expect(r.files.contents('src/doble.js'), contains('Number(n) * 2'));
    expect(t.concursos, 1);
    expect(registro.join('\n'), contains('3 propuestas, 3 distintas: una pasa las pruebas'));
    expect(registro.where((l) => l.startsWith('Archivo · modificado')), hasLength(1),
        reason: 'las que se descartan no llenan el registro');
    expect(pedidas.single, hasLength(4));
    expect(pedidas.single.toSet(), hasLength(4), reason: 'cada una explora algo distinto');
  }, skip: skip);

  test('entre las que pasan, la que el modelo repite', () async {
    final (r, _, _, _) = await corre([
      doble('return n * 2 || 0;'),
      doble('return +n * 2;'),
      doble('return +n * 2;'),
    ]);
    expect(r.files.contents('src/doble.js'), contains('+n * 2'));
  }, skip: skip);

  test('el ejemplo de la persona pesa más que pasar las pruebas', () async {
    final (r, _, registro, _) = await corre([
      doble('return n * 2; // igual'),
      doble('return n * 2; // igual'),
      doble("return typeof n === 'string' ? n + n : n * 2;"),
    ], pide: "Haz que doble repita los textos: doble('ab') da 'abab'");
    expect(r.files.contents('src/doble.js'), contains('n + n'));
    expect(registro.join('\n'), contains('una pasa las pruebas.'));
  }, skip: skip);

  test('si ninguna sirve no se queda con código roto', () async {
    final (r, _, _, pedidas) = await corre([doble('return n +'), doble('return 7;'), 'no sé']);
    expect(r.files.contents('src/doble.js'), isNot(contains('n +')));
    expect(pedidas.length, greaterThan(1));
  }, skip: skip);

  test('sin varias respuestas el motor sigue de una en una', () async {
    final (_, t, registro, _) = await corre(const [], conVarios: false);
    expect(t.concursos, 0);
    expect(registro.join('\n'), contains('se intenta de otra forma'));
    final (_, t2, _, pedidas) = await corre(const []);
    expect(t2.concursos, 0, reason: 'el motor no pudo: ronda normal');
    expect(pedidas, isNotEmpty);
  }, skip: skip);
}
