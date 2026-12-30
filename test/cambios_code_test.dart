// Borrar, mover, permisos y límites: el modelo es un guion y lo que se comprueba
// es lo que decide el código.
import 'dart:io';

import 'package:test/test.dart';
import 'package:vierordt/services/code/accion_modelo.dart';
import 'package:vierordt/services/code/aislamiento.dart';
import 'package:vierordt/services/code/cambios.dart';
import 'package:vierordt/services/code/code_agent.dart';
import 'package:vierordt/services/code/context_policy.dart';
import 'package:vierordt/services/code/js_local.dart';
import 'package:vierordt/services/code/medidor.dart';
import 'package:vierordt/services/code/memory_repo.dart';
import 'package:vierordt/services/code/mudanza.dart';
import 'package:vierordt/services/code/permisos.dart';
import 'package:vierordt/services/code/project_team.dart';
import 'package:vierordt/services/code/repository.dart';
import 'package:vierordt/services/code/tarea_code.dart';
import 'package:vierordt/services/code/vigilante.dart';

const _f = '```';
String write(String ruta, String c) => '{"tool":"write","file":"$ruta"}\n$_f\n$c\n$_f\n';

MemoryRepo proyecto() => MemoryRepo({
      'src/saludo.js': "module.exports = (n) => 'Hola, ' + n;\n",
      'src/viejo.js': 'module.exports = 1;\n',
      'src/uso.js': "const saludo = require('./saludo');\nmodule.exports = () => saludo('Ana');\n",
      'test/saludo.test.js': "const test = require('node:test');\nconst a = require('node:assert');\n"
          "const s = require('../src/saludo');\ntest('saluda', () => a.equal(s('Ana'), 'Hola, Ana'));\n",
    });

Future<bool> si(String a, String b, String c) async => true;

Future<ResultadoTarea> tarea(LocalRepo r, String encargo, String Function(String) guion,
        {Vigilante? vigilante, List<String>? registro}) =>
    TareaCode(r, const ContextPolicy(8192), (s, x, {maxTokens, temperatura}) async => guion('$s\n$x'),
            (t) => registro?.add(t), () => false, vigilante: vigilante)
        .ejecutar(encargo, ModoCode.programar);

void main() {
  test('borrar y mover salen en el parche, se deshacen y vuelven', () async {
    final r = proyecto();
    final antes = r.files.foto();
    expect(await r.files.execute({'tool': 'delete', 'file': 'src/viejo.js'}, si), contains('borrado'));
    expect(await r.files.execute({'tool': 'move', 'file': 'src/saludo.js', 'to': 'lib/es/hola.js'}, si),
        contains('Imports corregidos en src/uso.js, test/saludo.test.js'));
    expect(r.files.contents('src/uso.js'), contains("require('../lib/es/hola')"));
    expect(r.files.contents('test/saludo.test.js'), contains("require('../lib/es/hola')"));
    expect({for (final c in r.cambios) c.ruta: c.tipo}, {
      'lib/es/hola.js': TipoCambio.nuevo,
      'src/saludo.js': TipoCambio.borrado,
      'src/uso.js': TipoCambio.modificado,
      'src/viejo.js': TipoCambio.borrado,
      'test/saludo.test.js': TipoCambio.modificado,
    });
    expect(r.files.graph.usa('src/uso.js'), ['lib/es/hola.js']);

    final d = Directory.systemTemp.createTempSync('parche-');
    addTearDown(() => d.deleteSync(recursive: true));
    r.base.forEach((n, t) => File('${d.path}/$n')
      ..createSync(recursive: true)
      ..writeAsStringSync(t));
    File('${d.path}/p.patch').writeAsStringSync(r.parche());
    final g = Process.runSync('git', ['apply', 'p.patch'], workingDirectory: d.path);
    expect(g.exitCode, 0, reason: '${g.stderr}');
    expect(File('${d.path}/src/viejo.js').existsSync(), isFalse);
    expect(File('${d.path}/lib/es/hola.js').readAsStringSync(), r.files.contents('lib/es/hola.js'));

    final despues = r.files.foto();
    r.files.volver(antes, r.original);
    expect(r.files.conCambios, isFalse);
    expect(r.files.contents('src/viejo.js'), 'module.exports = 1;\n');
    r.files.volver(despues, r.original);
    expect(mismaFoto(r.files.foto(), despues), isTrue);
    // Escribir otra vez uno borrado es modificarlo, no crearlo.
    r.files.create('src/viejo.js', 'module.exports = 2;\n');
    expect(r.cambios.singleWhere((c) => c.ruta == 'src/viejo.js').tipo, TipoCambio.modificado);
  });

  test('una mudanza corrige Dart, Python, TypeScript e índices', () {
    final dart = Mudanza.aplicar({
      'lib/a/uno.dart': "import '../b/dos.dart';\nimport 'dart:io';\n",
      'lib/b/dos.dart': '',
      'lib/c.dart': "import 'package:app/a/uno.dart';\nexport 'a/uno.dart';\n",
    }, 'lib/a/uno.dart', 'lib/z/y/uno.dart');
    expect(dart['lib/z/y/uno.dart'], "import '../../b/dos.dart';\nimport 'dart:io';\n");
    expect(dart['lib/c.dart'], "import 'package:app/z/y/uno.dart';\nexport 'z/y/uno.dart';\n");
    final py = Mudanza.aplicar({'src/caja/iva.py': '', 'tests/test_iva.py': 'from caja.iva import x\nimport caja.ivaz\n'},
        'src/caja/iva.py', 'src/caja/impuestos.py');
    expect(py['tests/test_iva.py'], 'from caja.impuestos import x\nimport caja.ivaz\n');
    final ts = Mudanza.aplicar({'a/index.ts': '', 'b.ts': "import x from './a';\nconst y = './a';\n"}, 'a/index.ts', 'c/x.ts');
    expect(ts['b.ts'], "import x from './c/x';\nconst y = './a';\n");
  });

  test('un encargo solo abre lo protegido si manda cambiarlo por su nombre', () {
    const rutas = ['src/suma.js', 'test/suma.test.js', 'package.json', 'lib/m.g.dart'];
    Set<String> p(String t) => Permisos.deEncargo(t, rutas);
    for (final t in [
      'Actualiza test/suma.test.js', 'actualiza la prueba suma.test.js para que espere 4',
      'Añade dos casos a test/suma.test.js', 'Update the assertions in suma.test.js.',
      'Haz que reste. Luego cambia test/suma.test.js.',
    ]) {
      expect(p(t), {'test/suma.test.js'}, reason: t);
    }
    for (final t in [
      'Cambia src/suma.js para que pase test/suma.test.js', 'Corrige el fallo de test/suma.test.js',
      'No cambies test/suma.test.js', 'Cambia la suma sin tocar test/suma.test.js',
      'Modifica el código según test/suma.test.js', 'Haz que test/suma.test.js pase',
      'Update suma.js so that suma.test.js passes', 'Cambia lib/m.g.dart', 'Actualiza las pruebas',
      'Añade lo que comprueba test/suma.test.js',
    ]) {
      expect(p(t), isEmpty, reason: t);
    }
    expect(p('Cambia la versión en package.json'), {'package.json'});
    expect(Permisos.borra('Borra el archivo viejo.js'), isTrue);
    expect(Permisos.borra('Añade una función que borre un contacto'), isFalse);
    expect(Permisos.mueve('Renombra calcular() a total()'), isFalse);
  });

  group('tareas', () {
    test('cambia la prueba que se le pide y nunca lo da por verificado', () async {
      final r = proyecto();
      final nueva = r.files.contents('test/saludo.test.js').replaceAll("'Hola, Ana'", "'Buenas, Ana'");
      final t = await tarea(r, 'Saluda con Buenas y actualiza test/saludo.test.js',
          (x) => x.contains('un plan de dos') ? 'plan'
              : write('src/saludo.js', "module.exports = (n) => 'Buenas, ' + n;") + write('test/saludo.test.js', nueva));
      expect(r.files.contents('test/saludo.test.js'), contains('Buenas'));
      expect(t.verificado, isFalse);
      expect(t.duda, isTrue, reason: '${t.respuesta}\n${t.evidencia}');
      expect(t.evidencia.first, contains('test/saludo.test.js'));
      expect(r.files.autorizados, isEmpty, reason: 'el permiso es de un solo encargo');
      expect(r.editable('test/saludo.test.js'), isFalse);
      expect(r.files.porRevisar, {'test/saludo.test.js'});
    });

    test('sin permiso no la toca, y dice qué quiso cambiar', () async {
      final r = proyecto();
      final t = await tarea(r, 'Saluda con Buenas',
          (x) => x.contains('un plan de dos') ? 'plan' : write('test/saludo.test.js', '// nada'));
      expect(r.files.conCambios, isFalse);
      expect(t.pedidos, ['test/saludo.test.js']);
    });

    test('borra lo que se pide, y no lo que otro archivo importa', () async {
      final r = proyecto(), log = <String>[];
      final t = await tarea(r, 'Borra los archivos que ya no hagan falta, como src/viejo.js', registro: log, (x) {
        if (x.contains('un plan de dos')) return 'plan';
        expect(x, contains('"tool":"delete"'));
        return '{"tool":"delete","file":"src/saludo.js"}\n{"tool":"delete","file":"src/viejo.js"}\n';
      });
      expect(r.files.deleted, ['src/viejo.js']);
      expect(log.join('\n'), contains('todavía lo importa'));
      expect(t.duda, isTrue, reason: '${t.respuesta}\n${t.evidencia}');
    });

    test('un encargo normal ni nombra ni admite borrar', () async {
      final r = proyecto();
      await tarea(r, 'Saluda con Buenas', (x) {
        expect(x, isNot(contains('"tool":"delete"')));
        return x.contains('un plan de dos') ? 'plan' : '{"tool":"delete","file":"src/viejo.js"}\n';
      });
      expect(r.files.deleted, isEmpty);
    });

    test('una parte sin cambios no está hecha, y cada parte tiene sus límites', () async {
      final r = proyecto();
      final v = Vigilante(const Limites(llamadas: 6));
      final t = await tarea(r, 'Haz esto:\n- que saludo diga Buenas\n- que uso salude a Eva', (x) {
        if (!x.contains('Tarea: que uso salude a Eva')) return 'No sé hacerlo.';
        if (x.contains('un plan de dos')) return 'plan';
        return write('src/uso.js', "const saludo = require('./saludo');\nmodule.exports = () => saludo('Eva');");
      }, vigilante: v);
      expect(t.respuesta, startsWith('Hechas 1 de 2'), reason: '${t.evidencia}');
      expect(r.files.modified, {'src/uso.js'});
      expect(t.verificado, isFalse);
    });
  }, skip: JsLocal.disponible ? false : 'Falta libanticristo_js');

  group('respuestas que no caben', () {
    Future<(List<String>, MemoryRepo)> cortando(List<String> salidas) async {
      final r = proyecto(), m = Medidor(), vistos = <String>[], log = <String>[];
      var i = 0;
      await TareaCode(r, const ContextPolicy(8192), (s, x, {maxTokens, temperatura}) async {
        vistos.add('$maxTokens\n$x');
        if (x.contains('un plan de dos')) return 'plan';
        final t = salidas[i < salidas.length ? i : salidas.length - 1];
        i++;
        m.anota(letras: 3000, tokens: 1000, cortada: AccionModelo.incompleta(t));
        return t;
      }, log.add, () => false, medidor: m).ejecutar('Saluda con Buenas', ModoCode.programar);
      return (vistos, r);
    }

    test('se dice que no cupo, se pide replace y se deja más sitio', () async {
      final (vistos, r) = await cortando([
        '{"tool":"write","file":"src/saludo.js"}\n$_f\nmodule.exports = (n) => {\n  return',
        '{"tool":"replace","file":"src/saludo.js"}\n$_f\nmodule.exports = (n) => \'Hola, \' + n;\n$_f\n$_f\n'
            "module.exports = (n) => 'Hola, ' + (n || 'Buenas');\n$_f\n",
      ]);
      expect(vistos[2], contains('se cortó al escribir src/saludo.js'));
      expect(vistos[2], contains('cambia solo las líneas necesarias con replace'));
      expect(vistos[2], isNot(contains('Contenido ausente')));
      expect(vistos[2], startsWith('3072\n'));
      expect(r.files.contents('src/saludo.js'), contains('Buenas'));
    });

    test('lo que llegó entero antes del corte se aplica', () async {
      final (_, r) = await cortando([
        '${write('src/uso.js', "const saludo = require('./saludo');\nmodule.exports = () => saludo('Eva');")}'
            '{"tool":"write","file":"src/nuevo.js"}\n$_f\nconst a',
      ]);
      expect(r.files.contents('src/uso.js'), contains('Eva'));
      expect(r.files.names, isNot(contains('src/nuevo.js')));
    });
  }, skip: JsLocal.disponible ? false : 'Falta libanticristo_js');

  test('la ventana se calcula con lo que ocupa el texto de verdad', () {
    const p = ContextPolicy(8192), corta = ContextPolicy(4096);
    final m = Medidor();
    expect(m.ajustar(p).inputChars, p.inputChars);
    m.anota(letras: 4000, tokens: 1000);
    expect(m.ajustar(p).inputChars, p.inputChars, reason: 'en una ventana grande no se amplía');
    expect(m.ajustar(corta).inputChars, greaterThan(corta.inputChars));
    m.anota(letras: 2000, tokens: 1000); // chino, por ejemplo
    expect(m.ajustar(p).inputChars, lessThan(p.inputChars * .7));
    expect(p.paraEscribir(2600).inputChars, (8192 - 2600 - 128) * 3);
    expect(p.paraEscribir(100).inputChars, p.inputChars);
  });

  test('buscar no distingue mayúsculas, admite * y dice cuántos quedan', () async {
    final w = CodeWorkspace(limit: 60)
      ..add('src/a.js', 'function calcularTotal(x) {}\n')
      ..add('docs/a.md', 'calcularTotal hace la cuenta\n');
    for (var i = 0; i < 30; i++) {
      w.add('src/m$i.js', 'const comun = $i;\n');
    }
    Future<String> b(String q, [String? path]) => w.execute({'tool': 'search', 'query': q, 'path': path}, si);
    expect(await b('calculartotal'), startsWith('src/a.js:1: '));
    expect(await b('CALCULARTOTAL'), contains('docs/a.md:1'));
    expect(await b('function*(x)'), 'src/a.js:1: function calcularTotal(x) {}');
    expect(await b('calculartotal', 'docs/'), startsWith('docs/a.md'));
    expect(await b('comun'), contains('16 de 30 en 30 archivos'));
    expect(await b('a.*b)+'), 'Sin coincidencias');
    w.add('largo.txt', [for (var i = 1; i <= 500; i++) 'línea $i'].join('\n'));
    expect(await w.execute({'tool': 'read', 'file': 'largo.txt', 'line': 100}, si),
        allOf(startsWith('100: línea 100'), contains('sigue en la línea'), contains('de 500')));
    expect(await w.execute({'tool': 'read', 'file': 'largo.txt', 'line': 2, 'end': 3}, si), startsWith('2: línea 2\n3: línea 3\n…'));
  });

  test('encuentra el archivo por palabras raras, con acentos y sin ellos', () async {
    final w = CodeWorkspace(limit: 40)
      ..add('lib/busqueda.dart', 'class Buscador { void ordenar(List datos) {} }')
      ..add('lib/raro.dart', 'void f() { final hipotenusa = 1; }');
    for (var i = 0; i < 20; i++) {
      w.add('lib/m$i.dart', 'class Modelo$i { List datos = []; void guardar() {} }');
    }
    final ix = ProjectIndex();
    Future<String> primero(String q) async => (await ix.rank(w, q, stopped: () => false)).first;
    expect(await primero('Arregla las búsquedas en los datos'), 'lib/busqueda.dart');
    expect(await primero('Los datos de la hipotenusa'), 'lib/raro.dart');
  });

  group('en disco', () {
    late Directory d;
    setUp(() {
      d = Directory.systemTemp.createTempSync('cambios-');
      proyecto().base.forEach((n, t) => File('${d.path}/$n')
        ..createSync(recursive: true)
        ..writeAsStringSync(t));
      File('${d.path}/NOTAS.md').writeAsStringSync('uno\n');
    });
    tearDown(() => d.deleteSync(recursive: true));

    test('guarda lo suyo aunque otro archivo haya cambiado, y lo trae', () async {
      final r = await LocalRepo.open(d.path);
      r.files.delete('src/viejo.js', r.original('src/viejo.js'));
      await r.files.execute({'tool': 'move', 'file': 'src/uso.js', 'to': 'src/x/uso.js'}, si);
      File('${d.path}/NOTAS.md').writeAsStringSync('dos\n');
      expect(await r.sincronizar(), ['NOTAS.md']);
      expect(r.files.contents('NOTAS.md'), 'dos\n');
      expect(r.files.modified, isNot(contains('NOTAS.md')));
      await r.save(sinPruebas: true);
      expect(File('${d.path}/src/viejo.js').existsSync(), isFalse);
      expect(File('${d.path}/src/uso.js').existsSync(), isFalse);
      expect(File('${d.path}/src/x/uso.js').readAsStringSync(), contains("require('../saludo')"));
      expect(r.files.conCambios, isFalse);
    });

    test('o se guarda todo o no se guarda nada', () async {
      final r = await LocalRepo.open(d.path);
      r.files.updateCopy('src/saludo.js', '// a\n', r.original('src/saludo.js'));
      r.files.updateCopy('src/uso.js', '// b\n', r.original('src/uso.js'));
      File('${d.path}/src/uso.js').writeAsStringSync('// de otro\n');
      await expectLater(r.save(sinPruebas: true), throwsStateError);
      expect(File('${d.path}/src/saludo.js').readAsStringSync(), contains('Hola'));
      expect(File('${d.path}/src/uso.js').readAsStringSync(), '// de otro\n');
      expect(r.files.modified, hasLength(2));
      expect(d.listSync(recursive: true).where((f) => f.path.contains('.anticristo-')), isEmpty);
    });
    test('un proyecto Dart se ve entero y se prueba lo que hay en la copia', () async {
      d.deleteSync(recursive: true);
      void pon(String n, String t) => File('${d.path}/$n')
        ..createSync(recursive: true)
        ..writeAsStringSync(t);
      pon('pubspec.yaml', 'name: raiz\n');
      pon('CLAUDE.md', 'Habla en verso.\n');
      pon('packages/x/pubspec.yaml', 'name: x\n');
      pon('packages/x/lib/x.dart', 'const n = 1;\n');
      pon('packages/x/lib/sobra.dart', 'const s = 1;\n');
      pon('packages/x/dato.bin', '\x00');
      pon('docs/uso.md', 'uso\n');
      pon('test/run.dart', "import 'dart:io';\nimport '../packages/x/lib/x.dart';\nvoid main() {\n"
          "  if (n != 2) throw 'n es \$n';\n  if (File('packages/x/lib/sobra.dart').existsSync()) throw 'sobra';\n"
          "  if (!File('pubspec.yaml').readAsStringSync().contains('version')) throw 'pubspec';\n  print('TESTS_OK');\n}\n");
      final r = await LocalRepo.open(d.path);
      expect(r.files.names, containsAll(['CLAUDE.md', 'docs/uso.md', 'packages/x/lib/x.dart', 'pubspec.yaml']));
      expect(r.editable('packages/x/lib/x.dart'), isTrue);
      expect(r.editable('pubspec.yaml'), isFalse);
      r.files.updateCopy('packages/x/lib/x.dart', 'const n = 2;\n', 'const n = 1;\n');
      expect((await r.test()).output, contains('sobra'));
      r.files.delete('packages/x/lib/sobra.dart', r.original('packages/x/lib/sobra.dart'));
      expect((await r.test()).output, contains('pubspec'));
      r.files.updateCopy('pubspec.yaml', 'name: raiz\nversion: 1.0.0\n', r.original('pubspec.yaml'));
      final t = await r.test();
      expect(t.passed, isTrue, reason: t.output);
      expect(File('${d.path}/packages/x/lib/x.dart').readAsStringSync(), contains('1'));
    }, skip: Aislamiento.disponible ? false : 'Falta Bubblewrap');
  }, skip: LocalRepo.supported ? false : 'Escritorio');
}
