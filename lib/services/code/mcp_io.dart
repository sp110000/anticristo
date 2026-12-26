// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/mcp_io.dart
//
// Cliente MCP por entrada y salida estándar (JSON-RPC, un mensaje por línea).
// El servidor corre sin red y ve una copia del proyecto que no puede cambiar.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

import 'aislamiento.dart';
import 'herramientas_proyecto.dart';
import 'mcp.dart';
import 'repository.dart';

class ClienteMcp implements SesionMcp {
  static bool get disponible => Aislamiento.disponible;
  static const _espera = Duration(seconds: 60);

  final String _nombre;
  final Directory _copia;
  final Process _proc;
  final _pendientes = <int, Completer<Map<String, dynamic>>>{};
  int _n = 0;
  String _errores = '';
  ClienteMcp._(this._nombre, this._copia, this._proc);

  @override
  List<HerramientaMcp> herramientas = const [];

  static Future<SesionMcp> abrir(LocalRepo repo, ServidorMcp s) async {
    if (!disponible) throw UnsupportedError('Las herramientas externas requieren Linux con Bubblewrap');
    final palabras = ServidorMcp.palabras(s.orden);
    if (palabras.isEmpty) throw StateError('Falta la orden de ${s.nombre}');
    final carpeta = p.normalize(s.carpeta);
    if (!p.isAbsolute(carpeta) || p.split(carpeta).length < 3 ||
        carpeta == Platform.environment['HOME'] || !Directory(carpeta).existsSync()) {
      throw StateError('Elige la carpeta del servidor, no una carpeta general: $carpeta');
    }
    var montajes = const <String, String>{}, variables = const <String, String>{};
    final propio = p.normalize(p.join(carpeta, palabras.first));
    final String exe;
    if (p.isWithin(carpeta, propio) && File(propio).existsSync()) {
      exe = propio;
    } else {
      final e = HerramientasProyecto(carpeta).entorno(palabras.first == 'python' ? 'python3' : palabras.first);
      if (e == null) throw StateError('No encuentro «${palabras.first}» en este equipo');
      exe = e.exe;
      montajes = e.montajes;
      variables = e.variables;
    }
    final copia = await Directory.systemTemp.createTemp('anticristo-mcp-');
    try {
      for (final n in repo.files.names) {
        final f = File(p.join(copia.path, n));
        await f.create(recursive: true);
        await f.writeAsString(repo.files.contents(n));
      }
      final proc = await Process.start(
          '/usr/bin/prlimit',
          Aislamiento.argumentos(copia.path, [exe, ...palabras.skip(1)],
              limites: const ['--cpu=600', '--nproc=256', '--fsize=67108864'],
              extra: [
                for (final m in montajes.entries) ...['--ro-bind', m.key, m.value],
                '--ro-bind', carpeta, carpeta,
                '--setenv', 'PROYECTO', '/work',
              ])
            // Sus rutas relativas son las de su carpeta, no las del proyecto.
            ..cambiar('--chdir', carpeta),
          includeParentEnvironment: false,
          environment: {...Aislamiento.entorno, ...variables});
      final c = ClienteMcp._(s.nombre, copia, proc);
      c._leer();
      try {
        await c._iniciar();
      } catch (e) {
        await c.cerrar();
        final d = c._errores.trim();
        throw StateError('${s.nombre} no responde como servidor MCP'
            '${d.isEmpty ? '' : ': ${d.length > 300 ? d.substring(d.length - 300) : d}'}');
      }
      return c;
    } catch (_) {
      if (await copia.exists()) await copia.delete(recursive: true);
      rethrow;
    }
  }

  void _leer() {
    const dec = Utf8Decoder(allowMalformed: true);
    var resto = '';
    _proc.stdout.transform(dec).listen((t) {
      resto += t;
      if (resto.length > 8000000) {
        _proc.kill(ProcessSignal.sigkill);
        return;
      }
      final l = resto.split('\n');
      resto = l.removeLast();
      for (final x in l) {
        dynamic j;
        try {
          j = jsonDecode(x);
        } catch (_) {
          continue; // un servidor que escribe avisos en la salida
        }
        if (j is! Map<String, dynamic>) continue;
        if (j['method'] != null) {
          // No se atienden peticiones del servidor: ni archivos ni el modelo.
          if (j['id'] != null) {
            _escribir({'id': j['id'], 'error': {'code': -32601, 'message': 'No disponible'}});
          }
          continue;
        }
        _pendientes.remove(j['id'])?.complete(j);
      }
    });
    _proc.stderr.transform(dec).listen((t) {
      _errores += t;
      if (_errores.length > 4000) _errores = _errores.substring(_errores.length - 4000);
    });
    _proc.stdin.done.catchError((_) {});
    _proc.exitCode.then((_) {
      for (final c in _pendientes.values) {
        c.completeError(StateError('$_nombre se ha cerrado'));
      }
      _pendientes.clear();
    });
  }

  void _escribir(Map<String, dynamic> m) => _proc.stdin.writeln(jsonEncode({'jsonrpc': '2.0', ...m}));

  Future<Map<String, dynamic>> _pedir(String metodo, Map<String, dynamic> params) async {
    final id = ++_n;
    final c = _pendientes[id] = Completer();
    _escribir({'id': id, 'method': metodo, 'params': params});
    final Map<String, dynamic> r;
    try {
      r = await c.future.timeout(_espera);
    } finally {
      _pendientes.remove(id);
    }
    if (r['error'] case final Map e) throw StateError('${e['message']}');
    return (r['result'] as Map?)?.cast<String, dynamic>() ?? const {};
  }

  Future<void> _iniciar() async {
    await _pedir('initialize', {
      'protocolVersion': '2025-06-18',
      'capabilities': const <String, dynamic>{},
      'clientInfo': {'name': 'intelligence-code', 'version': '1'},
    }).timeout(const Duration(seconds: 15));
    _escribir({'method': 'notifications/initialized'});
    final out = <HerramientaMcp>[];
    String? cursor;
    do {
      final r = await _pedir('tools/list', {if (cursor != null) 'cursor': cursor});
      for (final t in (r['tools'] as List? ?? const [])) {
        if (t is Map && t['name'] is String) {
          out.add(HerramientaMcp(_nombre, t['name'], '${t['description'] ?? ''}',
              (t['inputSchema'] as Map?)?.cast<String, dynamic>() ?? const {}));
        }
      }
      cursor = r['nextCursor'] as String?;
    } while (cursor != null && out.length < 100);
    herramientas = out;
  }

  @override
  Future<String> llamar(HerramientaMcp h, Map<String, dynamic> argumentos) async {
    final r = await _pedir('tools/call', {'name': h.nombre, 'arguments': argumentos});
    final t = [
      for (final c in (r['content'] as List? ?? const []))
        if (c is Map) c['type'] == 'text' ? '${c['text']}' : '[${c['type']}]'
    ].join('\n');
    final corto = t.length > 6000 ? '${t.substring(0, 6000)}…' : t;
    return r['isError'] == true ? 'Error: $corto' : corto;
  }

  @override
  Future<void> cerrar() async {
    _proc.kill(ProcessSignal.sigkill);
    await _proc.exitCode;
    if (await _copia.exists()) await _copia.delete(recursive: true);
  }
}

extension on List<String> {
  void cambiar(String opcion, String valor) => this[indexOf(opcion) + 1] = valor;
}
