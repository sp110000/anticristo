// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/server/local_api_server_io.dart
//
// Servidor LOCAL compatible con la API de OpenAI (escritorio), para usar el
// modelo cargado en Vierordt desde VS Code (Continue, Cline…) u otras
// herramientas. Desactivado por defecto; se activa en Ajustes.
//
// Seguridad (es una puerta de red en el equipo del usuario):
//   - escucha SOLO en loopback: 127.0.0.1 y, si el sistema tiene IPv6, ::1
//     (no accesible desde otros equipos);
//   - exige `Authorization: Bearer <token>`; el token se genera al azar y se
//     muestra en Ajustes;
//   - rechaza peticiones con cabecera `Origin` (vienen de una página web del
//     navegador: sin esto cualquier web podría usar el modelo) y con un `Host`
//     que no sea local (protección frente a «DNS rebinding»);
//   - limita el cuerpo ([maxCuerpoBytes]) y las generaciones simultáneas
//     ([maxGeneraciones]; el motor serializa por contexto y una segunda
//     petición abortaría la primera);
//   - no envía nada fuera: responde con el modelo local.
//
// Endpoints: GET /v1/models · POST /v1/chat/completions (con y sin `stream`).
// Compatibilidad con OpenAI (Fase 0): respeta `temperature`, `top_p`,
// `max_tokens` (o `max_completion_tokens`), `stop` y `seed`; devuelve
// `finish_reason` real (`stop`/`length`) y `usage`; errores con el formato
// `{error: {message, type, param, code}}`; cancela la generación si el cliente
// se desconecta. Limitación: `usage.prompt_tokens` es `null` porque la ABI de
// `vierordt_llm` no expone el recuento de tokens del prompt.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:logging/logging.dart';

import '../catalog/catalog_persistence.dart';
import '../chat_template.dart';
import '../generation_coordinator.dart';
import '../model_manager.dart';

/// Lo que la API necesita del motor. Por defecto, el modelo cargado en
/// [ModelManager]; los tests lo sustituyen por uno falso.
abstract class ApiBackend {
  /// Devuelve el flujo de texto, o `null` si no hay modelo cargado.
  /// Cancelar la suscripción debe detener la generación.
  Future<Stream<String>?> generar(
      List<TemplateTurn> mensajes, GenerationOptions opciones);
}

class _ModelManagerBackend implements ApiBackend {
  @override
  Future<Stream<String>?> generar(
      List<TemplateTurn> mensajes, GenerationOptions opciones) async {
    final manager = ModelManager.instance;
    final ctx = await manager.getContext(ModelId.general);
    if (ctx == null) return null;
    final prompt = formatChat(manager.activeTemplate, mensajes);
    return manager.generateStream(
        contextId: ctx, prompt: prompt, options: opciones);
  }
}

/// Error de petición con formato OpenAI.
class _ApiError implements Exception {
  final int status;
  final String message;
  final String type;
  final String? param;
  final String? code;
  _ApiError(this.status, this.message,
      {this.type = 'invalid_request_error', this.param, this.code});
}

class LocalApiServer {
  LocalApiServer._();
  static final LocalApiServer instance = LocalApiServer._();
  static final _log = Logger('LocalApiServer');

  static const int puertoPorDefecto = 8765;
  static const _kActivo = 'api_local_activa';
  static const _kToken = 'api_local_token';

  /// Tamaño máximo del cuerpo de una petición (4 MiB: de sobra para un
  /// historial de chat; evita agotar la memoria con un cuerpo enorme).
  static const int maxCuerpoBytes = 4 * 1024 * 1024;

  /// Generaciones simultáneas. El modelo cargado es uno y el coordinador
  /// ABORTA la generación en curso si llega otra al mismo contexto: una
  /// segunda petición recibe 429 en vez de cortar la primera.
  static const int maxGeneraciones = 1;

  /// Máximo de secuencias de parada (el mismo que OpenAI).
  static const int maxStops = 4;

  final List<HttpServer> _servers = [];
  String _token = '';
  String? ultimoError;
  int _enCurso = 0;

  @visibleForTesting
  ApiBackend backend = _ModelManagerBackend();

  /// Solo en escritorio nativo.
  bool get supported =>
      Platform.isLinux || Platform.isWindows || Platform.isMacOS;
  bool get running => _servers.isNotEmpty;
  int get port => running ? _servers.first.port : puertoPorDefecto;
  String get token => _token;
  String get baseUrl => 'http://127.0.0.1:$port/v1';

  /// ¿Escucha también en ::1 (IPv6)?
  bool get escuchaIPv6 =>
      _servers.any((s) => s.address.type == InternetAddressType.IPv6);

  /// Lee el ajuste guardado y arranca si estaba activo.
  Future<void> init() async {
    if (!supported) return;
    _token = await readCatalogFile(_kToken) ?? '';
    if (_token.isEmpty) await regenerarToken();
    if (await readCatalogFile(_kActivo) == '1') await start();
  }

  Future<void> regenerarToken() async {
    final r = Random.secure();
    _token =
        'vierordt-${List.generate(24, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join()}';
    await writeCatalogFile(_kToken, _token);
  }

  Future<void> setEnabled(bool activo) async {
    await writeCatalogFile(_kActivo, activo ? '1' : '0');
    if (activo) {
      await start();
    } else {
      await stop();
    }
  }

  Future<void> start({int? puerto}) async {
    if (running || !supported) return;
    final p = puerto ?? puertoPorDefecto;
    try {
      final v4 = await HttpServer.bind(InternetAddress.loopbackIPv4, p);
      _servers.add(v4);
      ultimoError = null;
    } catch (e) {
      ultimoError = 'No se pudo abrir el puerto $p: $e';
      _log.warning('[API] $ultimoError');
      return;
    }
    // IPv6 es opcional: si el sistema no lo tiene (o el puerto está ocupado
    // en ::1), se sigue solo con IPv4.
    try {
      _servers.add(
          await HttpServer.bind(InternetAddress.loopbackIPv6, p, v6Only: true));
    } catch (e) {
      _log.info('[API] sin IPv6 loopback (::1): $e');
    }
    for (final s in _servers) {
      s.listen(_atender, onError: (Object e) {
        _log.warning('[API] error del servidor: $e');
      });
    }
    _log.info('[API] escuchando en $baseUrl'
        '${escuchaIPv6 ? ' y http://[::1]:$p/v1' : ''}');
  }

  Future<void> stop() async {
    for (final s in _servers) {
      await s.close(force: true);
    }
    _servers.clear();
  }

  // ─────────────────────────────── Peticiones ──────────────────────────────

  /// `Host` local: 127.0.0.1, localhost o ::1 (con o sin corchetes).
  static bool _hostLocal(String host) {
    final h = host.toLowerCase();
    return h == '127.0.0.1' || h == 'localhost' || h == '::1' || h == '[::1]';
  }

  Future<void> _atender(HttpRequest req) async {
    final res = req.response;
    try {
      // Una página web del navegador manda `Origin`: se rechaza siempre.
      if (req.headers.value('origin') != null) {
        throw _ApiError(403, 'Peticiones desde páginas web no permitidas.',
            code: 'origin_not_allowed');
      }
      if (!_hostLocal(req.headers.host ?? '')) {
        throw _ApiError(403, 'Host no permitido.', code: 'host_not_allowed');
      }
      final auth = req.headers.value(HttpHeaders.authorizationHeader) ?? '';
      if (auth != 'Bearer $_token') {
        throw _ApiError(401, 'Token incorrecto. Cópialo de Ajustes.',
            code: 'invalid_api_key');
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
        final cuerpo = await _leerJson(req);
        return await _chat(req, res, cuerpo);
      }
      throw _ApiError(404, 'Ruta no encontrada: ${req.method} ${req.uri.path}',
          code: 'unknown_url');
    } on _ApiError catch (e) {
      await _enviarError(res, e);
    } catch (e, st) {
      _log.warning('[API] fallo atendiendo ${req.uri}', e, st);
      await _enviarError(res, _ApiError(500, '$e', type: 'server_error'));
    }
  }

  /// Lee el cuerpo con tope de tamaño y lo decodifica como objeto JSON.
  ///
  /// Si se pasa del tope, descarta el resto (sin guardarlo) para que el
  /// cliente reciba el 413 en vez de una conexión cortada; a partir de 16
  /// veces el tope deja de leer y corta.
  Future<Map<String, dynamic>> _leerJson(HttpRequest req) async {
    final demasiado = _ApiError(
        413, 'Cuerpo demasiado grande (máx. $maxCuerpoBytes bytes).',
        code: 'payload_too_large');
    final bytes = BytesBuilder(copy: false);
    var leidos = 0;
    await for (final trozo in req) {
      leidos += trozo.length;
      if (leidos > 16 * maxCuerpoBytes) throw demasiado;
      if (leidos <= maxCuerpoBytes) bytes.add(trozo);
    }
    if (leidos > maxCuerpoBytes) throw demasiado;
    Object? json;
    try {
      json = jsonDecode(utf8.decode(bytes.takeBytes()));
    } on FormatException catch (e) {
      throw _ApiError(400, 'JSON inválido: ${e.message}', code: 'invalid_json');
    }
    if (json is! Map<String, dynamic>) {
      throw _ApiError(400, 'El cuerpo debe ser un objeto JSON.',
          code: 'invalid_json');
    }
    return json;
  }

  /// Texto de un mensaje: cadena o lista de partes `{type:text, text}`.
  static String _texto(Object? content) {
    if (content is String) return content;
    if (content is List) {
      return content
          .whereType<Map>()
          .where((p) => p['type'] == 'text')
          .map((p) => '${p['text'] ?? ''}')
          .join('\n');
    }
    return '';
  }

  /// Valida y traduce los parámetros de muestreo de OpenAI.
  @visibleForTesting
  static GenerationOptions opcionesDe(Map<String, dynamic> c,
      {GenerationUsage? usage}) {
    double? num01(String k, double max) {
      final v = c[k];
      if (v == null) return null;
      if (v is! num || v < 0 || v > max) {
        throw _ApiError(400, '`$k` debe ser un número entre 0 y $max.',
            param: k, code: 'invalid_value');
      }
      return v.toDouble();
    }

    int? entero(String k, {int min = 1}) {
      final v = c[k];
      if (v == null) return null;
      if (v is! int || v < min) {
        throw _ApiError(400, '`$k` debe ser un entero ≥ $min.',
            param: k, code: 'invalid_value');
      }
      return v;
    }

    final stopRaw = c['stop'];
    final stop = <String>[];
    if (stopRaw is String) {
      stop.add(stopRaw);
    } else if (stopRaw is List && stopRaw.every((e) => e is String)) {
      stop.addAll(stopRaw.cast<String>());
    } else if (stopRaw != null) {
      throw _ApiError(400, '`stop` debe ser una cadena o una lista de cadenas.',
          param: 'stop', code: 'invalid_value');
    }
    stop.removeWhere((s) => s.isEmpty);
    if (stop.length > maxStops) {
      throw _ApiError(400, '`stop` admite como máximo $maxStops secuencias.',
          param: 'stop', code: 'invalid_value');
    }
    final seed = c['seed'];
    if (seed != null && seed is! int) {
      throw _ApiError(400, '`seed` debe ser un entero.',
          param: 'seed', code: 'invalid_value');
    }
    return GenerationOptions(
      temperature: num01('temperature', 2),
      topP: num01('top_p', 1),
      maxTokens: entero('max_completion_tokens') ?? entero('max_tokens'),
      // llama.cpp toma la semilla como uint32.
      seed: seed == null ? null : (seed as int) & 0xFFFFFFFF,
      stop: stop,
      usage: usage,
    );
  }

  Future<void> _chat(
      HttpRequest req, HttpResponse res, Map<String, dynamic> cuerpo) async {
    final mensajesRaw = cuerpo['messages'];
    if (mensajesRaw != null && mensajesRaw is! List) {
      throw _ApiError(400, '`messages` debe ser una lista.',
          param: 'messages', code: 'invalid_value');
    }
    final mensajes = (mensajesRaw as List? ?? const [])
        .whereType<Map>()
        .map((m) => TemplateTurn(
              switch (m['role']) {
                'system' || 'developer' => 'system',
                'assistant' => 'assistant',
                _ => 'user',
              },
              _texto(m['content']),
            ))
        .where((t) => t.content.trim().isNotEmpty)
        .toList();
    if (mensajes.isEmpty) {
      throw _ApiError(400, 'Faltan mensajes.', param: 'messages');
    }
    final usage = GenerationUsage();
    final opciones = opcionesDe(cuerpo, usage: usage);

    if (_enCurso >= maxGeneraciones) {
      throw _ApiError(
          429, 'Ya hay una generación en curso; reintenta cuando termine.',
          type: 'rate_limit_error', code: 'concurrency_limit');
    }
    _enCurso++;
    try {
      final stream = await backend.generar(mensajes, opciones);
      if (stream == null) {
        throw _ApiError(503, 'No hay ningún modelo cargado en Anticristo.',
            type: 'server_error', code: 'model_not_loaded');
      }
      await _servir(req, res, stream, usage, cuerpo['stream'] == true);
    } finally {
      _enCurso--;
    }
  }

  /// Intervalo del latido que permite detectar que el cliente se fue.
  ///
  /// dart:io no avisa de que el cliente cerró la conexión mientras no se le
  /// escribe nada (comprobado: `HttpResponse.done` no se completa), y durante
  /// el prefill no hay tokens. Por eso se escribe un latido inocuo: un espacio
  /// en JSON (se admite antes del valor) o un comentario `:` en SSE.
  @visibleForTesting
  static Duration latido = const Duration(seconds: 2);

  /// Consume [stream] y responde. Si el cliente cierra la conexión, cancela
  /// la suscripción, lo que detiene la generación en el motor.
  ///
  /// Las cabeceras (200) se envían al empezar, para poder escribir el latido.
  /// Consecuencia: un fallo del motor A MITAD de la generación llega como
  /// cuerpo `{error: …}` con estado 200 (en SSE, como evento `error`). Los
  /// errores previos (validación, sin modelo, concurrencia) sí llevan su código.
  Future<void> _servir(HttpRequest req, HttpResponse res, Stream<String> stream,
      GenerationUsage usage, bool sse) async {
    final id = 'chatcmpl-${DateTime.now().microsecondsSinceEpoch}';
    final creado = DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final fin = Completer<void>();
    final texto = StringBuffer();
    var desconectado = false;
    Object? error;
    StreamSubscription<String>? sub;
    Timer? pulso;

    void cancelar([Object? motivo]) {
      if (desconectado || fin.isCompleted) return;
      desconectado = true;
      _log.info('[API] cliente desconectado; se cancela la generación');
      pulso?.cancel();
      unawaited(sub?.cancel());
      fin.complete();
    }

    void escribir(String s) {
      if (desconectado) return;
      try {
        res.write(s);
      } catch (e) {
        cancelar(e);
      }
    }

    Map<String, dynamic> trozo(Map<String, dynamic> delta, String? motivoFin,
            {Map<String, dynamic>? uso}) =>
        {
          'id': id,
          'object': 'chat.completion.chunk',
          'created': creado,
          'model': 'vierordt',
          'choices': [
            {'index': 0, 'delta': delta, 'finish_reason': motivoFin},
          ],
          if (uso != null) 'usage': uso,
        };

    res.statusCode = 200;
    res.headers.contentType = sse
        ? ContentType('text', 'event-stream', charset: 'utf-8')
        : ContentType.json;
    res.headers.set(HttpHeaders.cacheControlHeader, 'no-cache');
    res.bufferOutput = false;
    // `done` se completa (con o sin error) si el socket se cierra antes de
    // que terminemos; tras `fin`, `cancelar` no hace nada.
    res.done.then((_) => cancelar(), onError: cancelar);
    if (sse) {
      escribir('data: ${jsonEncode(trozo({'role': 'assistant'}, null))}\n\n');
    }
    pulso = Timer.periodic(latido, (_) => escribir(sse ? ': latido\n\n' : ' '));

    sub = stream.listen(
      (t) {
        texto.write(t);
        if (sse) {
          escribir('data: ${jsonEncode(trozo({'content': t}, null))}\n\n');
        }
      },
      onError: (Object e) {
        error = e;
        unawaited(sub?.cancel());
        if (!fin.isCompleted) fin.complete();
      },
      onDone: () {
        if (!fin.isCompleted) fin.complete();
      },
    );
    await fin.future;
    pulso.cancel();
    if (desconectado) return;

    final motivo = usage.truncated ? 'length' : 'stop';
    final uso = <String, dynamic>{
      'prompt_tokens': null,
      'completion_tokens': usage.completionTokens,
      'total_tokens': null,
    };
    final errorJson = {
      'error': {
        'message': '$error',
        'type': 'server_error',
        'param': null,
        'code': null,
      },
    };
    if (sse) {
      escribir(error != null
          ? 'data: ${jsonEncode(errorJson)}\n\n'
          : 'data: ${jsonEncode(trozo({}, motivo, uso: uso))}\n\n');
      escribir('data: [DONE]\n\n');
    } else {
      escribir(jsonEncode(error != null
          ? errorJson
          : {
              'id': id,
              'object': 'chat.completion',
              'created': creado,
              'model': 'vierordt',
              'choices': [
                {
                  'index': 0,
                  'message': {
                    'role': 'assistant',
                    'content': texto.toString(),
                  },
                  'finish_reason': motivo,
                },
              ],
              'usage': uso,
            }));
    }
    try {
      await res.close();
    } catch (_) {}
  }

  Future<void> _json(HttpResponse res, int code, Object cuerpo) async {
    res.statusCode = code;
    res.headers.contentType = ContentType.json;
    res.write(jsonEncode(cuerpo));
    await res.close();
  }

  Future<void> _enviarError(HttpResponse res, _ApiError e) async {
    try {
      await _json(res, e.status, {
        'error': {
          'message': e.message,
          'type': e.type,
          'param': e.param,
          'code': e.code,
        },
      });
    } catch (_) {}
  }
}
