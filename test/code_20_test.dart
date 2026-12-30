// Copyright (c) 2026 Santiago Polo Ballesteros. Ver LICENSE.
import 'package:flutter_test/flutter_test.dart';
import 'package:vierordt/services/code/bitacora_code.dart';
import 'package:vierordt/services/code/code_agent.dart';
import 'package:vierordt/services/code/reparacion_literal.dart';
import 'package:vierordt/services/code/source_map.dart';

void main() {
  test('impacto en proyecto grande, altas, bajas y lotes sin índice obsoleto', () async {
    final f = CodeWorkspace(limit: 5000);
    for (var i = 0; i < 3800; i++) {
      f.add('x$i.js', 'export const x$i = $i;');
    }
    f.add('app.js', "require('./x3799');");
    f.add('test/run.js', "require('../app');");
    expect(f.graph.impacto('x3799.js').last, ['x3799.js', 'app.js', 'test/run.js']);
    await f.execute({'tool': 'batch', 'edits': [
      {'file': 'app.js', 'old': 'x3799', 'new': 'nuevo'},
    ]}, (n, a, b) async => true);
    expect(f.graph.impacto('x3799.js'), isEmpty);
    f.create('nuevo.js', 'export const y = 4;');
    expect(f.graph.impacto('nuevo.js').length, 2);
    f.discard('nuevo.js');
    expect(f.graph.usa('app.js'), isEmpty);
    f.updateCopy('app.js', "require('./x19');", '');
    expect(f.graph.impacto('x19.js').length, 2);
  });

  test('una declaración ambigua o fuera del símbolo no se escribe', () async {
    final f = CodeWorkspace()..add('tarifa.py',
        'def base():\n    return 1\ndef precio():\n    return 2\ndef base():\n    return 3');
    for (final symbol in ['base', 'precio', 'desconocido']) {
      await f.execute({'tool': 'replace', 'symbol': symbol, 'file': 'tarifa.py',
          'old': 'return 1', 'new': 'return 9'}, (n, a, b) async => true);
      expect(f.modified, isEmpty);
    }
  });

  test('un lote no pisa un archivo tocado durante la aprobación', () async {
    final f = CodeWorkspace()..add('a.js', 'x')..add('b.js', 'x');
    final estado = await f.execute({'tool': 'batch', 'edits': [
      for (final p in f.names) {'file': p, 'old': 'x', 'new': 'y'},
    ]}, (ruta, antes, despues) async {
      if (ruta == 'b.js') f.dePersona.add('a.js');
      return true;
    });
    expect(estado, contains('cambió'));
    expect(f.modified, isEmpty);
  });

  test('el índice invalida cambios de ruta aunque se mantenga el tamaño', () {
    final g = SourceMap()..refresh({'a.js': "require('./b')", 'b.js': "require('./a')"});
    expect(g.impacto('a.js'), [['a.js', 'b.js']]);
    g.refresh({'a.js': "require('./b')", 'c.js': ''});
    expect(g.related('a.js'), isEmpty);
    expect(g.impacto('b.js'), isEmpty);
  });

  test('caché separa formatos, límites y no sobrevive a la tarea', () {
    final m = MedicionCode();
    final k = m.clave('x', 80, null);
    m.registrar(k, 1, 'listo', 15);
    expect(m.buscar(k), 'listo');
    expect(m.buscar(m.clave('x', 81, null)), isNull);
    expect(m.buscar(m.clave('x', 80, 'json')), isNull);
    m.liberar();
    expect(m.buscar(k), isNull);
    expect(m.aciertos, 1);
  });

  test('recuerdo léxico exige afinidad', () {
    const pasado = ['Cambia el algoritmo de ranking en mapa.dart'];
    expect(BitacoraCode.recordar('Revisa mapa.dart', pasado), pasado.first);
    expect(BitacoraCode.recordar('Cambia el color', pasado), '');
  });

  test('hipótesis numéricas ambiguas o sin aserción se descartan', () {
    for (final codigo in ['return 1;\nreturn 1;', 'return 10;', 'return 1 + 2;', '// return 1;']) {
      expect(ReparacionLiteral.proponer(codigo, 'expected 2, got 1', ['if (n != 2)']), isNull);
    }
    for (final error in ['expected 2, got 1\nexpected 4, got 8', 'expected 2, got 1.5',
      'expected 2;write, got 1', 'expected 2, got 1x']) {
      expect(ReparacionLiteral.proponer('return 1;', error, ['if (n != 2)']), isNull);
    }
    expect(ReparacionLiteral.proponer('return 1;', 'expected 2, got 1', []), isNull);
  });
}
