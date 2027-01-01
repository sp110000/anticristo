// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Un archivo que no cabe en una respuesta se cambia pieza a pieza.
import 'package:lili/services/code/code_agent.dart';
import 'package:lili/services/code/context_policy.dart';
import 'package:lili/services/code/js_local.dart';
import 'package:lili/services/code/memoria_proyecto.dart';
import 'package:lili/services/code/memory_repo.dart';
import 'package:lili/services/code/tarea_code.dart';
import 'package:test/test.dart';

final _largo = [
  for (var i = 0; i < 160; i++) 'function util$i(x) {\n  const y = x + $i;\n  return y;\n}\n',
  'function precio(n) {\n  if (n > 10) return n * 2;\n  return n;\n}\n',
  'module.exports = { precio, util0 };\n',
].join('\n');

MemoryRepo proyecto() => MemoryRepo({
      'src/tienda.js': _largo,
      'test/tienda.test.js': "const test = require('node:test');\nconst a = require('node:assert');\n"
          "const t = require('../src/tienda');\n"
          "test('precio', () => a.equal(t.precio(20), 40));\ntest('util', () => a.equal(t.util0(1), 1));\n",
    });

/// Cambia la línea que contiene [busca] por [nueva].
String responde(String entrada, String busca, String nueva) {
  final n = RegExp('^(\\d+)\\| .*${RegExp.escape(busca)}', multiLine: true).firstMatch(entrada)![1];
  return 'Causa: la condición no cubre el límite.\nLíneas $n-$n\n```js\n$nueva\n```\n';
}

void main() {
  String? memoria;
  final skip = JsLocal.disponible ? null : 'define LILI_JS_LIB';
  const encargo = 'precio(10) da 10 y debe dar 20: el descuento empieza en 10';

  Future<(MemoryRepo, List<String>, List<String>)> corre(String Function(int n, String x) modelo,
      {String pide = encargo}) async {
    memoria = null;
    final r = proyecto()
      ..memoriaLee = (() async => memoria)
      ..memoriaEscribe = ((t) async => memoria = t);
    final registro = <String>[], entradas = <String>[];
    final t = TareaCode(r, const ContextPolicy(8192), (s, x, {maxTokens, temperatura}) async {
      entradas.add(x);
      return modelo(entradas.length, x);
    }, registro.add, () => false, conMemoria: true)
      ..aFondo = false;
    await t.ejecutar(pide, ModoCode.programar);
    return (r, registro, entradas);
  }

  test('enseña la función, cambia solo sus líneas y no pide copiar lo viejo', () async {
    final (r, registro, entradas) = await corre((_, x) =>
        responde(x, 'n > 10', 'if (n >= 10) return n * 2;'));
    expect(r.files.contents('src/tienda.js'), _largo.replaceFirst('n > 10', 'n >= 10'));
    expect(entradas.first.length, lessThan(12000));
    expect(entradas.first, isNot(contains('"tool"')));
    expect(registro.join('\n'), allOf(contains('Archivos largos'), contains('Causa ·')));
  }, skip: skip);

  test('una parte que vuelve igual dos veces deja el sitio a otra, y el archivo no se toca', () async {
    final vistas = <String>[];
    final (r, registro, _) = await corre((n, x) {
      final m = RegExp(r'^(\d+)\| (.+\S.*)$', multiLine: true).firstMatch(x)!;
      vistas.add(m[2]!);
      return 'Causa: no lo sé.\nLíneas ${m[1]}-${m[1]}\n```\n${m[2]}\n```\n';
    });
    expect(r.files.conCambios, isFalse);
    for (final v in vistas.toSet()) {
      expect(vistas.where((x) => x == v).length, lessThan(3));
    }
    expect(vistas.toSet().length, greaterThan(1));
    expect(registro.join('\n'), contains('las líneas están igual que antes'));
  }, skip: skip);

  test('un cambio deshecho no se vuelve a probar: se le dice y se mira en otro sitio', () async {
    // Rompe lo que antes pasaba, una y otra vez, hasta que esa parte ya no se enseña.
    final (r, registro, entradas) = await corre((_, x) => x.contains('n > 10')
        ? responde(x, 'n > 10', 'if (n > 10) return n * 3;')
        : 'Causa: no lo sé.\n');
    expect(registro.where((l) => l.startsWith('Archivo · modificado')), hasLength(1), reason: registro.join('\n'));
    expect(entradas.join(), contains('ya se probó y se deshizo'));
    expect(entradas.last, isNot(contains('if (n > 10) return n * 2')));
    expect(r.files.conCambios, isFalse);
  }, skip: skip);

  test('lo que rompe el agente y luego deshace no se recuerda como error del proyecto', () async {
    final (r, _, entradas) = await corre((n, x) => n == 1
        ? responde(x, 'n > 10', 'if (n > 10) return n * 3;')
        : responde(x, 'n > 10', 'if (n >= 10) return n * 2;'));
    expect(entradas.length, greaterThan(1));
    expect(r.files.contents('src/tienda.js'), contains('n >= 10'));
    final m = MemoriaProyecto.leer(memoria);
    expect(m.indice, isNotEmpty, reason: 'la memoria se ha escrito');
    expect(m.errores, isEmpty);
  }, skip: skip);

  test('un archivo corto se trabaja como siempre', () async {
    final r = MemoryRepo({'src/a.js': 'exports.a = () => 1;\n'});
    String? sistema;
    final t = TareaCode(r, const ContextPolicy(8192), (s, x, {maxTokens, temperatura}) async {
      if (!x.contains('sin código, un plan')) sistema ??= s;
      return '{"tool":"write","file":"src/a.js"}\n```\nexports.a = () => 2;\n```\n';
    }, (_) {}, () => false)
      ..aFondo = false;
    await t.ejecutar('a() debe dar 2', ModoCode.programar);
    expect(sistema, contains('"tool":"replace"'));
    expect(r.files.contents('src/a.js'), contains('=> 2'));
  });
}
