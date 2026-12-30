// Copyright (c) 2026 Santiago Polo Ballesteros. Ver LICENSE.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'aislamiento.dart';
import 'sdk_workspace.dart';
import 'semantica.dart';
import 'simbolos_io.dart' show mensajesLsp;

/// Un proceso efímero para una consulta explícita. No retiene otro servidor
/// junto al modelo ni expone la carpeta original al análisis.
abstract final class LspProyecto {
  static List<UbicacionCode> ubicaciones(Object? resultado, Map<String, String> archivos) {
    final out = <UbicacionCode>{};
    final filas = resultado is List ? resultado : [resultado];
    for (final fila in filas) {
      if (fila is! Map) continue;
      final ruta = fila['uri'] ?? fila['targetUri'];
      final rango = fila['range'] ?? fila['targetSelectionRange'];
      if (ruta is! String || rango is! Map || rango['start'] is! Map) continue;
      final uri = Uri.tryParse(ruta);
      if (uri == null || uri.scheme != 'file' || uri.authority.isNotEmpty ||
          uri.hasQuery || uri.hasFragment || !uri.path.startsWith('/work/')) {
        continue;
      }
      final partes = uri.pathSegments;
      if (partes.length < 2 || partes.first != 'work' ||
          partes.any((p) => p.isEmpty || p == '..' || p == '.' || p.contains('/') || p.contains('\\'))) {
        continue;
      }
      final nombre = partes.skip(1).join('/');
      final fuente = archivos[nombre];
      if (fuente == null) continue;
      final l = rango['start']['line'], c = rango['start']['character'];
      if (l is! int || c is! int) continue;
      final u = (ruta: nombre, linea: l + 1, columna: c + 1);
      if (Semantica.valida(u, fuente)) out.add(u);
      if (out.length == 40) break;
    }
    return out.toList();
  }

  static Future<List<UbicacionCode>> consultar({
    required Directory copia,
    required SdkWorkspace sdk,
    required Map<String, String> archivos,
    required UbicacionCode origen,
    required bool referencias,
    required void Function(Process?) activo,
    required bool Function() cancelado,
  }) async {
    if (cancelado()) throw StateError('Cancelado');
    final proceso = await Process.start('/usr/bin/prlimit',
        Aislamiento.argumentos(copia.path, [sdk.dart, 'language-server'],
          limites: const ['--cpu=35', '--nproc=512', '--fsize=67108864'],
          extra: sdk.mounts(copia.path)),
        includeParentEnvironment: false,
        environment: {...Aislamiento.entorno, ...sdk.environment});
    activo(proceso);
    unawaited(proceso.stderr.drain<void>());
    unawaited(proceso.stdin.done.then<void>((_) {}, onError: (Object _) {}));
    void enviar(Map<String, Object?> m) {
      final cuerpo = utf8.encode(jsonEncode({'jsonrpc': '2.0', ...m}));
      proceso.stdin.add(ascii.encode('Content-Length: ${cuerpo.length}\r\n\r\n'));
      proceso.stdin.add(cuerpo);
    }

    var cerrado = false;
    try {
      if (cancelado()) throw StateError('Cancelado');
      return await sesion(
        mensajes: mensajesLsp(proceso.stdout), enviar: enviar, archivos: archivos,
        origen: origen, referencias: referencias, cancelado: () => cerrado || cancelado(),
      ).timeout(const Duration(seconds: 30));
    } finally {
      cerrado = true;
      activo(null);
      proceso.kill(ProcessSignal.sigkill);
      await proceso.exitCode.timeout(const Duration(seconds: 3), onTimeout: () => -1);
    }
  }

  static Future<List<UbicacionCode>> sesion({
    required Stream<Map> mensajes,
    required void Function(Map<String, Object?>) enviar,
    required Map<String, String> archivos,
    required UbicacionCode origen,
    required bool referencias,
    required bool Function() cancelado,
  }) async {
    final uri = Uri.file('/work/${origen.ruta}').toString();
    enviar({'id': 1, 'method': 'initialize', 'params': {
      'processId': null, 'rootUri': 'file:///work', 'capabilities': <String, dynamic>{},
    }});
    var id = 1;
    void preguntar() {
      enviar({'id': ++id, 'method': referencias ? 'textDocument/references' : 'textDocument/definition',
        'params': {
          'textDocument': {'uri': uri},
          'position': {'line': origen.linea - 1, 'character': origen.columna - 1},
          if (referencias) 'context': {'includeDeclaration': true},
        }});
    }
    await for (final m in mensajes) {
      if (cancelado()) throw StateError('Cancelado');
      if (m['method'] != null) {
        if (m.containsKey('id')) {
          enviar({'id': m['id'], 'error': {'code': -32601, 'message': 'No disponible'}});
        }
        continue;
      }
      if (m['id'] != id) continue;
      final error = m['error'];
      if (error != null) {
        final code = error is Map ? error['code'] : null;
        // ContentModified o ServerCancelled durante la indexación inicial.
        // La copia permanece inmutable y no se vuelve a enviar didOpen.
        // Dart también devuelve FileNotAnalyzed antes de incorporar el
        // archivo al índice. Espera acumulada máxima de 2,48 s en ese caso.
        final transitorio = id < 5 && (code == -32801 || code == -32802);
        final indexando = id < 7 && code == -32007;
        if (id >= 2 && (transitorio || indexando)) {
          await Future<void>.delayed(Duration(milliseconds: 80 << (id - 2)));
          if (cancelado()) throw StateError('Cancelado');
          preguntar();
          continue;
        }
        final detalle = code is int ? ' (LSP $code, solicitud $id)' : '';
        throw StateError('El analizador no resolvió la consulta$detalle.');
      }
      if (m['id'] == 1) {
        enviar({'method': 'initialized', 'params': {}});
        enviar({'method': 'textDocument/didOpen', 'params': {'textDocument': {
          'uri': uri, 'languageId': 'dart', 'version': 1, 'text': archivos[origen.ruta],
        }}});
        preguntar();
      } else {
        return ubicaciones(m['result'], archivos);
      }
    }
    throw StateError(cancelado() ? 'Cancelado' : 'El servidor de Dart terminó sin responder.');
  }
}
