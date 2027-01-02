// Flujo del agente con un modelo de guion: lo que decide el código no puede
// depender de lo que diga el modelo.
import 'package:test/test.dart';
import 'package:lili/services/code/accion_modelo.dart';
import 'package:lili/services/code/code_agent.dart';
import 'package:lili/services/code/context_policy.dart';
import 'package:lili/services/code/contraste.dart';
import 'package:lili/services/code/js_local.dart';
import 'package:lili/services/code/memory_repo.dart';
import 'package:lili/services/code/memoria_proyecto.dart';
import 'package:lili/services/code/tarea_code.dart';
import 'package:lili/services/seguridad/auditor.dart';

const _f = '```';
String write(String ruta, String c) =>
    '{"tool":"write","file":"$ruta"}\n$_f\n$c\n$_f\n';

MemoryRepo proyecto() => MemoryRepo({
      'src/suma.js': 'module.exports = (a, b) => {\n  return a - b;\n};\n',
      'test/suma.test.js':
          "const test = require('node:test');\nconst a = require('node:assert');\n"
              "const s = require('../src/suma');\ntest('suma', () => a.equal(s(1, 2), 3));\n",
    });

void main() {
  test('fin inmediato solo para una respuesta final completa', () {
    expect(AccionModelo.finalCompleto(' {"final":"terminé"}\n'), isTrue);
    expect(AccionModelo.finalCompleto('{"final":"texto con }'), isFalse);
    expect(AccionModelo.finalCompleto('{"tool":"read","file":"a.js"}'), isFalse);
    expect(AccionModelo.finalCompleto('$_f\n{"final":"dato"}\n$_f'), isFalse);
    expect(AccionModelo.finalCompleto('<think>{"final":"dato"}'), isFalse);
    expect(AccionModelo.finalCompleto('{"final":"dato"}\n{"otra":0}'), isFalse);
  });

  test('reutiliza fragmentos pero invalida al editar, cambiar cuota o tarea', () async {
    final uno = 'const principio = true;\n${'// ejemplo\n' * 3500}const horizonte = 1;\n';
    final r = MemoryRepo({'src/grande.js': uno});
    final tarea = TareaCode(r, const ContextPolicy(4096),
        (s,x,{maxTokens,temperatura}) async => 'Listo', (_) {}, () => false);
    await tarea.ejecutar('Explica horizonte en @src/grande.js', ModoCode.preguntar);
    final antes = tarea.contexto(limite: 900);
    expect(antes, contains('horizonte = 1'));
    for (var i = 0; i < 10; i++) {
      expect(tarea.contexto(limite: 900), antes);
    }
    final nuevo = Stopwatch(), repetido = Stopwatch();
    for (var i = 0; i < 12; i++) {
      final fuente = '// revisión $i\n$uno';
      r.files.updateCopy('src/grande.js', fuente, uno);
      nuevo.start();
      final calculado = tarea.contexto(limite: 900);
      nuevo.stop();
      repetido.start();
      final reutilizado = tarea.contexto(limite: 900);
      repetido.stop();
      expect(reutilizado, calculado);
    }
    // ignore: avoid_print
    print('Contexto 12 consultas · nuevo=${nuevo.elapsedMicroseconds} µs · repetido=${repetido.elapsedMicroseconds} µs');
    final corto = tarea.contexto(limite: 400);
    expect(corto.length, lessThanOrEqualTo(400));
    expect(corto, contains('horizonte = 1'));
    r.files.updateCopy('src/grande.js', uno.replaceFirst('horizonte = 1','horizonte = 2'), uno);
    expect(tarea.contexto(limite: 900), contains('horizonte = 2'));
    await tarea.ejecutar('Explica principio en @src/grande.js', ModoCode.preguntar);
    expect(tarea.contexto(limite: 900), contains('principio = true'));
  });

  test('elige antecedentes relacionados y respeta el límite', () {
    final memoria = MemoriaProyecto()..decide('Usar centavos en facturacion.js');
    for (var i = 0; i < 20; i++) {
      memoria.decide('Tema de colores número $i');
    }
    final datos = memoria.relevante('Revisa facturacion.js', 80);
    expect(datos, contains('centavos'));
    expect(datos, isNot(contains('colores')));
    expect(datos.length, lessThanOrEqualTo(80));
    expect(memoria.relevante('facturacion', 0), isEmpty);
  });

  for (final tokens in [2048, 4096]) {
    test('ventana $tokens: conserva objetivo, dos referencias y último turno', () async {
      final r = MemoryRepo({
        'uno.js': 'const primero = 1;\n' * 1000,
        'dos.js': 'const segundo = 2;\n' * 1000,
      });
      final policy = ContextPolicy(tokens);
      const meta = 'Explica @uno.js y @dos.js';
      final entradas = <String>[];
      final tamanos = <int>[];
      await TareaCode(r, policy, (s,x,{maxTokens, temperatura}) async {
        entradas.add(x);
        tamanos.add(s.length + x.length);
        return 'Listo';
      }, (_) {}, () => false).ejecutar(meta, ModoCode.preguntar,
          conversacion: '${'anterior ' * 600}último turno');
      expect(tamanos.single, lessThanOrEqualTo(policy.inputChars));
      for (final dato in [meta, '=== uno.js', '=== dos.js', 'último turno', 'No edites nada']) {
        expect(entradas.single, contains(dato));
      }
    });
  }

  test('preguntar y planificar consultan solo la memoria habilitada', () async {
    final r = proyecto();
    r.memoriaLee = () async => (MemoriaProyecto()..decide('suma usa enteros')).json();
    for (final modo in [ModoCode.preguntar, ModoCode.planificar]) {
      for (final usar in [true, false]) {
        final entradas = <String>[];
        await TareaCode(r, const ContextPolicy(4096), (s,x,{maxTokens, temperatura}) async {
          entradas.add(x);
          return 'Listo';
        }, (_) {}, () => false, conMemoria: usar).ejecutar('Explica suma', modo);
        expect(entradas.single.contains('suma usa enteros'), usar);
      }
    }
  });

  Future<(ResultadoTarea, List<String>)> correr(
      MemoryRepo r, String objetivo, List<String> guion,
      {ModoCode modo = ModoCode.programar,
      List<String> casos = const [],
      List<String> mutantes = const [],
      List<String> cuentas = const [],
      List<String>? vistas, bool recordar = false}) async {
    final log = <String>[];
    // Cada papel del modelo tiene su guion; sin él, no demuestra nada.
    final quedan = {
      Contraste.sistema: [...casos],
      Contraste.sistemaOlvido: [...mutantes],
      Contraste.sistemaCuenta: [...cuentas],
    };
    final acciones = [...guion];
    final res = await TareaCode(r, const ContextPolicy(8192),
            (s, x, {maxTokens, temperatura}) async {
      vistas?.add(x);
      final papel = quedan[s];
      if (papel != null && papel.isNotEmpty) return papel.removeAt(0);
      // Sin guion, el modelo de estas pruebas sabe contar páginas.
      final p = s == Contraste.sistemaCuenta
          ? RegExp(r'total\((\d+), (\d+)\), ____').firstMatch(x)
          : null;
      if (p != null) return 'VALOR: ${(int.parse(p[1]!) / int.parse(p[2]!)).ceil()}';
      if (papel != null) return '';
      return acciones.isEmpty ? '{"final":"hecho"}' : acciones.removeAt(0);
    }, log.add, () => false, conMemoria: recordar)
        .ejecutar(objetivo, modo);
    return (res, log);
  }

  test('Preguntar explica el archivo nombrado en lugar de imprimir read', () async {
    final r = MemoryRepo({
      'lib/screens/code_screen.dart': 'class CodeScreen extends StatefulWidget {}',
      'lib/services/code/tarea_code.dart': 'class TareaCode {}',
    });
    final vistas = <String>[];
    final (res, _) = await correr(r, 'Explicame la pantalla code_screen.dart',
      ['read lib/services/code/tarea_code.dart', 'CodeScreen es una pantalla con estado.'],
      modo: ModoCode.preguntar, vistas: vistas);
    expect(vistas, hasLength(2));
    for (final entrada in vistas) {
      expect(entrada, contains('class CodeScreen'));
      expect(entrada, isNot(contains('tarea_code.dart')));
    }
    expect(res.respuesta, startsWith('CodeScreen'));
    expect(r.files.modified, isEmpty);
  });

  test('Una orden final repetida nunca se muestra como respuesta', () async {
    final r = proyecto();
    final (res, _) = await correr(r, 'Explica suma.js',
      ['read src/suma.js', '{"tool":"read","file":"src/suma.js"}'],
      modo: ModoCode.preguntar);
    expect(res.respuesta, contains('no produjo'));
    expect(res.respuesta, isNot(contains('"tool"')));
  });

  group('El registro no se convierte en código', () {
    const ruta = 'lib/services/code/code_agent.dart';
    const fuente = 'class CodeWorkspace {\n  final int limite = 20;\n}\n';
    const eco = '``\n\nResultados:\nwrite $ruta →\nFalta el contenido: añade un bloque\n';

    test('el eco tras un write truncado no se aplica y se puede reintentar', () async {
      final repo = MemoryRepo({ruta: fuente});
      final vistas = <String>[];
      final (_, log) = await correr(repo, 'Cambia limite a 21 en $ruta', [
        'Actualizar la constante.',
        '{"tool":"write","file":"$ruta"}',
        '{"tool":"replace","file":"$ruta","old":"  final int limite = 20;",'
            '"new":"$eco  final int limite = 20;"}',
        '{"tool":"replace","file":"$ruta","old":"limite = 20","new":"limite = 21"}',
      ], vistas: vistas);
      expect(log.any((l) => l.contains('registro del agente')), isTrue);
      expect(vistas.join('\n'), isNot(contains('Falta el contenido: añade un bloque')));
      expect(repo.files.contents(ruta), fuente.replaceFirst('20','21'));
      expect(repo.files.modified, {ruta});
    });

    test('write, reemplazo y lote dejan intacta la copia ante el eco', () async {
      final w = CodeWorkspace()..add(ruta, fuente)..add('b.dart','int b = 1;');
      final edicion = {'file':ruta, 'old':'limite', 'new':'\n${eco}limite'};
      for (final a in <Map<String,dynamic>>[
        {'tool':'write','file':ruta,'content':'$eco$fuente'},
        {'tool':'replace',...edicion},
        {'tool':'batch','edits':[
          {'file':'b.dart','old':'1','new':'2'}, edicion,
        ]},
      ]) {
        final r = await w.execute(a, (_,x,y) async => true);
        expect(r, contains('rechazado'));
        expect(w.modified, isEmpty);
        expect(w.contents(ruta), fuente);
        expect(w.contents('b.dart'), 'int b = 1;');
      }
    });

    test('replace revisa el resultado completo y conserva texto legítimo', () async {
      const antes = 'class A {\n  int n = 1;\n}\n';
      final w = CodeWorkspace()..add('a.dart',antes);
      await w.execute({'tool':'replace','file':'a.dart','old':'1','new':'2'}, (n,x,y) async {
        expect(x, antes);
        expect(y, antes.replaceFirst('1','2'));
        return false;
      });
      expect(w.contents('a.dart'), antes);
      expect(CodeWorkspace.contieneRegistro('README.md','','```dart\nint n;\n```'), isFalse);
      expect(CodeWorkspace.contieneRegistro('a.dart',eco,'$eco$antes'), isFalse);
      expect(CodeWorkspace.contieneRegistro('a.dart','','print("Resultados:");'), isFalse);
    });
  });

  group('acciones', () {
    test('replace truncado nunca se convierte en write', () {
      final a = AccionModelo.leerTodas(
          '{"tool":"replace","file":"a.js"}\n$_f\nrecorte\n$_f\n'
          '{"tool":"read","file":"b.js","line":1}');
      expect(a.first['tool'], 'replace');
      expect(a.first.containsKey('content'), isFalse);
      expect(a.last['tool'], 'read');
    });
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

  final sinMotor = JsLocal.disponible ? null : 'requiere LILI_JS_LIB';

  group('encargos de seguridad', () {
    const eval_ = 'module.exports = (t) => eval(t);\n';
    MemoryRepo inseguro(String fuente, {String? prueba}) => MemoryRepo({
          'src/leer.js': fuente,
          if (prueba != null)
            'test/leer.test.js': "const test = require('node:test');\nconst a = require('node:assert');\n"
                "const leer = require('../src/leer');\n$prueba\n",
        });
    String encargo(MemoryRepo r) => Auditor()
        .auditarArchivo('src/leer.js', r.files.contents('src/leer.js')).first.encargo;
    const lista = "test('lee', () => a.deepEqual(leer('[1,2]'), [1, 2]));";

    test('arreglo conocido: sin llamar al modelo y verificado', skip: sinMotor, () async {
      final r = inseguro(eval_, prueba: lista);
      final vistas = <String>[];
      expect(TareaCode.sinModelo(r, encargo(r)), isTrue);
      final (res, _) = await correr(r, encargo(r), [], vistas: vistas);
      expect(vistas, isEmpty);
      expect(res.verificado, isTrue, reason: res.evidencia.join('\n'));
      expect(r.files.contents('src/leer.js'), 'module.exports = (t) => JSON.parse(t);\n');
      expect(res.evidencia.join(), contains('demostrado y cerrado'));
    });

    test('si rompe las pruebas se deshace y entra el modelo', skip: sinMotor, () async {
      // Aquí eval se usaba para sumar: JSON.parse no sirve.
      final r = inseguro(eval_, prueba: "test('suma', () => a.equal(leer('1+2'), 3));");
      final (res, log) = await correr(r, encargo(r), [
        'plan',
        write('src/leer.js', "module.exports = (t) => {\n  if (!/^[\\d+ ]+\$/.test(t)) throw new Error('no');\n"
            "  return t.split('+').reduce((s, x) => s + Number(x), 0);\n};"),
      ]);
      expect(log.join('\n'), contains('no sirve aquí'));
      expect(r.files.contents('src/leer.js'), contains('split'));
      expect(res.verificado, isTrue, reason: res.evidencia.join('\n'));
    });

    test('un cambio que no cierra el hueco nunca se da por bueno', skip: sinMotor, () async {
      final r = inseguro(eval_, prueba: "test('suma', () => a.equal(leer('1+2'), 3));");
      final (res, _) = await correr(r, encargo(r), [
        'plan',
        write('src/leer.js', 'module.exports = (t) => {\n  return eval(String(t));\n};'),
      ]);
      expect(res.verificado, isFalse);
      expect(res.duda, isFalse);
      expect(res.evidencia.join(), contains('sigue abierto'));
    });

    test('si ninguna prueba pasa por la línea, lo dice', skip: sinMotor, () async {
      final r = inseguro(eval_, prueba: "test('existe', () => a.equal(typeof leer, 'function'));");
      final (res, _) = await correr(r, encargo(r), []);
      expect(res.verificado, isFalse);
      expect(res.duda, isTrue);
      expect(res.evidencia.join(), contains('Ninguna prueba del proyecto pasa por esa línea'));
    });

    test('proyecto sin pruebas: cerrado, pero lo mira la persona', skip: sinMotor, () async {
      final r = inseguro(eval_);
      final (res, _) = await correr(r, encargo(r), []);
      expect(res.verificado, isFalse);
      expect(res.duda, isTrue);
      expect(res.evidencia.first, contains('demostrado y cerrado'));
    });

    test('sin forma de ejecutarlo se arregla sin prometer nada', () async {
      final r = MemoryRepo({'src/leer.py': 'def leer(t):\n    return eval(t)\n'});
      final h = Auditor().auditarArchivo('src/leer.py', r.files.contents('src/leer.py')).first;
      final (res, _) = await correr(r, h.encargo, []);
      expect(r.files.contents('src/leer.py'), 'import ast\n\ndef leer(t):\n    return ast.literal_eval(t)\n');
      expect(res.verificado, isFalse);
      expect(res.evidencia.join(), contains('revisa el cambio'));
    });

    test('otro encargo no entra por aquí', () {
      final r = inseguro(eval_);
      expect(TareaCode.sinModelo(r, 'Corrige @src/leer.js'), isFalse);
      expect(TareaCode.sinModelo(r, '${encargo(r)} Y añade un botón.'), isFalse);
    });
  });

  group('con pruebas reales', skip: sinMotor, () {
    test('regresión Firefox: mantiene la exportación y las dos aserciones', () async {
      final repo = MemoryRepo({
        'src/suma.js': 'module.exports = (a, b) => a - b;\n',
        'test/suma.test.js': "const assert = require('node:assert/strict');\n"
            "const suma = require('../src/suma');\n"
            "assert.strictEqual(suma(2, 3), 5);\nassert.strictEqual(suma(-1, 1), 0);\n",
      });
      expect((await repo.test()).passed, isFalse);
      await correr(repo, 'Corrige la suma en src/suma.js y verifica las pruebas.', [
        'plan', write('src/suma.js', 'function suma(a, b) {\n  return a + b;\n}'),
      ]);
      expect(repo.files.contents('src/suma.js'), 'module.exports = (a, b) => a + b;\n');
      expect((await repo.test()).passed, isTrue);
      expect(repo.files.modified, {'src/suma.js'});
    });
    const bien = 'module.exports = (a, b) => {\n  return a + b;\n};';
    String js(String c) => '${_f}js\n$c\n$_f';
    final casoSuma = js("const s = require('../src/suma');\ntest('suma', () => a.equal(s(3, 4), 7));");
    final sinSuma = js('module.exports = (a, b) => {\n  return a * b;\n};');

    test('una corrección con duda no se recuerda como hecha', () async {
      final r = proyecto();
      String? registro;
      r.memoriaEscribe = (dato) async { registro = dato; };
      final (res, _) = await correr(r, 'Corrige la suma',
          ['plan', write('src/suma.js', bien)], recordar: true);
      expect(res.duda, isTrue);
      final historial = MemoriaProyecto.leer(registro);
      expect(historial.tareas, isEmpty);
      expect(historial.pendientes, contains('Corrige la suma'));
    });

    test('corrige y queda verificado', () async {
      final r = proyecto();
      final (res, _) = await correr(
          r, 'Corrige la suma', ['plan', write('src/suma.js', bien)],
          casos: [casoSuma], mutantes: [sinSuma]);
      expect(res.verificado, isTrue);
      expect(r.files.modified, {'src/suma.js'});
    });

    test('con las pruebas en verde pero el encargo sin demostrar, no', () async {
      final (res, _) = await correr(proyecto(), 'Corrige la suma',
          ['plan', write('src/suma.js', bien)]);
      expect(res.verificado, isFalse);
      expect(res.duda, isTrue);
      expect(res.evidencia.join(), contains('«Corrige la suma»'));
    });

    test('un caso que no distingue el fallo no demuestra nada', () async {
      final vistas = <String>[];
      // 3 + 0 y 3 - 0 dan lo mismo: el primer caso no vale y se pide otro.
      final igual = js("const s = require('../src/suma');\ntest('suma', () => a.equal(s(3, 0), 3));");
      var (res, _) = await correr(proyecto(), 'Corrige la suma',
          ['plan', write('src/suma.js', bien)],
          casos: [igual, casoSuma], mutantes: [sinSuma], vistas: vistas);
      expect(res.verificado, isTrue);
      expect(vistas.where((v) => v.contains('también la pasa el programa incompleto')),
          hasLength(1));
      (res, _) = await correr(proyecto(), 'Corrige la suma',
          ['plan', write('src/suma.js', bien)],
          casos: [igual, igual, igual, casoSuma]);
      expect(res.verificado, isFalse);
    });

    test('lo que el modelo cumple sin pedírselo se demuestra estropeándolo', () async {
      final igual = js("const s = require('../src/suma');\ntest('suma', () => a.equal(s(3, 0), 3));");
      Future<bool> con(String defecto) async => (await correr(proyecto(), 'Corrige la suma',
              ['plan', write('src/suma.js', bien)],
              casos: [igual, igual, igual], mutantes: [js(defecto)]))
          .$1
          .verificado;
      expect(await con('module.exports = (a, b) => {\n  return a * b;\n};'), isTrue);
      // Un «defecto» igual al código no demuestra nada.
      expect(await con(bien), isFalse);
    });

    // Medido dos veces con Gemma: el programa solo ignora las mayúsculas y salía verificado.
    // [torpe]: al pedirle solo las tildes, el modelo devuelve el programa sin tocar.
    // [quita]: el «defecto» no añade nada; rompe las mayúsculas en vez de las tildes.
    for (final (consulta, torpe, quita) in [
      ('josé', false, false), ('JOSÉ', false, false), ('josé', true, false), ('JOSÉ', true, false),
      ('josé', true, true), ('JOSÉ', true, true), ('JOSÉ', false, true),
    ]) {
      test('ignorar solo las mayúsculas no cumple lo de las tildes ($consulta, torpe: $torpe, quita: $quita)', () async {
        String agenda(String q, String n) => js('class Agenda {\n  constructor() {\n    this.contactos = [];\n  }\n\n'
            '  agregar(nombre) {\n    this.contactos.push({ nombre });\n  }\n\n  buscar(texto) {\n'
            '    const t = $q;\n    return this.contactos.filter((c) => $n.includes(t));\n  }\n}\n\n'
            'module.exports = { Agenda };');
        String caso(String nombre, String q) => js("const { Agenda } = require('../src/agenda');\n"
            "test('busca $q', () => {\n  const a = new Agenda();\n  a.agregar('$nombre');\n  a.agregar('Ana Pérez');\n"
            "  assert.deepEqual(a.buscar('$q').map((c) => c.nombre), ['$nombre']);\n});");
        final soloMayusculas = agenda('texto.toLowerCase()', 'c.nombre.toLowerCase()');
        const sinTildes = r".normalize('NFD').replace(/[\u0300-\u036f]/g, '')";
        final repo = MemoryRepo({
          'src/agenda.js': agenda('texto', 'c.nombre').split('\n').skip(1).join('\n').replaceAll(_f, ''),
          'test/agenda.test.js': "const test = require('node:test');\nconst assert = require('node:assert/strict');\n"
              "const { Agenda } = require('../src/agenda');\n\ntest('exacto', () => {\n  const a = new Agenda();\n"
              "  a.agregar('Marta Gil');\n  assert.deepEqual(a.buscar('Marta').map((c) => c.nombre), ['Marta Gil']);\n});\n",
        });
        var acciones = 0;
        final log = <String>[];
        final res = await TareaCode(repo, const ContextPolicy(8192), (s, x, {maxTokens, temperatura}) async {
          final tildes = x.contains('esto: «tildes') || x.contains('exige: «tildes') || !x.contains('mayúsculas ni tildes');
          if (s == Contraste.sistema) return x.contains('«tildes') ? caso('José María', consulta) : caso('Marta Gil', 'marta');
          if (s == Contraste.sistemaOlvido) {
            if (x.contains('UN solo fallo')) {
              return tildes && quita
                  ? agenda('texto', 'c.nombre.toLowerCase()')
                  : tildes
                  ? agenda('texto$sinTildes', "c.nombre.toLowerCase().replace(/[\\u0300-\\u036f]/g, '')")
                  : agenda('texto', 'c.nombre');
            }
            return x.contains('mayúsculas') ? soloMayusculas : torpe ? agenda('texto', 'c.nombre')
                : agenda('texto$sinTildes', 'c.nombre$sinTildes');
          }
          if (s == Contraste.sistemaCuenta) return '';
          return acciones++ == 0 ? 'plan' : acciones == 2 ? '{"tool":"write","file":"src/agenda.js"}\n$soloMayusculas' : '{"final":"hecho"}';
        }, log.add, () => false)
            .ejecutar('Añade búsqueda sin distinguir mayúsculas ni tildes', ModoCode.programar);
        expect(repo.files.contents('src/agenda.js'), contains('toLowerCase'), reason: log.join('\n'));
        expect(res.verificado, isFalse, reason: log.join('\n'));
      });
    }

    // Lo que pasó con go-intervalos: la prueba buena se descartó porque el modelo no
    // supo arreglar el código, y luego valió la contraria.
    for (final sabe in [false, true]) {
      test('una prueba que no se supo cumplir ${sabe ? 'no estorba si al final se cumple' : 'no se olvida'}', () async {
        String prog(String solapa, String dura) => js('const solapa = (a, b) => $solapa;\n'
            'const duracion = (a) => $dura;\nmodule.exports = { solapa, duracion };');
        const cruzado = 'a.fin + a.ini';
        final repo = MemoryRepo({
          'src/i.js': prog('a.ini < b.fin || b.ini < a.fin', 'a.ini - a.fin').replaceAll(_f, '').trimLeft(),
          'test/i.test.js': "const test = require('node:test');\nconst assert = require('node:assert/strict');\n"
              "const { solapa, duracion } = require('../src/i');\n"
              "test('solapa', () => {\n  assert.ok(!solapa({ ini: 1, fin: 3 }, { ini: 5, fin: 8 }));\n"
              "  assert.ok(solapa({ ini: 1, fin: 6 }, { ini: 5, fin: 8 }));\n});\n"
              "test('dura', () => {\n  assert.equal(duracion({ ini: 2, fin: 6 }), 4);\n});\n",
        });
        String caso(String nombre, String que) => js("const { solapa, duracion } = require('../src/i');\n"
            "test('$nombre', () => {\n  $que\n});");
        const borde = 'solapa({ ini: 1, fin: 3 }, { ini: 3, fin: 8 })';
        const conIgual = 'a.ini <= b.fin && b.ini <= a.fin', bien = 'a.ini < b.fin && b.ini < a.fin';
        var acciones = 0, casos = 0;
        final log = <String>[];
        final res = await TareaCode(repo, const ContextPolicy(8192), (s, x, {maxTokens, temperatura}) async {
          if (s == Contraste.sistema) {
            if (x.contains('encargo: «La duración')) return caso('d', 'assert.equal(duracion({ ini: 3, fin: 9 }), 6);');
            return casos++ == 0 ? caso('borde', 'assert.ok(!$borde);') : caso('otra', sabe ? 'assert.ok(!$borde);' : 'assert.ok($borde);');
          }
          if (s == Contraste.sistemaOlvido) {
            if (x.contains('UN solo fallo')) return x.contains('esto: «La') ? prog(bien, cruzado) : prog(bien, 'a.fin - a.ini');
            return prog('a.ini < b.fin || b.ini < a.fin', 'a.ini - a.fin');
          }
          if (s == Contraste.sistemaCuenta) return 'VALOR: 6';
          return switch (acciones++) {
            0 => 'plan',
            1 => '{"tool":"write","file":"src/i.js"}\n${prog(conIgual, 'a.fin - a.ini')}',
            2 => '{"tool":"write","file":"src/i.js"}\n${prog(sabe ? bien : 'a.ini <= b.ini && b.fin <= a.fin', 'a.fin - a.ini')}',
            _ => '{"final":"hecho"}',
          };
        }, log.add, () => false)
            .ejecutar('Dos intervalos se solapan solo si cada uno empieza antes de que acabe el otro. La duración es fin menos inicio.', ModoCode.programar);
        final t = log.join('\n');
        expect(t.contains('queda sin resolver'), !sabe, reason: t);
        expect(res.verificado, sabe, reason: t);
      });
    }

    // El falso de go-intervalos del 2-1-2027: cambiar «b.ini < a.fin» se nota, pero nadie
    // nota que falta la otra mitad de la condición.
    for (final recupera in [false, true]) {
      test('media condición ${recupera ? 'se recupera y se verifica' : 'no se da por verificada'}', () async {
        String prog(String solapa, String dura) => js('const solapa = (a, b) => $solapa;\n'
            'const duracion = (a) => $dura;\nmodule.exports = { solapa, duracion };');
        const mal = 'a.ini < b.fin || b.ini < a.fin', media = 'a.fin > b.ini', bien = 'a.ini < b.fin && b.ini < a.fin';
        final repo = MemoryRepo({
          'src/i.js': prog(mal, 'a.ini - a.fin').replaceAll(_f, '').trimLeft(),
          'test/i.test.js': "const test = require('node:test');\nconst assert = require('node:assert/strict');\n"
              "const { solapa, duracion } = require('../src/i');\n"
              "test('solapa', () => {\n  assert.ok(!solapa({ ini: 1, fin: 3 }, { ini: 5, fin: 8 }));\n"
              "  assert.ok(solapa({ ini: 1, fin: 6 }, { ini: 5, fin: 8 }));\n});\n"
              "test('dura', () => {\n  assert.equal(duracion({ ini: 2, fin: 6 }), 4);\n});\n",
        });
        String caso(String que) => js("const { solapa, duracion } = require('../src/i');\ntest('c', () => {\n  $que\n});");
        var acciones = 0, pedido = false;
        final log = <String>[];
        final res = await TareaCode(repo, const ContextPolicy(8192), (s, x, {maxTokens, temperatura}) async {
          if (s == Contraste.sistema) {
            return x.contains('encargo: «La duración')
                ? caso('assert.equal(duracion({ ini: 3, fin: 9 }), 6);')
                : caso('assert.ok(!solapa({ ini: 1, fin: 3 }, { ini: 3, fin: 8 }));');
          }
          if (s == Contraste.sistemaOlvido) {
            final c = recupera ? bien : media;
            if (x.contains('UN solo fallo')) {
              return x.contains('esto: «La') ? prog(c, 'a.ini - a.fin') : prog('a.fin >= b.ini', 'a.fin - a.ini');
            }
            return prog(mal, 'a.ini - a.fin');
          }
          if (s == Contraste.sistemaCuenta) return 'VALOR: 6';
          if (x.contains('usaba a.ini en solapa, b.fin en solapa')) {
            pedido = true;
            return recupera ? '{"tool":"write","file":"src/i.js"}\n${prog(bien, 'a.fin - a.ini')}' : '{"final":"hecho"}';
          }
          return switch (acciones++) {
            0 => 'plan',
            1 => '{"tool":"write","file":"src/i.js"}\n${prog(media, 'a.fin - a.ini')}',
            _ => '{"final":"hecho"}',
          };
        }, log.add, () => false)
            .ejecutar('Dos intervalos se solapan solo si cada uno empieza antes de que acabe el otro. La duración es fin menos inicio.', ModoCode.programar);
        final t = log.join('\n');
        expect(pedido, isTrue, reason: t);
        expect(t.contains('solapa ya no mira'), !recupera, reason: t);
        expect(res.verificado, recupera, reason: t);
      });
    }

    test('un programa que lo hace todo mal no demuestra ninguna exigencia', () async {
      final otro = js("const s = require('../src/suma');\ntest('suma', () => a.equal(s(5, 1), 6));");
      final nada = js('module.exports = () => {\n  return null;\n};');
      Future<bool> con(List<String> olvidos) async => (await correr(proyecto(),
              'La función suma los dos números. Los vacíos cuentan como cero.',
              ['plan', write('src/suma.js', bien)],
              casos: [casoSuma, otro], mutantes: olvidos))
          .$1
          .verificado;
      // Fallan los dos casos, pero por no hacer nada.
      expect(await con([nada, nada]), isFalse);
      expect(await con([sinSuma, nada]), isFalse);
    });

    test('un `if` con sangría no es una función que se pierda', () async {
      final repo = MemoryRepo({
        'src/c.js': 'class C {\n  poner(v) {\n    this.v = v;\n    if (v > 3) {\n'
            '      this.v = 3;\n    }\n  }\n}\nmodule.exports = { C };\n',
        'test/c.test.js': "const test = require('node:test');\nconst a = require('node:assert');\n"
            "const { C } = require('../src/c');\ntest('tope', () => { const c = new C(); c.poner(9); a.equal(c.v, 5); });\n",
      });
      await correr(repo, 'El tope es 5', ['plan',
        write('src/c.js', 'class C {\n  poner(v) { this.v = Math.min(v, 5); }\n}\nmodule.exports = { C };')]);
      expect(repo.files.contents('src/c.js'), contains('Math.min'));
    });

    test('con el mismo código no se vuelve a comprobar el encargo', () async {
      final vistas = <String>[];
      final igual = js("const s = require('../src/suma');\ntest('suma', () => a.equal(s(3, 0), 3));");
      await correr(proyecto(), 'Corrige la suma', ['plan', write('src/suma.js', bien)],
          casos: [igual, igual, igual], vistas: vistas);
      expect(vistas.toSet(), hasLength(vistas.length));
    });

    test('dos exigencias: si solo se demuestra una, dice cuál falta', () async {
      final (res, _) = await correr(proyecto(),
          'La función suma los dos números. Lanza un error si falta alguno.',
          ['plan', write('src/suma.js', bien)],
          casos: [casoSuma], mutantes: [sinSuma, js(bien)]);
      expect(res.verificado, isFalse);
      expect(res.evidencia.join(), contains('«Lanza un error si falta alguno»'));
      expect(res.evidencia.join(), isNot(contains('· «La función suma')));
    });

    test('si el encargo es que pasen las pruebas, basta con que pasen', () async {
      final (res, _) = await correr(proyecto(), 'Las pruebas fallan. Corrige el código.',
          ['plan', write('src/suma.js', bien)]);
      expect(res.verificado, isTrue);
      expect(res.evidencia.join(), contains('ahora pasan'));
    });

    group('contraste con el encargo', () {
      MemoryRepo paginas() => MemoryRepo({
            'src/p.js': 'exports.total = (n, t) => Math.floor(n / t);\n',
            'test/p.test.js': "const test = require('node:test');\nconst assert = require('node:assert');\n"
                "const { total } = require('../src/p');\ntest('impar', () => assert.equal(total(5, 2), 3));\n",
          });
      const mal = 'exports.total = (n, t) => Math.floor(n / t) + 1;';
      const bien = 'exports.total = (n, t) => Math.ceil(n / t);';
      const uno = "const { total } = require('../src/p');\n";
      final caso = js("${uno}test('exacta', () => assert.equal(total(4, 2), 2));");
      final otro = js("${uno}test('siete', () => assert.equal(total(7, 2), 4));");
      final sin = js('exports.total = (n, t) => Math.floor(n / t);');
      const pide = 'Cuenta también la última página incompleta';

      test('descubre lo que las pruebas no cubren y se corrige', () async {
        final r = paginas();
        // Tras corregir, 4 / 2 no distingue el defecto y hace falta otro caso.
        final (res, _) = await correr(
            r, pide, ['plan', write('src/p.js', mal), write('src/p.js', bien)],
            casos: [caso, otro], cuentas: ['VALOR: 2'], mutantes: [sin]);
        expect(res.verificado, isTrue);
        expect(r.files.contents('src/p.js'), contains('ceil'));
        expect(res.evidencia.join(), contains('prueba propia'));
        expect(r.files.modified, {'src/p.js'}); // el caso no entra en el cambio
      });
      test('si no lo corrige, no dice «verificado»', () async {
        final r = paginas();
        final (res, _) = await correr(r, pide, ['plan', write('src/p.js', mal)],
            casos: [caso], cuentas: ['VALOR: 2']);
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
          write('src/p.js', 'exports.total = (n, t) => Math.floor(n / t) || 1;'),
        ], casos: [
          js("${uno}test('mal', () => assert.equal(total(5, 2), 2));"),
          otro,
        ], cuentas: ['VALOR: 2'], mutantes: [sin]);
        expect(log.join('\n'), contains('contradice las pruebas'));
        expect(res.verificado, isTrue);
        expect(r.files.contents('src/p.js'), contains('ceil'));
      });
      test('corrige el caso mal calculado sin tocar el código', () async {
        final r = paginas();
        final vistas = <String>[];
        final (res, _) = await correr(r, pide, ['plan', write('src/p.js', bien)],
            casos: [js("${uno}test('mal', () => assert.equal(total(7, 2), 77));")],
            cuentas: ['7 entre 2 son 3,5: hacen falta 4.\nVALOR: 4'],
            mutantes: [sin],
            vistas: vistas);
        expect(res.duda, isFalse);
        expect(res.verificado, isTrue);
        expect(r.files.contents('src/p.js'), contains('ceil'));
        // A ciegas: ni el valor del caso ni el código nuevo.
        final cuentas = vistas.where((v) => v.contains('____ cuando'));
        expect(cuentas.first, contains('total(7, 2), ____)'));
        expect(cuentas, everyElement(isNot(anyOf(contains('77'), contains('ceil')))));
      });
      test('dos cuentas que no coinciden no acusan al código', () async {
        final r = paginas();
        final (res, _) = await correr(r, pide, ['plan', write('src/p.js', bien)],
            casos: [js("${uno}test('mal', () => assert.equal(total(7, 2), 77));"), otro],
            cuentas: ['VALOR: 9'],
            mutantes: [sin]);
        expect(res.verificado, isTrue);
        expect(r.files.contents('src/p.js'), contains('ceil'));
      });
      test('acertar con un solo número no demuestra la fórmula', () async {
        // 5 y 7 entre 2 salen bien; entre 3, no.
        const casual = 'exports.total = (n, t) => Math.floor(n / 2) + 1;';
        final (res, _) = await correr(paginas(), pide, ['plan', write('src/p.js', casual)],
            casos: [otro], mutantes: [sin]);
        expect(res.verificado, isFalse);
      });
      test('un caso que no se puede ejecutar no demuestra nada', () async {
        final (res, _) = await correr(paginas(), pide, ['plan', write('src/p.js', bien)],
            casos: [js("test('x', () => assert.equal(noExiste(1), 2));")],
            mutantes: [sin]);
        expect(res.verificado, isFalse);
        expect(res.evidencia.join(), contains('Sin comprobar'));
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
      expect(res.duda, isTrue); // nadie ha demostrado el encargo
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
      ], casos: [casoSuma], mutantes: [sinSuma]);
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
      expect(res.duda, isTrue); // nadie ha demostrado el encargo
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
      ], casos: [casoSuma], mutantes: [sinSuma]);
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
