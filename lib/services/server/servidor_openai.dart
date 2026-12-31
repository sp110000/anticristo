// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/server/servidor_openai.dart
//
// El servidor en sí, sin Flutter: lo usan la app (`LocalApiServer`) y la
// terminal (`intelligence-code serve`).
//
// Seguridad (es una puerta de red en el equipo del usuario):
//   - escucha SOLO en 127.0.0.1 (no accesible desde otros equipos);
//   - exige `Authorization: Bearer <token>`;
//   - rechaza peticiones con cabecera `Origin` (vienen de una página web del
//     navegador: sin esto cualquier web podría usar el modelo) y con un `Host`
//     que no sea local (protección frente a «DNS rebinding»);
//   - no envía nada fuera: responde con el modelo local.
//
// Endpoints: GET /v1/models · POST /v1/chat/completions y /v1/responses (con y sin `stream`),
// con `tools`, temperature, top_p, seed, stop y max_tokens. Las herramientas las
// ejecuta el programa conectado, nunca este servidor.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:logging/logging.dart';

import '../chat_template.dart';
import '../generation_coordinator.dart';
import 'api_openai.dart';
import 'api_respuestas.dart';
import 'formatos_api.dart';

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
  /// Respuestas en marcha: el servidor ya no las lleva, y cerrarlo no las corta.
  final _enMarcha = <Socket>{};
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
    for (final s in _enMarcha.toList()) {
      s.destroy();
    }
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

      return await despachar(req);
    } on _MalPedido {
      return _error(res, 400, 'El cuerpo de la petición no es un objeto JSON válido.');
    } catch (e, st) {
      _log.warning('[API] fallo atendiendo ${req.uri}', e, st);
      try {
        await _error(res, 500, '$e');
      } catch (_) {}
    }
  }

  static Future<Map<String, dynamic>> _cuerpo(HttpRequest req) async {
    try {
      if (jsonDecode(await utf8.decodeStream(req)) case final Map<String, dynamic> j) return j;
    } on FormatException {
      // Se contesta igual que si no fuera un objeto.
    }
    throw const _MalPedido();
  }

  /// Atiende una petición ya comprobada. [ficha] solo la da el enlace entre equipos
  /// (`services/enlace`): añade los datos del modelo y `/v1/completions`, que recibe el
  /// texto ya con el formato del modelo.
  Future<void> despachar(HttpRequest req, {Map<String, Object?>? ficha}) async {
    final res = req.response;
    final ruta = req.uri.path.replaceAll(RegExp(r'/+$'), '');
    if (req.method == 'GET' && ruta == '/v1/models') {
      return _json(res, 200, {
        'object': 'list',
        'data': [
          {'id': 'vierordt', 'object': 'model', 'owned_by': 'local',
            if (ficha != null) 'anticristo': ficha},
        ],
      });
    }
    if (req.method == 'POST' && ruta == '/v1/chat/completions') {
      final cuerpo = await _cuerpo(req);
      final mensajes = ApiOpenAi.turnos(cuerpo);
      if (mensajes.isEmpty) return _error(res, 400, 'Faltan mensajes.');
      return _enTurno(res, cuerpo, (m) => formatChat(m.plantilla, mensajes),
          FormatoChat(conUso: (cuerpo['stream_options'] as Map?)?['include_usage'] == true));
    }
    if (req.method == 'POST' && ruta == '/v1/responses') {
      final ApiRespuestas peticion;
      try {
        peticion = ApiRespuestas.leer(await _cuerpo(req));
      } on FormatException catch (e) {
        return _error(res, 400, e.message);
      }
      final mensajes = ApiOpenAi.turnos(peticion.chat);
      if (mensajes.isEmpty) return _error(res, 400, 'Faltan mensajes.');
      return _enTurno(res, peticion.chat, (m) => formatChat(m.plantilla, mensajes), FormatoRespuestas(peticion));
    }
    if (ficha != null && req.method == 'POST' && ruta == '/v1/completions') {
      final cuerpo = await _cuerpo(req);
      final prompt = cuerpo['prompt'];
      if (prompt is! String || prompt.isEmpty) return _error(res, 400, 'Falta el texto.');
      // El texto ya lleva el formato de un modelo: con otro no se entendería.
      if (cuerpo['model'] != ficha['modelo']) {
        return _error(res, 409, 'El PC ha cambiado de modelo. Vuelve a conectarte.');
      }
      return _enTurno(res, cuerpo, (_) => prompt, FormatoChat(crudo: true));
    }
    return _error(res, 404, 'Ruta no encontrada: ${req.method} ${req.uri.path}');
  }

  /// Una generación nueva aborta la anterior, y hay programas que piden dos a la
  /// vez (la respuesta y el título): aquí esperan su turno.
  Future<void> _turno = Future.value();

  Future<void> _enTurno(HttpResponse res, Map<String, dynamic> cuerpo,
      String Function(Motor) prompt, FormatoApi formato) async {
    final anterior = _turno;
    final fin = Completer<void>();
    _turno = fin.future;
    try {
      await anterior;
      await _responder(res, cuerpo, prompt, formato);
    } finally {
      fin.complete();
    }
  }

  Future<void> _responder(HttpResponse res, Map<String, dynamic> cuerpo,
      String Function(Motor) prompt, FormatoApi formato) async {
    final m = await motor();
    if (m.aviso != null) return _error(res, 503, m.aviso!);
    final uso = GenerationUsage();
    final opciones = ApiOpenAi.opciones(cuerpo, uso);
    final stream = m.generar(prompt(m), opciones);

    // También con el formato propio del modelo: un modelo pequeño puede escribir la
    // llamada como texto.
    final lector = LectorLlamadas(ApiOpenAi.herramientas(cuerpo));
    String terminar() {
      final resto = lector.terminar();
      lector.llamadas.addAll(opciones.nativa?.llamadas ?? const []);
      return resto;
    }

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
      _enMarcha.add(red);
      // Cada trozo sale en cuanto está, sin esperar a juntarse con el siguiente.
      red.setOption(SocketOption.tcpNoDelay, true);
      final roto = Completer<void>();
      void seFue([Object? _]) => roto.isCompleted ? null : roto.complete();
      red.listen((_) {}, onDone: seFue, onError: seFue);
      unawaited(red.done.then(seFue, onError: seFue)
          .whenComplete(() => _enMarcha.remove(red)));
      // `flush` no vuelve nunca si la conexión muere mientras espera.
      Future<void> vaciar() => Future.any([red.flush(), roto.future]);
      void enviar(List<String> trozos) => trozos.forEach(red.write);

      enviar(formato.empezar());
      // Leer un prompt largo puede tardar minutos: un comentario cada tanto dice
      // que esto sigue vivo, y no cuenta como parte de la respuesta.
      final latido = Timer.periodic(const Duration(seconds: 10),
          (_) => roto.isCompleted ? null : red.write(': sigo\n\n'));
      try {
        await for (final trozo in stream) {
          final t = lector.leer(trozo);
          if (t.isNotEmpty) enviar(formato.texto(t));
          await vaciar();
          if (roto.isCompleted) break;
        }
        if (roto.isCompleted) return red.destroy();
        final resto = terminar();
        if (resto.isNotEmpty) enviar(formato.texto(resto));
        enviar(formato.acabar(lector, uso));
      } on IOException {
        return red.destroy();
      } catch (e) {
        // Las cabeceras ya se han enviado: el error va dentro del flujo.
        enviar(formato.error('$e'));
      } finally {
        latido.cancel();
      }
      await vaciar();
      await Future.any([red.close(), roto.future]);
      return red.destroy();
    }

    final b = StringBuffer();
    await for (final trozo in stream) {
      b.write(lector.leer(trozo));
    }
    b.write(terminar());
    return _json(res, 200, formato.completa('$b', lector, uso));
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

class _MalPedido implements Exception {
  const _MalPedido();
}
