import 'package:test/test.dart';
import 'package:vierordt/services/code/lsp_proyecto_io.dart';
import 'package:vierordt/services/code/semantica.dart';
import 'package:vierordt/services/code/memory_repo.dart';
import 'package:vierordt/services/code/terminal_proyecto.dart';

void main() {
  const f = {'lib/á.dart': '🌎 variable\n'};
  test('posiciones LSP en UTF-16 y validación de argumentos de la interfaz', () {
    expect(Semantica.posicion('lib/a.dart:0:2'), isNull);
    expect(Semantica.posicion('lib/a.dart:3:-1'), isNull);
    expect(Semantica.posicion('lib/a.dart:2:1'),
        (ruta: 'lib/a.dart', linea: 2, columna: 1));
    expect(Semantica.valida((ruta: 'lib/á.dart', linea: 1, columna: 2), f.values.first), isFalse);
  });

  test('solo se admiten ubicaciones locales existentes y no se duplican', () {
    const valido = 'file:///work/lib/%C3%A1.dart';
    const rango = {'start': {'line': 0, 'character': 3}};
    final resultado = LspProyecto.ubicaciones([
      for (final uri in [valido, 'file:///work/privado.dart', 'file:///tmp/lib/a.dart',
        'file://otro/work/lib/%C3%A1.dart', 'file:///work/lib%2F%C3%A1.dart'])
        {'uri': uri, 'range': rango},
      {'targetUri': valido, 'targetSelectionRange': rango},
      {'uri': valido, 'range': {'start': {'line': 8, 'character': 3}}},
      null,
    ], f);
    expect(resultado, [(ruta: 'lib/á.dart', linea: 1, columna: 4)]);
  });

  test('el modo ZIP informa del límite y ofrece navegación local', () async {
    final r = MemoryRepo({'lib/a.dart': 'int a = 0;'});
    expect(await TerminalProyecto.consultar(r, 'definition lib/a.dart:1:5'), contains('refs'));
    expect(await TerminalProyecto.consultar(r, 'references lib/a.dart:1:0'), contains('Uso:'));
    expect(await TerminalProyecto.consultar(r, 'refs a'), contains('lib/a.dart'));
  });
}
