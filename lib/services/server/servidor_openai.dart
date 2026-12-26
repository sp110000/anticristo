// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/server/servidor_openai.dart
//
// El servidor en sí, sin Flutter: lo usan la app (`LocalApiServer`) y la
// terminal (`anticristo-code serve`).
//
// Seguridad (es una puerta de red en el equipo del usuario):
//   - escucha SOLO en 127.0.0.1 (no accesible desde otros equipos);
//   - exige `Authorization: Bearer <token>`;
//   - rechaza peticiones con cabecera `Origin` (vienen de una página web del
//     navegador: sin esto cualquier web podría usar el modelo) y con un `Host`
//     que no sea local (protección frente a «DNS rebinding»);
//   - no envía nada fuera: responde con el modelo local.
//
// Endpoints: GET /v1/models · POST /v1/chat/completions (con y sin `stream`),
// con `tools`, temperature, top_p, seed, stop y max_tokens. Las herramientas las
// ejecuta el programa conectado, nunca este servidor.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:logging/logging.dart';

import '../chat_template.dart';
import '../generation_coordinator.dart';
import 'api_openai.dart';

/// Con qué responder ahora mismo, o por qué no se puede.
typedef Motor = ({
  String? aviso,
  ChatTemplate plantilla,
  Stream<String> Function(String prompt, GenerationOptions opciones) generar,
});

class ServidorOpenAi {
  final String Function() token;
  final Future<Motor> Function() motor;
  ServidorOpenAi({required this.token, required this.motor});

  static final _log = Logger('LocalApiServer');
  HttpServer? _server;
  int? get puerto => _server?.port;

  Future<void> abrir(int puerto) async {
    _server = await HttpServer.bind(InternetAddress.loopbackIPv4, puerto);
    _server!.listen(_atender, onError: (Object e) {
      _log.warning('[API] error del servidor: $e');
    });
  }

  Future<void> cerrar() async {
    await _server?.close(force: true);
    _server = null;
  }

  // ─────────────────────────────── Peticiones ──────────────────────────────

  Future<void> _atender(HttpRequest req) async {
    final res = req.response;
    try {
      // Una página web del navegador manda `Origin`: se rechaza siempre.
      if (req.headers.value('origin') != null) {
        return _error(res, 403, 'Peticiones desde páginas web no permitidas.');
      }
      final host = (req.headers.host ?? '').toLowerCase();
      if (host != '127.0.0.1' && host != 'localhost') {
        return _error(res, 403, 'Host no permitido.');
      }
      final auth = req.headers.value(HttpHeaders.authorizationHeader) ?? '';
      if (auth != 'Bearer ${token()}') {
        return _error(res, 401, 'Token incorrecto. Cópialo de Ajustes.');
      }

      final ruta = req.uri.path.replaceAll(RegExp(r'/+$'), '');
      if (req.method == 'GET' && ruta == '/v1/models') {
        return _json(res, 200, {
          'object': 'list',
          'data': [
            {'id': 'vierordt', 'object': 'model', 'owned_by': 'local'},
          ],
        });
      }
      if (req.method == 'POST' && ruta == '/v1/chat/completions') {
        final cuerpo = jsonDecode(await utf8.decodeStream(req));
        return _chat(res, cuerpo as Map<String, dynamic>);
      }
      return _error(
          res, 404, 'Ruta no encontrada: ${req.method} ${req.uri.path}');
    } catch (e, st) {
      _log.warning('[API] fallo atendiendo ${req.uri}', e, st);
      try {
        await _error(res, 500, '$e');
      } catch (_) {}
    }
  }

  /// Una generación nueva aborta la anterior, y hay programas que piden dos a la
  /// vez (la respuesta y el título): aquí esperan su turno.
  Future<void> _turno = Future.value();

  Future<void> _chat(HttpResponse res, Map<String, dynamic> cuerpo) async {
    final mensajes = ApiOpenAi.turnos(cuerpo);
    if (mensajes.isEmpty) {
      return _error(res, 400, 'Faltan mensajes.');
    }
    final anterior = _turno;
    final fin = Completer<void>();
    _turno = fin.future;
    try {
      await anterior;
      await _responder(res, cuerpo, mensajes);
    } finally {
      fin.complete();
    }
  }

  Future<void> _responder(HttpResponse res, Map<String, dynamic> cuerpo,
      List<TemplateTurn> mensajes) async {
    final m = await motor();
    if (m.aviso != null) return _error(res, 503, m.aviso!);
    final uso = GenerationUsage();
    final stream = m.generar(
        formatChat(m.plantilla, mensajes), ApiOpenAi.opciones(cuerpo, uso));

    final lector = LectorLlamadas(ApiOpenAi.herramientas(cuerpo));
    final id = 'chatcmpl-${DateTime.now().microsecondsSinceEpoch}';
    final creado = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    List<Map<String, dynamic>> llamadas() => [
          for (final (i, l) in lector.llamadas.indexed)
            {
              'index': i,
              'id': 'call_${id.substring(9)}_$i',
              'type': 'function',
              'function': {'name': l.nombre, 'arguments': l.argumentos},
            }
        ];
    String motivo() => lector.llamadas.isNotEmpty ? 'tool_calls'
        : uso.truncated ? 'length' : 'stop';

    if (cuerpo['stream'] == true) {
      res.statusCode = 200;
      res.headers
        ..contentType = ContentType('text', 'event-stream', charset: 'utf-8')
        ..set(HttpHeaders.cacheControlHeader, 'no-cache');
      // El servidor de Dart calla si la otra parte se va. Con la conexión en la
      // mano se nota, y salir del bucle detiene la generación.
      res
        ..persistentConnection = false
        ..headers.chunkedTransferEncoding = false;
      final red = await res.detachSocket();
      final roto = Completer<void>();
      void seFue([Object? _]) => roto.isCompleted ? null : roto.complete();
      red.listen((_) {}, onDone: seFue, onError: seFue);
      unawaited(red.done.then(seFue, onError: seFue));
      // `flush` no vuelve nunca si la conexión muere mientras espera.
      Future<void> vaciar() => Future.any([red.flush(), roto.future]);
      void enviar(Map<String, dynamic> delta, {String? fin}) {
        red.write('data: ${jsonEncode({
              'id': id,
              'object': 'chat.completion.chunk',
              'created': creado,
              'model': 'vierordt',
              'choices': [
                {'index': 0, 'delta': delta, 'finish_reason': fin},
              ],
            })}\n\n');
      }

      enviar({'role': 'assistant'});
      try {
        await for (final trozo in stream) {
          final t = lector.leer(trozo);
          if (t.isNotEmpty) enviar({'content': t});
          await vaciar();
          if (roto.isCompleted) break;
        }
        if (roto.isCompleted) return red.destroy();
        final resto = lector.terminar();
        if (resto.isNotEmpty) enviar({'content': resto});
        if (lector.llamadas.isNotEmpty) enviar({'tool_calls': llamadas()});
        enviar({}, fin: motivo());
        red.write('data: [DONE]\n\n');
      } on IOException {
        return red.destroy();
      } catch (e) {
        // Las cabeceras ya se han enviado: el error va dentro del flujo.
        red.write('data: ${jsonEncode({'error': {'message': '$e', 'type': 'vierordt_error'}})}\n\n');
      }
      await vaciar();
      await Future.any([red.close(), roto.future]);
      return red.destroy();
    }

    final b = StringBuffer();
    await for (final trozo in stream) {
      b.write(lector.leer(trozo));
    }
    b.write(lector.terminar());
    final conLlamadas = lector.llamadas.isNotEmpty;
    return _json(res, 200, {
      'id': id,
      'object': 'chat.completion',
      'created': creado,
      'model': 'vierordt',
      'choices': [
        {
          'index': 0,
          'message': {
            'role': 'assistant',
            'content': conLlamadas && b.toString().trim().isEmpty ? null : b.toString(),
            if (conLlamadas)
              'tool_calls': [for (final l in llamadas()) l..remove('index')],
          },
          'finish_reason': motivo(),
        },
      ],
    });
  }

  Future<void> _json(HttpResponse res, int code, Object cuerpo) async {
    res.statusCode = code;
    res.headers.contentType = ContentType.json;
    res.write(jsonEncode(cuerpo));
    await res.close();
  }

  Future<void> _error(HttpResponse res, int code, String msg) =>
      _json(res, code, {
        'error': {'message': msg, 'type': 'vierordt_error', 'code': code},
      });
}
