// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Lo adaptado de OpenCode y VS Code: diferencias, unión a tres, edición
// tolerante, parches de Codex y búsqueda por letras sueltas.
import 'dart:io';
import 'dart:math';

import 'package:test/test.dart';
import 'package:vierordt/services/code/accion_modelo.dart';
import 'package:vierordt/services/code/code_agent.dart';
import 'package:vierordt/services/code/context_policy.dart';
import 'package:vierordt/services/code/copia_guardada.dart';
import 'package:vierordt/services/code/guardado.dart';
import 'package:vierordt/services/code/memory_repo.dart';
import 'package:vierordt/services/code/parche.dart';
import 'package:vierordt/services/code/repository.dart';
import 'package:vierordt/services/code/tarea_code.dart';
import 'package:vierordt/services/code/texto/diferencias.dart';
import 'package:vierordt/services/code/texto/difusa.dart';
import 'package:vierordt/services/code/texto/edicion.dart';
import 'package:vierordt/services/code/texto/fusion.dart';
import 'package:vierordt/services/code/texto/parche_codex.dart';

List<String> rehacer(List<String> a, List<String> b, List<Tramo> l) {
  final out = <String>[];
  var i = 0;
  for (final t in l) {
    out
      ..addAll(a.sublist(i, t.a0))
      ..addAll(b.sublist(t.b0, t.b1));
    expect(t.a0 - i, greaterThanOrEqualTo(0));
    i = t.a1;
  }
  return out..addAll(a.sublist(i));
}

/// Unas cuantas ediciones al azar sobre [l].
List<String> alterar(List<String> l, Random r, int veces, String marca) {
  final out = [...l];
  for (var i = 0; i < veces; i++) {
    final p = r.nextInt(out.length + 1);
    switch (r.nextInt(3)) {
      case 0:
        out.insert(p, r.nextBool() ? '  }' : '$marca$i');
      case 1 when p < out.length:
        out.removeAt(p);
      default:
        if (p < out.length) out[p] = '$marca$i';
    }
  }
  return out;
}

void main() {
  final azar = Random(7);
  List<String> archivo(int n) => [
        for (var i = 0; i < n; i++)
          switch (azar.nextInt(4)) { 0 => '', 1 => '  }', 2 => '  return x;', _ => '  linea $i' }
      ];

  group('diferencias', () {
    test('reconstruyen el segundo texto, en tabla y en Myers', () {
      for (var k = 0; k < 400; k++) {
        final a = archivo(azar.nextInt(40)), b = alterar(a, azar, azar.nextInt(9), 'x');
        expect(rehacer(a, b, Diferencias.calcular(a, b)), b, reason: '$a → $b');
      }
      for (var k = 0; k < 12; k++) {
        final a = archivo(3000), b = alterar(a, azar, 200, 'x');
        final d = Diferencias.calcular(a, b);
        expect(rehacer(a, b, d), b);
        expect(d.length, greaterThan(50), reason: 'no lo da todo por cambiado');
      }
    });

    test('dos archivos grandes sin nada en común no bloquean', () {
      final a = [for (var i = 0; i < 20000; i++) 'a$i'], b = [for (var i = 0; i < 20000; i++) 'b$i'];
      final reloj = Stopwatch()..start();
      expect(rehacer(a, b, Diferencias.calcular(a, b)), b);
      final c = [for (var i = 0; i < 20000; i++) i.isEven ? 'a$i' : 'c$i'];
      expect(rehacer(a, c, Diferencias.calcular(a, c)), c);
      expect(reloj.elapsed, lessThan(const Duration(seconds: 10)));
    });

    test('una función nueva se ve entera, no a caballo entre dos', () {
      final a = 'void a() {\n  x();\n}\n\nvoid c() {\n  x();\n}'.split('\n');
      final b = 'void a() {\n  x();\n}\n\nvoid b() {\n  x();\n}\n\nvoid c() {\n  x();\n}'.split('\n');
      final t = Diferencias.calcular(a, b).single;
      expect(b.sublist(t.b0, t.b1).where((l) => l.isNotEmpty).first, 'void b() {');
      expect(b.sublist(t.b0, t.b1).where((l) => l.isNotEmpty).last, '}');
    });

    test('un bloque que cambia de sitio se reconoce', () {
      const f = 'int suma(int a) {\n  return a + 1;\n}\n';
      const r = 'const uno = 1;\nconst dos = 2;\nconst tres = 3;\nconst cuatro = 4;\n';
      final fs = Parche.fragmentos('$f$r', '$r$f');
      expect(Parche.movidos('$f$r', '$r$f', fs).values, {'movido a la línea 5', 'movido desde la línea 1'});
      expect(Parche.movidos('a\nb\n', 'b\n', Parche.fragmentos('a\nb\n', 'b\n')), isEmpty);
    });
  });

  group('unión a tres', () {
    test('cambios en sitios distintos se juntan; en el mismo, chocan', () {
      const base = 'uno\ndos\ntres\ncuatro\ncinco\n';
      final u = Fusion.unir(base, base.replaceFirst('uno', 'UNO'), '${base}seis\n');
      expect(u.choques, isEmpty);
      expect(u.texto, 'UNO\ndos\ntres\ncuatro\ncinco\nseis\n');
      final c = Fusion.unir(base, base.replaceFirst('tres', 'mío'), base.replaceFirst('tres', 'suyo'));
      expect(c.choques.single.linea, 3);
      expect(c.choques.single.mio, ['mío']);
      expect(c.choques.single.suyo, ['suyo']);
      final i = base.replaceFirst('tres', 'igual');
      expect(Fusion.unir(base, i, '${i}más\n').choques, isEmpty, reason: 'los dos hicieron lo mismo');
      expect(Fusion.unir(base, i, '${i}más\n').texto, '${i}más\n');
    });

    test('coincide con git merge-file siempre que los dos unen', () {
      final d = Directory.systemTemp.createTempSync('fusion-');
      addTearDown(() => d.deleteSync(recursive: true));
      var unidos = 0;
      for (var k = 0; k < 150; k++) {
        final base = [for (var i = 0; i < 30; i++) 'linea $i'];
        final textos = {
          'mio': alterar(base, azar, 2, 'm'), 'base': base, 'suyo': alterar(base, azar, 2, 's'),
        }.map((n, l) => MapEntry(n, '${l.join('\n')}\n'));
        textos.forEach((n, t) => File('${d.path}/$n').writeAsStringSync(t));
        final g = Process.runSync('git', ['merge-file', '-p', 'mio', 'base', 'suyo'], workingDirectory: d.path);
        final u = Fusion.unir(textos['base']!, textos['mio']!, textos['suyo']!);
        if (g.exitCode != 0 || u.choques.isNotEmpty) continue;
        unidos++;
        expect(u.texto, g.stdout);
      }
      expect(unidos, greaterThan(50));
    });

    group('al guardar', () {
      late Directory d;
      late LocalRepo r;
      const base = 'a = 1\nb = 2\nc = 3\nd = 4\ne = 5\n';
      File f() => File('${d.path}/x.py');
      setUp(() async {
        d = Directory.systemTemp.createTempSync('unir-');
        f().writeAsStringSync(base);
        r = await LocalRepo.open(d.path);
        r.files.updateCopy('x.py', base.replaceFirst('a = 1', 'a = 10'), base);
      });
      tearDown(() => d.deleteSync(recursive: true));

      test('lo que cambió fuera en otra parte del mismo archivo no se pierde', () async {
        f().writeAsStringSync(base.replaceFirst('e = 5', 'e = 50'));
        var avisado = false;
        final g = await guardarCopia(r, comprobado: false, alTraer: () => avisado = true);
        expect(g.ajenos, ['x.py']);
        expect(avisado, isTrue);
        expect(f().readAsStringSync(), 'a = 10\nb = 2\nc = 3\nd = 4\ne = 50\n');
        expect(g.escrito['x.py'], f().readAsStringSync());
      });

      test('si es en la misma línea no se toca nada y se dice cuál', () async {
        final suyo = base.replaceFirst('a = 1', 'a = 7');
        f().writeAsStringSync(suyo);
        await expectLater(guardarCopia(r, comprobado: false, alTraer: () {}),
            throwsA(isA<StateError>().having((e) => e.message, 'motivo', contains('línea 1'))));
        expect(f().readAsStringSync(), suyo);
        expect(r.files.contents('x.py'), contains('a = 10'));
      });

      test('una sesión guardada se une con lo que ha cambiado después', () async {
        final copia = CopiaGuardada.de(r);
        f().writeAsStringSync(base.replaceFirst('e = 5', 'e = 50'));
        final otra = await LocalRepo.open(d.path);
        final p = CopiaGuardada.aplicar(otra, copia);
        expect(p.conflictos, isEmpty);
        expect(p.unidos, ['x.py']);
        expect(otra.files.contents('x.py'), contains('a = 10'));
        expect(otra.files.contents('x.py'), contains('e = 50'));
        f().writeAsStringSync(base.replaceFirst('a = 1', 'a = 7'));
        expect(CopiaGuardada.aplicar(await LocalRepo.open(d.path), copia).conflictos.keys, ['x.py']);
      });

      test('un borrado no se repite si el archivo ha cambiado, y se dice', () async {
        final uno = await LocalRepo.open(d.path);
        uno.files.delete('x.py', uno.original('x.py'));
        final copia = CopiaGuardada.de(uno);
        f().writeAsStringSync('$base# nuevo\n');
        final otra = await LocalRepo.open(d.path);
        expect(CopiaGuardada.aplicar(otra, copia).sinBorrar, ['x.py']);
        expect(otra.files.names, contains('x.py'));
      });
    }, skip: LocalRepo.supported ? false : 'Escritorio');
  });

  group('edición', () {
    String? pon(String t, String v, String n) => Edicion.aplicar(t, v, n).texto;

    test('un archivo de Windows sigue siéndolo', () {
      expect(pon('a\r\nb\r\nc\r\n', 'a\nb', 'a\nx\nb'), 'a\r\nx\r\nb\r\nc\r\n');
      expect(pon('if (x) {\r\n    y();\r\n}\r\n', 'y();', 'y();\nz();'),
          'if (x) {\r\n    y();\r\nz();\r\n}\r\n');
      // Mezclado: lo que no se toca no cambia.
      expect(pon('a\nb\r\nc\n', 'c', 'd'), 'a\nb\r\nd\n');
    });

    test('comillas tipográficas, espacios al final y sangría', () {
      expect(pon("x = 'a';\n", 'x = ‘a’;', "x = 'b';"), "x = 'b';\n");
      expect(pon('uno  \ndos\n', 'uno\ndos', 'tres'), 'tres\n');
      expect(pon('class A {\n    f() {\n      g();\n    }\n}\n', 'f() {\n  g();\n}', 'f() {\n  h();\n}'),
          'class A {\n    f() {\n      h();\n    }\n}\n');
    });

    test('cuando no se puede, dice dónde mirar', () {
      const t = 'def total(xs):\n    s = 0\n    for x in xs:\n        s += x\n    return s\n';
      expect(Edicion.aplicar(t, 'def total(xs):\n    s = 1\n    for x in xs:', 'z').motivo,
          allOf(contains('Lo más parecido'), contains('2:     s = 0')));
      expect(Edicion.aplicar(t, 'return suma', 'z').motivo, isNot(contains('null')));
      expect(Edicion.aplicar('a();\nb();\na();\n', 'a();', 'c();').motivo,
          allOf(contains('2 veces'), contains('1: a();'), contains('3: a();')));
      expect(Edicion.aplicar('// esto ya está hecho aquí\n', 'viejo de antes', '// esto ya está hecho aquí').motivo,
          allOf(contains('no ha cambiado nada'), contains('es otra')));
      expect(Edicion.aplicar(t, 'no tiene nada que ver con ello', 'z').motivo, isNot(contains('parecido')));
    });

    test('el modelo recibe esa pista en la ronda siguiente', () async {
      final r = MemoryRepo({'a.js': 'exports.suma = (a, b) => a - b;\nexports.n = 1;\n'});
      final visto = <String>[];
      var fallo = true;
      await TareaCode(r, const ContextPolicy(8192), (s, x, {maxTokens, temperatura}) async {
        visto.add(x);
        if (x.contains('sin código, un plan')) return '1. Cambiar el signo.';
        return x.contains('Paso actual') && fallo && !(fallo = false)
            ? '{"tool":"replace","file":"a.js","old":"exports.suma = (a, b) => a * b;","new":"exports.suma = (a, b) => a + b;"}'
            : '{"tool":"replace","file":"a.js","old":"a - b","new":"a + b"}';
      }, (_) {}, () => false)
          .ejecutar('Corrige la suma de a.js', ModoCode.programar);
      expect(visto.join(), contains('1: exports.suma = (a, b) => a - b;'));
      expect(r.files.contents('a.js'), contains('a + b'));
    });
  });

  group('parche de Codex', () {
    const parche = '*** Begin Patch\n*** Update File: src/a.js\n@@ function b() {\n'
        '-  return 1;\n+  return 2;\n }\n*** Add File: src/n.js\n+exports.n = {};\n'
        '*** Delete File: src/v.js\n*** End Patch';
    test('se convierte en acciones y se aplica en la función señalada', () async {
      final w = CodeWorkspace(limit: 10)
        ..add('src/a.js', 'function a() {\n  return 1;\n}\nfunction b() {\n  return 1;\n}\n')
        ..add('src/v.js', 'x\n');
      final l = AccionModelo.leerTodas('Lo cambio así:\n$parche\n');
      expect(l.map((a) => a['tool']), ['patch', 'write', 'delete']);
      for (final a in l) {
        expect(await w.execute(a, (_, __, ___) async => true), startsWith('Cambio aplicado'));
      }
      expect(w.contents('src/a.js'), 'function a() {\n  return 1;\n}\nfunction b() {\n  return 2;\n}\n');
      expect(w.contents('src/n.js'), 'exports.n = {};\n');
      expect(w.names, isNot(contains('src/v.js')));
    });

    test('uno cortado no se aplica, y uno mal escrito dice la línea', () async {
      final corto = parche.substring(0, 80);
      expect(AccionModelo.leerTodas(corto), isEmpty);
      expect(AccionModelo.incompleta(corto), isTrue);
      expect(AccionModelo.incompleta(parche), isFalse);
      final mal = AccionModelo.leerTodas('*** Begin Patch\n*** Update File: a.js\nhola\n*** End Patch').single;
      expect(await CodeWorkspace(limit: 3).execute(mal, (_, __, ___) async => true), contains('Línea 3'));
    });

    test('contexto que no está, final del archivo y saltos de Windows', () {
      List<TrozoParche> t(String c) =>
          (ParcheCodex.leer('*** Begin Patch\n*** Update File: x\n$c\n*** End Patch').single as CambiaArchivo).trozos;
      expect(ParcheCodex.aplicar('a\n', t('@@ nada\n-a\n+b')).motivo, contains('«nada»'));
      expect(ParcheCodex.aplicar('a\nb\na\n', t('@@\n-a\n+c\n*** End of File')).texto, 'a\nb\nc\n');
      expect(ParcheCodex.aplicar('a\r\nb\r\n', t('@@\n a\n+x\n b')).texto, 'a\r\nx\r\nb\r\n');
      expect(ParcheCodex.aplicar('a\nb\n', t('@@\n-b\n+B\n@@\n-a\n+A')).motivo, contains('orden'));
    });
  });

  test('los archivos se encuentran por unas letras', () {
    const l = ['lib/services/code/tarea_code.dart', 'lib/tarea/otro.dart', 'test/tarea_code_test.dart',
      'lib/screens/code_screen.dart', 'README.md'];
    expect(Difusa.rutas(l, 'tcode').first, 'lib/services/code/tarea_code.dart');
    expect(Difusa.rutas(l, 'readme'), ['README.md']);
    expect(Difusa.rutas(l, 'screens/code').first, 'lib/screens/code_screen.dart');
    expect(Difusa.rutas(l, 'zzz'), isEmpty);
  });

  test('manda el AGENTS.md de la carpeta en la que se trabaja', () async {
    final r = MemoryRepo({
      'AGENTS.md': 'Comillas simples.', 'web/AGENTS.md': 'Comillas dobles.', 'otra/AGENTS.md': 'Nada.',
      'web/a.js': 'exports.a = 1;\n', 'otra/b.py': 'b = 1\n',
    });
    var visto = '';
    await TareaCode(r, const ContextPolicy(8192), (s, x, {maxTokens, temperatura}) async {
      visto = x;
      return '{"final":"ok"}';
    }, (_) {}, () => false)
        .ejecutar('Pon a a 2 en web/a.js', ModoCode.planificar);
    expect(visto.indexOf('Comillas simples'), lessThan(visto.indexOf('Comillas dobles')));
    expect(visto, contains('Comillas simples'));
  });
}
