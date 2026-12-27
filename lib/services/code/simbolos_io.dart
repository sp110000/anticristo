import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

// Solo el SDK instalado, nunca scripts ni configuración del proyecto.
String? _sdk() {
  if (!(Platform.isLinux || Platform.isMacOS || Platform.isWindows)) return null;
  final exe = Platform.isWindows ? 'dart.exe' : 'dart';
  for (final dir in (Platform.environment['PATH'] ?? '').split(Platform.isWindows ? ';' : ':')) {
    if (!p.isAbsolute(dir)) continue;
    for (final bin in [dir, p.join(dir, 'cache', 'dart-sdk', 'bin')]) {
      try {
        final path = File(p.join(bin, exe)).resolveSymbolicLinksSync();
        if (File(_snapshot(path)).existsSync()) return path;
      } on FileSystemException {
        continue;
      }
    }
  }
  return null;
}

String _snapshot(String dart) => p.join(p.dirname(dart), 'snapshots', 'analysis_server.dart.snapshot');
final _dart = _sdk();
bool admiteSintaxis(String ruta) => ruta.endsWith('.dart') && _dart != null;
const motorSintaxis = 'Dart SDK · archivo aislado';

// El protocolo mide bytes UTF-8, incluidas las tildes. Una lectura puede
// terminar en mitad de una cabecera, de un carácter o de una respuesta.
Stream<Map> mensajesLsp(Stream<List<int>> entrada) async* {
  final bytes = <int>[];
  int? largo;
  await for (final trozo in entrada) {
    bytes.addAll(trozo);
    while (true) {
      if (largo == null) {
        final fin = latin1.decode(bytes.take(8192).toList()).indexOf('\r\n\r\n');
        if (fin < 0) {
          if (bytes.length >= 8192) throw const FormatException('Cabecera LSP');
          break;
        }
        final cabecera = ascii.decode(bytes.sublist(0, fin));
        final m = RegExp(r'^Content-Length:\s*(\d+)', multiLine: true,
            caseSensitive: false).firstMatch(cabecera);
        if (m == null) throw const FormatException('Sin longitud LSP');
        largo = int.parse(m[1]!);
        if (largo > 8 * 1024 * 1024) throw const FormatException('Respuesta LSP demasiado grande');
        bytes.removeRange(0, fin + 4);
      }
      if (bytes.length < largo) break;
      final json = utf8.decode(bytes.sublist(0, largo));
      bytes.removeRange(0, largo);
      largo = null;
      yield jsonDecode(json) as Map;
    }
  }
  if (largo != null || bytes.isNotEmpty) throw const FormatException('Respuesta LSP incompleta');
}

Future<String> sintaxis(String ruta, String texto) async {
  if (!admiteSintaxis(ruta) || texto.length > 500000) throw UnsupportedError(ruta);
  final dir = await Directory.systemTemp.createTemp('intelligence-lsp-');
  Process? proceso;
  try {
    final dart = _dart!;
    final server = await Process.start(dart, [
      _snapshot(dart), '--lsp',
    ], workingDirectory: dir.path, environment: {'DART_SUPPRESS_ANALYTICS': 'true'});
    proceso = server;
    unawaited(server.stderr.drain<void>());
    final archivo = await File.fromUri(dir.uri.resolve('editor.dart')).create();
    final uri = archivo.uri.toString();
    void enviar(Map<String, Object?> datos) {
      final body = utf8.encode(jsonEncode({'jsonrpc': '2.0', ...datos}));
      server.stdin.add(ascii.encode('Content-Length: ${body.length}\r\n\r\n'));
      server.stdin.add(body);
    }

    Future<String> sesion() async {
      enviar({'id': 1, 'method': 'initialize', 'params': {
        'processId': pid, 'rootUri': Uri.file(dir.path).toString(),
        'capabilities': {'textDocument': {'documentSymbol': {'hierarchicalDocumentSymbolSupport': true}}}
      }});
      List? errores, simbolos;
      await for (final m in mensajesLsp(server.stdout)) {
        if (m['method'] != null && m.containsKey('id')) {
          enviar({'id': m['id'], 'error': {'code': -32601, 'message': 'No disponible'}});
          continue;
        }
        if (m['error'] != null) throw FormatException('LSP ${m['id']}: ${m['error']}');
        if (m['id'] == 1) {
          enviar({'method': 'initialized', 'params': {}});
          enviar({'method': 'textDocument/didOpen', 'params': {'textDocument': {
            'uri': uri, 'languageId': 'dart', 'version': 1, 'text': texto
          }}});

        } else if (m['id'] == 2) {
          simbolos = [];
          void agregar(List nodos) {
            for (final n in nodos) {
              simbolos!.add(n);
              if (n['children'] is List) agregar(n['children'] as List);
            }
          }
          agregar((m['result'] as List?) ?? []);
        } else if (m['method'] == 'textDocument/publishDiagnostics' &&
            m['params']['uri'] == uri) {
          if (errores == null) {
            enviar({'id': 2, 'method': 'textDocument/documentSymbol',
              'params': {'textDocument': {'uri': uri}}});
          }
          errores = m['params']['diagnostics'] as List;
        }
        if (errores != null && simbolos != null) {
          return jsonEncode({'items': errores, 'symbols': simbolos});
        }
      }
      throw const FormatException('Servidor LSP detenido');
    }

    return await sesion().timeout(const Duration(seconds: 25));
  } finally {
    if (proceso != null) {
      proceso.kill();
      await proceso.exitCode.timeout(const Duration(seconds: 2), onTimeout: () {
        proceso?.kill(ProcessSignal.sigkill);
        return -1;
      });
    }
    await dir.delete(recursive: true);
  }
}
