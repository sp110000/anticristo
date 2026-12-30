import 'package:test/test.dart';
import 'package:vierordt/services/code/code_agent.dart';

import '../tool/matriz_code.dart';

void main() {
  final casos = matrizCode().toList();
  test('300 casos sintéticos sin identificadores ni objetivos repetidos', () {
    expect(casos.map((c) => c.id).toSet(), hasLength(300));
    expect(casos.map((c) => c.objetivo).toSet(), hasLength(300));
  });

  test('lotes disjuntos, completos y sin selecciones parciales accidentales', () {
    final ids = <String>{};
    for (var i = 1; i <= 10; i++) {
      final lote = seleccionarCasos('all', lote: '$i/10');
      expect(lote, hasLength(30));
      for (final c in lote) {
        expect(ids.add(c.id), isTrue);
      }
    }
    expect(ids, casos.map((c) => c.id).toSet());
    expect(() => seleccionarCasos('web,fallo-0'), throwsArgumentError);
    expect(() => seleccionarCasos('web', lote: '0/10'), throwsArgumentError);
  });

  for (final grupo in familias.keys) {
    test('contratos de copia y juez independiente · $grupo', () async {
      for (final caso in casos.where((c) => c.id.startsWith('$grupo-'))) {
        final f = CodeWorkspace();
        caso.archivos.forEach(f.add);
        expect(caso.acepta(f, 'pendiente'), isFalse, reason: caso.id);
        Future<bool> revisar(String ruta, String antes, String despues) async => ruta != 'README.md';
        if (grupo == 'larga' || grupo == 'refactor') {
          await f.execute({'tool': 'batch', 'edits': caso.acciones}, revisar);
        } else {
          for (final accion in caso.acciones) {
            await f.execute(accion, revisar);
          }
        }
        expect(caso.acepta(f, caso.dato ?? ''), isTrue, reason: caso.id);
        f.create('sobrante.txt', 'efecto lateral');
        expect(caso.acepta(f, caso.dato ?? ''), isFalse, reason: caso.id);
      }
    });
  }
}
