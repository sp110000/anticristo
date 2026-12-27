import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:vierordt/services/code/simbolos_io.dart';

void main() {
  test('LSP lee bytes fragmentados, mensajes juntos y caracteres UTF-8', () async {
    final body = utf8.encode('{"nombre":"año"}');
    final msg = [...ascii.encode('Content-Length: ${body.length}\r\n\r\n'), ...body];
    final salida = await mensajesLsp(Stream.fromIterable([
      ...msg.map((b) => [b]), [...msg, ...msg],
    ])).toList();
    expect(salida.map((m) => m['nombre']), ['año', 'año', 'año']);
  });
  test('LSP rechaza mensajes truncados', () async {
    await expectLater(mensajesLsp(Stream.value(utf8.encode('Content-Length: 9\r\n\r\n{}'))),
        emitsError(isFormatException));
  });
  test('El SDK encuentra clases y errores sin guardar el archivo', () async {
    expect(admiteSintaxis('ejemplo.dart'), isTrue);
    final datos = jsonDecode(await sintaxis('ejemplo.dart',
        'class Prueba { int sumar() => "texto"; }')) as Map;
    expect((datos['symbols'] as List).map((s) => s['name']), contains('Prueba'));
    expect(datos['items'], isNotEmpty);
  }, skip: !Platform.isLinux || !Platform.environment.containsKey('CI'),
     timeout: const Timeout(Duration(seconds: 40)));
}
