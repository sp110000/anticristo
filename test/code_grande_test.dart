import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:vierordt/services/code/browser_project.dart';
import 'package:vierordt/services/code/memory_repo.dart';

void main() {
  test('Code abre más de 1500 fuentes y 8 MB sin leer un binario gigante', () async {
    final datos = Uint8List.fromList(List.filled(6000, 97));
    final repo = await BrowserProject.desdeIndice('grande', [
      for (var i=0;i<1600;i++) ('src/$i.js', datos.length),
      ('modelo.gguf', 9000000000),
    ], (i) async {
      expect(i, lessThan(1600));
      return datos;
    }, (_) async => fail('No requiere elegir grupo'));
    expect(repo!.files.names.length, 1600);
    expect(repo.files.contents('src/1599.js').length, 6000);
  });

  test('Se puede editar la última ruta sin leer el resto y exportar un parche', () async {
    final repo = await BrowserProject.desdeIndice('proyecto', [
      for (var i=0;i<10000;i++) ('src/$i.js', 2),
    ], (i) async {
      expect(i, 9999);
      return Uint8List.fromList([97,10]);
    }, (fuentes) async => [fuentes.keys.last]);
    expect(repo!.files.names.single,'src/9999.js');
    repo.files.updateCopy('src/9999.js','b\n','a\n');
    expect(repo.parche(),contains('src/9999.js'));
  });
}
