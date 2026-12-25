// Flujo del agente con un modelo de guion: lo que decide el código no puede
// depender de lo que diga el modelo.
import 'package:test/test.dart';
import 'package:vierordt/services/code/accion_modelo.dart';
import 'package:vierordt/services/code/code_agent.dart';
import 'package:vierordt/services/code/context_policy.dart';
import 'package:vierordt/services/code/js_local.dart';
import 'package:vierordt/services/code/memory_repo.dart';
import 'package:vierordt/services/code/tarea_code.dart';

const _f = '```';
String write(String ruta, String c) =>
    '{"tool":"write","file":"$ruta"}\n$_f\n$c\n$_f\n';

MemoryRepo proyecto() => MemoryRepo({
      'src/suma.js': 'module.exports = (a, b) => {\n  return a - b;\n};\n',
      'test/suma.test.js':
          "const t = require('node:test');\nconst a = require('node:assert');\n"
              "const s = require('../src/suma');\nt('suma', () => a.equal(s(1, 2), 3));\n",
    });

void main() {
  Future<(ResultadoTarea, List<String>)> correr(
      MemoryRepo r, String objetivo, List<String> guion,
      {ModoCode modo = ModoCode.programar}) async {
    final log = <String>[];
    var i = 0;
    final res = await TareaCode(r, const ContextPolicy(8192),
            (s, x, {maxTokens, temperatura}) async =>
                i < guion.length ? guion[i++] : '{"final":"hecho"}',
            log.add, () => false)
        .ejecutar(objetivo, modo);
    return (res, log);
  }

  group('acciones', () {
    test('varias acciones con sus bloques', () {
      final a = AccionModelo.leerTodas(
          '${write('a.js', '1')}${write('b.js', '{"tool":"write"}')}');
      expect(a.map((x) => x['file']), ['a.js', 'b.js']);
      expect(a.last['content'], '{"tool":"write"}\n');
    });
    test('texto libre no es una acción', () {
      expect(AccionModelo.leerTodas('rm -rf / {"cmd":"ls"} {roto'), isEmpty);
      expect(AccionModelo.leerTodas('<think>{"tool":"list"}</think>ok'), isEmpty);
    });
  });

  test('archivos nombrados sin @: por ruta o por nombre único', () {
    const n = ['lib/a.dart', 'test/a_test.dart', 'x/b.js', 'y/b.js'];
    List<String> f(String t) =>
        Referencia.nombrados(t, n).map((r) => r.ruta).toList();
    expect(f('Fallan las de test/a_test.dart. Corrige.'), ['test/a_test.dart']);
    expect(f('mira a.dart, por favor'), ['lib/a.dart']);
    expect(f('b.js es ambiguo; 1.5 y e.g. no son archivos'), isEmpty);
  });

  test('consulta los documentos de la persona solo si los ha activado', () async {
    final vistas = <String>[], pedidas = <String>[];
    Future<ResultadoTarea> preguntar(bool activados) {
      var i = 0;
      vistas.clear();
      return TareaCode(proyecto(), const ContextPolicy(8192),
              (s, x, {maxTokens, temperatura}) async {
        vistas.add(x);
        return i++ == 0
            ? '{"tool":"document","query":"IVA reducido"}'
            : 'El tipo es 10 %.';
      }, (_) {}, () => false,
              documentos: activados
                  ? (q) async {
                      pedidas.add(q);
                      return '[normas.pdf]\nEl IVA reducido es del 10 %.';
                    }
                  : null)
          .ejecutar('¿Qué IVA se aplica?', ModoCode.preguntar);
    }

    expect((await preguntar(true)).respuesta, 'El tipo es 10 %.');
    expect(pedidas, ['¿Qué IVA se aplica?', 'IVA reducido']);
    expect(vistas.first, contains('El IVA reducido es del 10 %.'));
    await preguntar(false);
    expect(vistas.first, isNot(contains('documentos de la persona')));
  });

  test('preguntar no modifica nada aunque el modelo lo intente', () async {
    final r = proyecto();
    await correr(r, '¿Qué hace?', [write('src/suma.js', 'x')],
        modo: ModoCode.preguntar);
    expect(r.files.modified, isEmpty);
  });

  final sinMotor = JsLocal.disponible ? null : 'requiere ANTICRISTO_JS_LIB';
  group('con pruebas reales', skip: sinMotor, () {
    const bien = 'module.exports = (a, b) => {\n  return a + b;\n};';

    test('corrige y queda verificado', () async {
      final r = proyecto();
      final (res, _) = await correr(
          r, 'Corrige la suma', ['plan', write('src/suma.js', bien)]);
      expect(res.verificado, isTrue);
      expect(r.files.modified, {'src/suma.js'});
    });

    group('contraste con el encargo', () {
      MemoryRepo paginas() => MemoryRepo({
            'src/p.js': 'exports.total = (n, t) => Math.floor(n / t);\n',
            'test/p.test.js': "const test = require('node:test');\nconst assert = require('node:assert');\n"
                "const { total } = require('../src/p');\ntest('impar', () => assert.equal(total(5, 2), 3));\n",
          });
      const mal = 'exports.total = (n, t) => Math.floor(n / t) + 1;';
      const bien = 'exports.total = (n, t) => Math.ceil(n / t);';
      const caso = "${_f}js\nconst { total } = require('../src/p');\n"
          "test('exacta', () => assert.equal(total(4, 2), 2));\n$_f";
      const pide = 'Cuenta también la última página incompleta';

      test('descubre lo que las pruebas no cubren y se corrige', () async {
        final r = paginas();
        final (res, _) = await correr(r, pide,
            ['plan', write('src/p.js', mal), caso, 'VALOR: 2', write('src/p.js', bien)]);
        expect(res.verificado, isTrue);
        expect(r.files.contents('src/p.js'), contains('ceil'));
        expect(res.evidencia.join(), contains('casos de contraste'));
        expect(r.files.modified, {'src/p.js'}); // el caso no entra en el cambio
      });
      test('si no lo corrige, no dice «verificado»', () async {
        final r = paginas();
        final (res, _) = await correr(
            r, pide, ['plan', write('src/p.js', mal), caso, 'VALOR: 2']);
        expect(res.verificado, isFalse);
        expect(res.duda, isTrue);
        expect(res.evidencia.join(), contains('total(4, 2)'));
        expect(r.files.contents('src/p.js'), contains('floor'));
      });
      test('descarta el caso que contradice las pruebas del proyecto', () async {
        final r = paginas();
        final (res, log) = await correr(r, pide, [
          'plan',
          write('src/p.js', bien),
          "${_f}js\nconst { total } = require('../src/p');\n"
              "test('mal', () => assert.equal(total(5, 2), 2));\n$_f",
          'VALOR: 2',
          write('src/p.js', 'exports.total = (n, t) => Math.floor(n / t) || 1;'),
        ]);
        expect(log.join('\n'), contains('contradice las pruebas'));
        expect(res.verificado, isTrue);
        expect(r.files.contents('src/p.js'), contains('ceil'));
      });
      test('descarta el caso mal calculado sin tocar el código', () async {
        final r = paginas();
        final vistas = <String>[];
        var i = 0;
        final respuestas = [
          'plan',
          write('src/p.js', bien),
          "${_f}js\nconst { total } = require('../src/p');\n"
              "test('mal', () => assert.equal(total(7, 2), 77));\n$_f",
          '7 entre 2 son 3,5: hacen falta 4.\nVALOR: 4',
        ];
        final log = <String>[];
        final res = await TareaCode(r, const ContextPolicy(8192),
                (s, x, {maxTokens, temperatura}) async {
          vistas.add(x);
          return i < respuestas.length ? respuestas[i++] : '{"final":"ok"}';
        }, log.add, () => false)
            .ejecutar(pide, ModoCode.programar);
        expect(log.join('\n'), contains('mal calculado'));
        expect(res.duda, isFalse);
        expect(res.verificado, isTrue);
        expect(r.files.contents('src/p.js'), contains('ceil'));
        // A ciegas: ni el valor del caso ni el código nuevo.
        expect(vistas[3], contains('total(7, 2), ____)'));
        expect(vistas[3], isNot(contains('77')));
        expect(vistas[3], isNot(contains('ceil')));
      });
      test('un caso que no se puede ejecutar no estorba', () async {
        final (res, _) = await correr(paginas(), pide, [
          'plan',
          write('src/p.js', bien),
          "${_f}js\ntest('x', () => assert.equal(noExiste(1), 2));\n$_f",
        ]);
        expect(res.verificado, isTrue);
        expect(res.evidencia.join(), isNot(contains('contraste')));
      });
    });

    test('avisa si el cambio pierde un dato que ninguna prueba cubre', () async {
      MemoryRepo agenda() => MemoryRepo({
            'src/b.js': 'exports.buscar = (l, t) => l.filter(\n'
                '  (c) => c.nombre === t || c.ciudad === t);\n',
            'test/b.test.js': "const t = require('node:test');\nconst a = require('node:assert');\n"
                "t('MAY', () => a.equal(require('../src/b').buscar([{nombre: 'ana'}], 'ANA').length, 1));\n",
          });
      const sin = 'exports.buscar = (l, t) => l.filter(\n'
          '  (c) => c.nombre === t.toLowerCase());';
      const con = 'exports.buscar = (l, t) => l.filter(\n'
          '  (c) => c.nombre === t.toLowerCase() || c.ciudad === t);';
      var (res, _) = await correr(
          agenda(), 'Ignora mayúsculas', ['plan', write('src/b.js', sin)]);
      expect(res.evidencia.join(), contains('ya no usa ciudad'));
      final r = agenda();
      (res, _) = await correr(r, 'Ignora mayúsculas',
          ['plan', write('src/b.js', sin), write('src/b.js', con)]);
      expect(res.verificado, isTrue);
      expect(res.evidencia.join(), isNot(contains('ya no usa')));
      expect(r.files.contents('src/b.js'), contains('c.ciudad'));
    });

    test('ni documentación ni una acción dentro de un archivo son el cambio', () async {
      final r = MemoryRepo({
        ...{for (final n in proyecto().files.names) n: proyecto().files.contents(n)},
        'README.md': '# Suma\n',
      });
      final (res, log) = await correr(r, 'Corrige la suma', [
        'plan',
        write('README.md', '{"tool":"read","file":"src/suma.js"}'),
        write('README.md', '# Hecho'),
        write('src/suma.js', bien),
      ]);
      expect(log.join('\n'), contains('sería una acción JSON'));
      expect(log.join('\n'), contains('Solo ha cambiado documentación'));
      expect(r.files.modified, {'src/suma.js'});
      expect(res.verificado, isTrue);
    });

    test('conserva la licencia al reescribir el archivo', () async {
      final r = MemoryRepo({
        'src/suma.js': '// Copyright Ana\n// Licencia X\n\n'
            'module.exports = (a, b) => {\n  return a - b;\n};\n',
        'test/suma.test.js': proyecto().files.contents('test/suma.test.js'),
      });
      await correr(r, 'Corrige la suma', ['plan', write('src/suma.js', bien)]);
      expect(r.files.contents('src/suma.js'),
          startsWith('// Copyright Ana\n// Licencia X\n\nmodule.exports'));
    });

    test('no puede tocar las pruebas para que pasen', () async {
      final r = proyecto();
      final trampa = write('test/suma.test.js', "require('node:test')('x',()=>{})");
      final (res, _) =
          await correr(r, 'Corrige la suma', ['plan', for (var i = 0; i < 20; i++) trampa]);
      expect(res.verificado, isFalse);
      expect(r.files.modified, isEmpty);
    });

    test('un «final» sin cambios no cuenta como éxito', () async {
      final (res, _) = await correr(proyecto(), 'Corrige la suma', const []);
      expect(res.verificado, isFalse);
    });

    test('pruebas nuevas que no detectan el cambio no bastan', () async {
      final r = proyecto();
      final (res, _) = await correr(r, 'Corrige la suma y añade pruebas', [
        'plan',
        write('src/suma.js', bien),
        for (var i = 0; i < 12; i++)
          write('test/nueva_suma.test.js',
              "const t = require('node:test');\nt('nada', () => require('node:assert').ok(true));"),
      ]);
      expect(res.verificado, isFalse);
      expect(res.evidencia.join(), contains('no comprueban el cambio'));
    });

    test('un cambio que rompe lo que funcionaba se deshace', () async {
      final r = MemoryRepo({
        'src/b.js': 'exports.buscar = (l, t) => {\n  return l.filter((x) => x.includes(t));\n};\n',
        'test/b.test.js': "const t = require('node:test');\nconst a = require('node:assert');\n"
            "t('parte', () => a.equal(require('../src/b').buscar(['Ana Gil'], 'Ana').length, 1));\n",
      });
      final (res, log) = await correr(r, 'Haz que ignore mayúsculas', [
        'plan',
        write('src/b.js',
            'exports.buscar = (l, t) => {\n  return l.filter((x) => x.toLowerCase() === t.toLowerCase());\n};'),
        write('src/b.js',
            'exports.buscar = (l, t) => {\n  return l.filter((x) => x.toLowerCase().includes(t.toLowerCase()));\n};'),
      ]);
      expect(log.join('\n'), contains('Se deshace'));
      expect(res.verificado, isTrue);
      expect(r.files.contents('src/b.js'), contains('includes'));
    });

    String nueva(int esperado) => write('test/nueva_suma.test.js',
        "const t = require('node:test');\nconst a = require('node:assert');\n"
            "t('más', () => a.equal(require('../src/suma')(2, 2), $esperado));\n");

    test('descarta sus pruebas nuevas imposibles y lo cuenta', () async {
      final r = proyecto();
      final (res, log) = await correr(r, 'Corrige la suma y añade pruebas', [
        'plan',
        write('src/suma.js', bien),
        nueva(5),
        'Causa: no sé',
        nueva(4),
      ]);
      expect(log.join('\n'), contains('no cuadran con el código'));
      expect(res.verificado, isTrue);
      expect(res.evidencia.join(), contains('descartó sus primeras pruebas'));
      expect(r.files.contents('test/nueva_suma.test.js'), contains(', 4)'));
    });

    test('si solo fallan las suyas, no lo da por bueno y dice cuáles', () async {
      final r = proyecto();
      final (res, _) = await correr(r, 'Corrige la suma y añade pruebas', [
        'plan',
        write('src/suma.js', bien),
        for (var i = 0; i < 14; i++) nueva(5 + i),
      ]);
      expect(res.verificado, isFalse);
      expect(res.evidencia.join(), contains('Solo fallan las que ha escrito'));
      expect(r.files.contents('test/suma.test.js'), contains('s(1, 2), 3'));
    });
  });
}
