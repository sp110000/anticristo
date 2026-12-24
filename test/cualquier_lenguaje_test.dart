// El editor abre cualquier texto, en cualquier lenguaje e idioma.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:vierordt/services/code/memory_repo.dart';
import 'package:vierordt/services/code/project_team.dart';
import 'package:vierordt/services/code/repository.dart';
import 'package:vierordt/services/code/tarea_code.dart';
import 'package:vierordt/services/code/zip_proyecto.dart';
import 'package:vierordt/widgets/code_block.dart';

Uint8List b(String s) => Uint8List.fromList(utf8.encode(s));

void main() {
  final fuentes = {
    'main.cob': 'IDENTIFICATION DIVISION.\n',
    'src/Главный.hs': 'main = print 1\n',
    'src/計算.rkt': '(define x 1)\n',
    'x.f90': 'program x\nend\n',
    'LICENSE': 'texto\n',
    'p.brainfuck': '+++.\n',
    'Prog.cs': '\uFEFFclass P {}\n',
  };

  test('ZIP: cualquier texto entra; imágenes van aparte; binarios fuera', () {
    final img = Uint8List.fromList([137, 80, 78, 71, 0, 1, 2, 255]);
    final zip = ZipProyecto.escribir(fuentes, {'img/logo.png': img});
    final r = MemoryRepo.zip(zip, nombre: 'x');
    expect(r.files.names.toSet(), fuentes.keys.toSet());
    expect(r.files.contents('Prog.cs').codeUnitAt(0), 0xFEFF);
    expect(r.recurso('img/logo.png'), img);
    // Al exportar no se pierde la imagen.
    expect(MemoryRepo.zip(r.zip(), nombre: 'y').recurso('img/logo.png'), img);
    expect(ZipProyecto.reunir({
      'a.txt': (tamano: 1, leer: () => b('a')),
      'raro.xyz': (tamano: 3, leer: () => Uint8List.fromList([0, 1, 255])),
    }).archivos.keys, ['a.txt']);
  });

  test('disco: el BOM se conserva al guardar', () async {
    if (!LocalRepo.supported) return;
    final d = await Directory.systemTemp.createTemp('lenguajes-');
    addTearDown(() => d.delete(recursive: true));
    fuentes.forEach((n, t) => File('${d.path}/$n')
      ..createSync(recursive: true)
      ..writeAsBytesSync(b(t)));
    final r = await LocalRepo.open(d.path);
    expect(r.files.names.toSet(), fuentes.keys.toSet());
    r.files.updateCopy('Prog.cs', '\uFEFFclass Q {}\n', r.original('Prog.cs'));
    await r.save(sinPruebas: true);
    expect(File('${d.path}/Prog.cs').readAsBytesSync(), b('\uFEFFclass Q {}\n'));
  });

  test('referencias y búsqueda en cualquier escritura', () async {
    final r = MemoryRepo(fuentes);
    expect(Referencia.buscar('mira @src/計算.rkt:1', r.files.names).single.ruta, 'src/計算.rkt');
    expect(Referencia.nombrados('исправь Главный.hs', r.files.names).single.ruta, 'src/Главный.hs');
    expect(ProjectIndex.terms('修正计算错误'), contains('计算'));
    expect(ProjectIndex.terms('исправь расчётСкидки'), containsAll(['расчёт', 'скидки']));
    final orden = await ProjectIndex().rank(
        MemoryRepo({'a.js': 'x', 'b.js': '// 计算折扣\n'}).files, '修正折扣',
        stopped: () => false);
    expect(orden.first, 'b.js');
  });

  test('colorea muchos lenguajes', () {
    for (final e in ['hs', 'lua', 'ex', 'jl', 'f90', 'pas', 'clj', 'scala', 'vue',
        'erl', 'nim', 'toml', 'm', 'asm', 'pl', 'vhdl', 'cs', 'kt', 'swift']) {
      expect(lenguajeResaltado(e), isNotNull, reason: e);
    }
  });
}
