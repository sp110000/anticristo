import 'package:vierordt/services/code/analizadores_io.dart';
import 'package:test/test.dart';
import 'package:vierordt/services/code/lsp_proyecto_io.dart';
import 'package:vierordt/services/code/semantica.dart';
import 'package:vierordt/services/code/memory_repo.dart';
import 'package:vierordt/services/code/terminal_proyecto.dart';

void main() {
  const f = {'lib/á.dart': '🌎 variable\n'};
  test('Python, TS y TSX admiten coordenadas UTF-16, con límites locales', () {
    for (final ext in ['py', 'ts', 'tsx']) {
      final ruta = 'lib/á.$ext';
      final punto = Semantica.posicion('$ruta:1:4');
      expect(punto, isNotNull);
      final resultados = Analizadores.leer(
        '[["$ruta",1,4],["$ruta",1,4],["$ruta",1,2],["otro.$ext",1,1],["$ruta",2,4]]',
        {ruta: '🌎 variable'},
      );
      expect(resultados, [punto]);
    }
    expect(Semantica.posicion('archivo.pyc:1:1'), isNull);
  });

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

  group('sesión del analizador', () {
    late List<Map<String, Object?>> enviados;
    setUp(() => enviados = []);
    Future<List<UbicacionCode>> consultar(List<Map> respuestas) =>
        LspProyecto.sesion(
          mensajes: Stream.fromIterable([{'id': 1, 'result': {}}, ...respuestas]),
          enviar: enviados.add,
          archivos: f,
          origen: (ruta: 'lib/á.dart', linea: 1, columna: 4),
          referencias: true,
          cancelado: () => false,
        );

    test('reintenta solo la consulta e ignora una respuesta atrasada', () async {
      final r = await consultar([
        {'id': 2, 'error': {'code': -32801}},
        {'id': 2, 'result': []},
        {'id': 3, 'result': [{
          'uri': 'file:///work/lib/%C3%A1.dart',
          'range': {'start': {'line': 0, 'character': 3}},
        }]},
      ]);
      expect(r.single.columna, 4);
      expect(enviados.map((m) => m['method']), [
        'initialize', 'initialized', 'textDocument/didOpen',
        'textDocument/references', 'textDocument/references',
      ]);
      expect(enviados.last['params'], enviados[3]['params']);
      expect(enviados.last['id'], 3);
    });

    test('Dart aún no ha indexado el archivo abierto (FileNotAnalyzed)', () async {
      final r = await consultar([
        {'id': 2, 'error': {'code': -32007}},
        {'id': 3, 'result': []},
      ]);
      expect(r, isEmpty);
      expect(enviados.last['id'], 3);
      expect(enviados.last['method'], 'textDocument/references');
    });

    test('limita los reintentos y conserva el error de protocolo', () async {
      await expectLater(consultar([
        for (var i = 2; i <= 5; i++) {'id': i, 'error': {'code': -32802}},
      ]), throwsA(isA<StateError>().having((e) => e.message, 'mensaje', contains('-32802'))));
      expect(enviados.last['id'], 5);
    });

    test('un error de parámetros no se reintenta ni expone texto del proyecto', () async {
      await expectLater(consultar([
        {'id': 2, 'error': {'code': -32602, 'message': 'privado'}},
      ]), throwsA(isA<StateError>().having((e) => e.message, 'mensaje',
          allOf(contains('-32602'), isNot(contains('privado'))))));
      expect(enviados.last['id'], 2);
    });
  });
}
