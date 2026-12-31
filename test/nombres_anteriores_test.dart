import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:vierordt/services/platform/nombres_anteriores.dart';

void main() {
  late Directory d;
  setUp(() => d = Directory.systemTemp.createTempSync('lili-nombres-'));
  tearDown(() => d.deleteSync(recursive: true));
  File f(String ruta) => File(p.join(d.path, ruta));

  test('la carpeta anterior cambia de nombre con todo dentro, también con dos llamadas a la vez', () async {
    f('VierordtModels/a.gguf')
      ..createSync(recursive: true)
      ..writeAsStringSync('modelo');
    final r = await Future.wait([
      for (var i = 0; i < 2; i++) carpetaPropia(d, 'LILIModelos', 'VierordtModels'),
    ]);
    expect(r.map((x) => p.basename(x.path)), ['LILIModelos', 'LILIModelos']);
    expect(f('LILIModelos/a.gguf').readAsStringSync(), 'modelo');
    expect(Directory(p.join(d.path, 'VierordtModels')).existsSync(), isFalse);
  });

  test('con las dos carpetas, manda la nueva y la otra no se toca', () async {
    f('VierordtDocs/a').createSync(recursive: true);
    f('LILIDocumentos/b').createSync(recursive: true);
    expect(p.basename((await carpetaPropia(d, 'LILIDocumentos', 'VierordtDocs')).path), 'LILIDocumentos');
    expect(f('VierordtDocs/a').existsSync(), isTrue);
  });

  test('sin nada anterior se crea la nueva', () async {
    expect((await carpetaPropia(d, 'x', 'y')).existsSync(), isTrue);
    expect((await baseDeDatos(d, 'lili.db', 'v.db')).existsSync(), isFalse);
  });

  test('la base de datos se lleva lo que aún no se había volcado', () async {
    f('v.db').writeAsStringSync('base');
    f('v.db-wal').writeAsStringSync('último');
    final b = await baseDeDatos(d, 'lili.db', 'v.db');
    expect(b.readAsStringSync(), 'base');
    expect(f('lili.db-wal').readAsStringSync(), 'último');
    expect(d.listSync(), hasLength(2));
  });

  test('un corte a mitad del cambio se termina la siguiente vez', () async {
    f('v.db').writeAsStringSync('base');
    f('lili.db-wal').writeAsStringSync('último');
    expect((await baseDeDatos(d, 'lili.db', 'v.db')).readAsStringSync(), 'base');
    expect(f('lili.db-wal').readAsStringSync(), 'último');
  });

  test('en Linux, los datos pasan al identificador nuevo', () {
    f('com.vierordt.app/shared_preferences.json')
      ..createSync(recursive: true)
      ..writeAsStringSync('{}');
    traerDatosAnteriores({'XDG_DATA_HOME': d.path});
    expect(f('net.historiasclinicas.lili/shared_preferences.json').readAsStringSync(), '{}');
  }, skip: !Platform.isLinux);
}
