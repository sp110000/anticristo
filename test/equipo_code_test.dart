// Lo que hace que Code pueda trabajar solo: recordar, saber parar, volver al
// último punto bueno, repartir el encargo y elegir modelo.
import 'dart:io';

import 'package:test/test.dart';
import 'package:vierordt/services/code/app_datos.dart';
import 'package:vierordt/services/code/context_policy.dart';
import 'package:vierordt/services/code/memoria_proyecto.dart';
import 'package:vierordt/services/code/js_local.dart';
import 'package:vierordt/services/code/memory_repo.dart';
import 'package:vierordt/services/code/repository.dart';
import 'package:vierordt/services/code/code_agent.dart';
import 'package:vierordt/services/code/selector_modelo.dart';
import 'package:vierordt/services/code/tarea_code.dart';
import 'package:vierordt/services/code/subagentes.dart';
import 'package:vierordt/services/code/vigilante.dart';

const _f = '```';

void main() {
  group('especialistas de solo lectura', () {
    test('dos contextos independientes y acotados, sin interpretar acciones', () async {
      const policy = ContextPolicy(2048);
      final vistos = <Especialista>[];
      final entradas = <String>[];
      final informes = await Subagentes.revisar(
        objetivo: 'Corrige el total',
        cambios: {'a.js': ('x', 'nuevo valor\n' * 800), 'b.js': (null, 'nuevo')},
        contexto: policy, cancelar: () => false, alEmpezar: vistos.add,
        generar: (s, x, {maxTokens, temperatura}) async {
          expect(maxTokens, 160);
          expect(s.length + x.length, lessThanOrEqualTo(policy.inputChars));
          entradas.add(x);
          return entradas.length == 1 ? 'Hallazgo privado' : '{"tool":"write","file":"b.js"}';
        });
      expect(vistos, Especialista.values);
      expect(entradas.last, contains('b.js'));
      expect(entradas.last, isNot(contains('Hallazgo privado')));
      expect(informes.first.texto, 'Hallazgo privado');
      expect(informes.last.texto, contains('Sin informe'));
    });

    test('etiqueta el cambio y detecta una propuesta numérica repetida', () async {
      final entradas = <String>[];
      final informes = await Subagentes.revisar(
        objetivo: 'Corregir el total', evidencia: 'Con 15 artículos devuelve 90',
        cambios: {'a.js': ('if (n >= 10) return 80;', 'if (n >= 10) return 90;')},
        contexto: const ContextPolicy(4096), cancelar: () => false, alEmpezar: (_) {},
        generar: (s, x, {maxTokens, temperatura}) async {
          entradas.add(x);
          return entradas.length == 1 ? 'Cambio de 90 a 80' : 'Entrada 15, resultado 90';
        });
      expect(entradas.first, contains('ANTES: if (n >= 10) return 80;'));
      expect(entradas.first, contains('AHORA: if (n >= 10) return 90;'));
      expect(entradas.last, contains('límite exacto n = 10'));
      expect(informes.first.texto, contains('anterior era 80 y el actual es 90'));
      expect(informes.last.texto, contains('repite los valores'));
    });

    test('si cambia la copia se descarta la revisión y no se llama al siguiente', () async {
      var llamadas = 0;
      final informes = await Subagentes.revisar(
        objetivo: 'Tarea', cambios: {'a.js': ('x', 'y')},
        contexto: const ContextPolicy(4096), cancelar: () => llamadas > 0, alEmpezar: (_) {},
        generar: (s, x, {maxTokens, temperatura}) async {
          llamadas++;
          return 'Informe anterior';
        });
      expect(llamadas, 1);
      expect(informes, isEmpty);
    });

    test('un fallo del primer especialista no impide la segunda revisión', () async {
      var llamadas = 0;
      final informes = await Subagentes.revisar(
        objetivo: 'Tarea', cambios: {'a.js': ('x', 'y')},
        contexto: const ContextPolicy(4096), cancelar: () => false, alEmpezar: (_) {},
        generar: (s, x, {maxTokens, temperatura}) async {
          if (llamadas++ == 0) throw StateError('sin respuesta');
          return 'Prueba de frontera';
        });
      expect(informes.last.texto, 'Prueba de frontera');
    });
  });

  group('memoria del proyecto', () {
    test('estructura, dependencias, símbolos y relaciones salen del código', () {
      final m = MemoriaProyecto()..indexar({
        'pubspec.yaml': 'name: x\ndependencies:\n  flutter:\n    sdk: flutter\n  pdf: ^3.0.0\ndev_dependencies:\n  test: any\n',
        'lib/a.dart': "import 'b.dart';\nclass A {}\n",
        'lib/b.dart': 'int suma(int a) => a;\n',
        'README.md': '# x\n',
      });
      expect(m.dependencias, ['flutter', 'pdf', 'test']);
      expect(m.carpetas, {'lib': 2});
      expect(m.indice['lib/a.dart']!.usa, ['lib/b.dart']);
      expect(m.indice['lib/b.dart']!.simbolos, ['suma:1']);
      final otra = MemoriaProyecto.leer(m.json());
      expect(otra.json(), m.json());
    });

    test('un arreglo se reconoce aunque cambien la línea y los datos', () {
      final m = MemoriaProyecto()
        ..aprende('PRUEBAS\nlib/a.dart:12: TypeError: expected 40, got 36', 'lib/a.dart', '--- a\n+++ b\n-  x\n+  y');
      expect(m.conocido('lib/a.dart:90: TypeError: expected 7, got 3')!.arreglo, '-  x\n+  y');
      expect(m.conocido('lib/a.dart:90: SyntaxError: falta algo'), isNull);
    });

    test('guarda gustos, no contraseñas, y entiende lo antiguo o roto', () {
      final m = MemoriaProyecto()..preferenciasDe('Añade un total. Siempre usa comillas simples. Y nunca toques api.js');
      expect(m.preferencias, contains('Siempre usa comillas simples'));
      m.decide('clave ghp_${'a1B2' * 10}');
      expect(m.decisiones, isEmpty);
      expect(MemoriaProyecto.leer('["una tarea"]').tareas, ['una tarea']);
      expect(MemoriaProyecto.leer('{roto').tareas, isEmpty);
      expect(MemoriaProyecto.leer('{"errores":[{"f":3}],"indice":{"a":"b"}}').errores, isEmpty);
    });

    test('se queda en el equipo entre dos aperturas y se borra', () async {
      final d = Directory.systemTemp.createTempSync('memoria');
      File('${d.path}/a.js').writeAsStringSync('const a = 1;\n');
      final repo = await LocalRepo.open(d.path);
      addTearDown(() => d.deleteSync(recursive: true));
      addTearDown(repo.forget);
      await repo.escribirMemoria((MemoriaProyecto()..prefiere('todo en español')).json());
      await repo.remember('una tarea');
      final m = MemoriaProyecto.leer(await (await LocalRepo.open(d.path)).leerMemoria());
      expect(m.preferencias, ['todo en español']);
      expect(m.tareas, ['una tarea']);
      await repo.forget();
      expect(await repo.leerMemoria(), isNull);
    }, testOn: 'linux');
  });

  group('vigilante', () {
    test('para al llegar al límite de respuestas o de tiempo', () {
      final v = Vigilante(const Limites(llamadas: 2));
      v..empieza(Papel.programador)..empieza(Papel.revisor);
      expect(v.agotado, isTrue);
      expect(v.motivo, contains('2 respuestas'));
      var ahora = DateTime(2026);
      final t = Vigilante(const Limites(tiempo: Duration(minutes: 5)), () => ahora)..empieza(Papel.arquitecto);
      expect(t.agotado, isFalse);
      ahora = ahora.add(const Duration(minutes: 6));
      expect(t.agotado, isTrue);
    });

    test('nota que da vueltas sobre el mismo código', () {
      final v = Vigilante();
      for (var i = 0; i < 4; i++) {
        v..falla({'a': '1'})..falla({'a': '2'});
      }
      expect(v.agotado, isFalse);
      v.falla({'a': '1'});
      expect(v.motivo, contains('mismo código'));
    });

    test('vuelve al punto que llegó más lejos, no al último', () {
      final v = Vigilante()..guarda('pasa', {'a': 'bueno'}, 2);
      for (var i = 0; i < 20; i++) {
        v.guarda('compila', {'a': '$i'}, 1);
      }
      expect(v.mejor!.archivos, {'a': 'bueno'});
      expect(v.puntos.length, lessThanOrEqualTo(12));
    });
  });

  test('reparte lo que la persona enumeró', () {
    expect(Partes.de('Arregla la suma'), isEmpty);
    final p = Partes.de('En la tienda:\n1. Añade un total con IVA\n2. Ordena los pedidos por fecha\n');
    expect(p, hasLength(2));
    expect(p.first, allOf(startsWith('Añade un total con IVA'), contains('En la tienda')));
  });

  test('al agotar el límite deja el último punto bueno y no lo da por hecho', () async {
    final r = MemoryRepo({
      'src/a.js': 'function a() {\n  return 1;\n}\nmodule.exports = { a };\n',
      'test/a.test.js': "const test = require('node:test');\nconst assert = require('node:assert/strict');\nconst { a } = require('../src/a');\ntest('a', () => assert.equal(a(), 2));\n",
    }, nombre: 'x');
    var n = 0;
    final res = await TareaCode(r, const ContextPolicy(4096), (s, x, {maxTokens, temperatura}) async {
      n++;
      return '{"tool":"write","file":"src/a.js"}\n${_f}js\nfunction a() {\n  return ${n + 10};\n}\nmodule.exports = { a };\n$_f';
    }, (_) {}, () => false, vigilante: Vigilante(const Limites(llamadas: 4))).ejecutar('a() tiene que devolver 2', ModoCode.programar);
    expect(res.verificado, isFalse);
    expect(res.respuesta, contains('He parado'));
    expect(n, lessThanOrEqualTo(5));
  }, testOn: 'linux', skip: JsLocal.disponible ? false : 'requiere QuickJS nativo');

  group('elige modelo', () {
    const gb = 1000000000;
    final todos = [
      const ModeloLocal('/m/qwen2.5-0.5b-q4.gguf', gb ~/ 2),
      const ModeloLocal('/m/qwen2.5-coder-1.5b-q4.gguf', gb),
      const ModeloLocal('/m/qwen2.5-coder-3b-q4.gguf', 2 * gb),
      const ModeloLocal('/m/qwen2.5-coder-7b-q4.gguf', 4700000000),
      const ModeloLocal('/m/multilingual-e5-small-q5.gguf', gb ~/ 10),
    ];
    List<String> elige(Dificultad d, int libre, {int nucleos = 8}) => [
      for (final e in SelectorModelo.orden(todos, d, libreMb: libre, nucleos: nucleos)) e.modelo.nombre.split('-')[2]
    ];
    test('según la dificultad y la memoria libre', () {
      expect(elige(Dificultad.facil, 16000), ['1.5b', '3b', '7b']);
      expect(elige(Dificultad.media, 16000), ['3b', '7b']);
      expect(elige(Dificultad.alta, 16000), ['7b']);
      // Con poca memoria, el mayor que cabe; nunca uno de búsqueda.
      expect(elige(Dificultad.alta, 4000), ['3b']);
      expect(elige(Dificultad.alta, 2200), ['1.5b']);
      expect(SelectorModelo.orden(todos, Dificultad.alta, libreMb: 300), isEmpty);
      expect(elige(Dificultad.alta, 16000, nucleos: 2), ['3b']);
    });
    test('mide la dificultad por el encargo y el proyecto', () {
      expect(Dificultad.de('corrige la suma'), Dificultad.facil);
      expect(Dificultad.de('refactoriza la autenticación', archivos: 100), Dificultad.alta);
      expect(Dificultad.de('crea en Flutter una app para gestionar clientes'), Dificultad.facil);
      expect(Dificultad.de('crea en Flutter una calculadora'), Dificultad.media);
    });
  });

  group('apps de datos en Flutter', () {
    const encargo = 'Crea en Flutter una app de historias clínicas con pacientes. Cada uno con nombre, documento y alergias. Informe en PDF.';
    const diseno = 'app: Historias clínicas\nentidad: Paciente\ncampo: nombre | texto | obligatorio\ncampo: class | texto\n'
        'campo: alergias | largo\ncampo: nombre | texto\ncampo: sexo | opciones: F, M\n'
        'entidad: Consulta de Paciente\ncampo: motivo | texto\ncampo: paciente | texto\nentidad: Text de Text\ncampo: n° | entero\ncampo: fecha | fecha\n';
    test('lee el diseño, lo corrige y dice lo que falta', () {
      final d = AppDatos.leer(diseno, encargo)!;
      expect(d.pdf, isTrue);
      expect(d.entidades.map((e) => e.clase), ['Paciente', 'Consulta', 'TextDato']);
      expect(d.entidades[0].campos.map((c) => c.id), ['nombre', 'classDato', 'alergias', 'sexo']);
      // El paciente de la consulta es la relación, no un texto suelto.
      expect(d.entidades[1].campos.map((c) => c.id), ['motivo']);
      expect(d.entidades[1].padre, 'Paciente');
      expect(d.entidades[2].padre, isNull);
      expect(d.faltan(encargo), ['documento']);
      expect(AppDatos.leer('no sé', encargo), isNull);
      expect([for (final x in ['Historia clínica', 'Lápiz', 'Medicación', 'Orden de compra', 'Lunes']) AppDatos.plural(x)],
          ['Historias clínicas', 'Lápices', 'Medicaciones', 'Ordenes de compra', 'Lunes']);
    });

    test('la app creada pasa el analizador y sus pruebas', () async {
      final d = Directory.systemTemp.createTempSync('app');
      addTearDown(() => d.deleteSync(recursive: true));
      final repo = await LocalRepo.open(d.path);
      final registro = <String>[];
      final r = await TareaCode(repo, const ContextPolicy(4096), (s, x, {maxTokens, temperatura}) async =>
          diseno.replaceFirst('campo: alergias', 'campo: documento | texto\ncampo: alergias'), registro.add, () => false)
          .ejecutar(encargo, ModoCode.programar);
      expect(r.verificado, isTrue, reason: '${r.respuesta}\n${r.evidencia}\n${registro.join('\n')}');
      expect(repo.files.created, containsAll(['lib/main.dart', 'lib/informe.dart', 'test/app_test.dart']));
    }, timeout: const Timeout(Duration(minutes: 6)),
        skip: Platform.isLinux && Platform.environment['FLUTTER_ROOT'] != null &&
            File('/usr/bin/bwrap').existsSync() ? false : 'necesita Flutter y Bubblewrap');
  });
}
