// Lo que puede encontrar una persona se llama LILI. Lo de la lista es interno o
// sirve para encontrar los datos de versiones anteriores.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

final _antes = RegExp('vierordt|anticristo|intelligence', caseSensitive: false);
final _interno = RegExp(
    r"package:(vierordt|anticristo)|sp110000[/.]?.*/intelligence|bool\.fromEnvironment\(|"
    r"MethodChannel\('anticristo/|viewType: 'anticristo/vista'|@JS\('|debugName:|"
    r"(carpetaPropia|baseDeDatos)\(|_localStorage\?\.|databaseName: 'vierordt_v2'|"
    r"'com\.vierordt\.app'|'VierordtModels'\]|p\.join\('\.\.', 'anticristo'|LogoIntelligence|logo_intelligence");

void main() {
  test('ningún texto de la app ni de la terminal usa los nombres anteriores', () {
    // Medidos con modelos: el modelo los lee, la persona no (docs/23).
    const medidos = {'lib/services/code/tarea/nucleo.dart', 'lib/services/code/tarea/consulta.dart'};
    final mal = <String>[];
    for (final f in [...Directory('lib').listSync(recursive: true), ...Directory('bin').listSync()]) {
      if (f is! File || !f.path.endsWith('.dart') || f.path.endsWith('.g.dart') || medidos.contains(f.path)) continue;
      final lineas = f.readAsLinesSync();
      for (var i = 0; i < lineas.length; i++) {
        final l = lineas[i];
        if (l.trimLeft().startsWith('//') || _interno.hasMatch(l)) continue;
        for (final m in _antes.allMatches(l)) {
          // Dentro de una cadena; los nombres de clases y variables no se ven.
          final antes = l.substring(0, m.start);
          if ("'".allMatches(antes).length.isOdd || '"'.allMatches(antes).length.isOdd) {
            mal.add('${f.path}:${i + 1}: ${l.trim()}');
          }
        }
      }
    }
    expect(mal, isEmpty);
  });

  test('ni la web, la licencia, la guía o los programas de cada sistema', () {
    final permitido = RegExp(r'sp110000/intelligence|cd intelligence|\(`vierordt`, `anticristo`\)|'
        r'vierordtOcr|intelligence(Symbols|Files)');
    final mal = <String>[];
    for (final f in ['web/index.html', 'web/manifest.json', 'web/coi_sw.js', 'web/flutter_bootstrap.js', 'LICENSE',
        'NOTICE', 'README.md', 'linux/CMakeLists.txt', 'windows/CMakeLists.txt', 'windows/runner/Runner.rc',
        'windows/runner/main.cpp', 'macos/Runner/Configs/AppInfo.xcconfig', 'macos/Runner/Info.plist',
        'ios/Runner/Info.plist']) {
      for (final l in File(f).readAsLinesSync()) {
        if (_antes.hasMatch(l.replaceAll(permitido, ''))) mal.add('$f: ${l.trim()}');
      }
    }
    expect(mal, isEmpty);
  }, skip: Platform.isWindows);
}
