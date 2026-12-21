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
//   - escucha SOLO en 127.0.0.1 (no accesible desde otros equipos);
//   - exige `Authorization: Bearer <token>`; el token se genera al azar y se
//     muestra en Ajustes;
//   - rechaza peticiones con cabecera `Origin` (vienen de una página web del
//     navegador: sin esto cualquier web podría usar el modelo) y con un `Host`
//     que no sea local (protección frente a «DNS rebinding»);
//   - no envía nada fuera: responde con el modelo local.
//
// Endpoints: GET /v1/models · POST /v1/chat/completions (con y sin `stream`).
// Los parámetros de muestreo de la petición (temperature, max_tokens…) se
// ignoran: se usan los del motor de Vierordt.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:logging/logging.dart';

import '../catalog/catalog_persistence.dart';
import '../chat_template.dart';
import '../model_manager.dart';

class LocalApiServer {
  LocalApiServer._();
  static final LocalApiServer instance = LocalApiServer._();
  static final _log = Logger('LocalApiServer');

  static const int puertoPorDefecto = 8765;
  static const _kActivo = 'api_local_activa';
  static const _kToken = 'api_local_token';

  HttpServer? _server;
  String _token = '';
  String? ultimoError;

  /// Solo en escritorio nativo.
  bool get supported =>
      Platform.isLinux || Platform.isWindows || Platform.isMacOS;
  bool get running => _server != null;
  int get port => _server?.port ?? puertoPorDefecto;
  String get token => _token;
  String get baseUrl => 'http://127.0.0.1:$port/v1';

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
    if (_server != null || !supported) return;
    try {
      _server = await HttpServer.bind(
          InternetAddress.loopbackIPv4, puerto ?? puertoPorDefecto);
      ultimoError = null;
      _server!.listen(_atender, onError: (Object e) {
        _log.warning('[API] error del servidor: $e');
      });
      _log.info('[API] escuchando en $baseUrl');
    } catch (e) {
      ultimoError =
          'No se pudo abrir el puerto ${puerto ?? puertoPorDefecto}: $e';
      _log.warning('[API] $ultimoError');
      _server = null;
    }
  }

  Future<void> stop() async {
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
      if (auth != 'Bearer $_token') {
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

  Future<void> _chat(HttpResponse res, Map<String, dynamic> cuerpo) async {
    final mensajes = (cuerpo['messages'] as List? ?? const [])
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
      return _error(res, 400, 'Faltan mensajes.');
    }

    final manager = ModelManager.instance;
    final ctx = await manager.getContext(ModelId.general);
    if (ctx == null) {
      return _error(res, 503, 'No hay ningún modelo cargado en Anticristo.');
    }
    final prompt = formatChat(manager.activeTemplate, mensajes);
    final stream = manager.generateStream(contextId: ctx, prompt: prompt);

    final id = 'chatcmpl-${DateTime.now().microsecondsSinceEpoch}';
    final creado = DateTime.now().millisecondsSinceEpoch ~/ 1000;

    if (cuerpo['stream'] == true) {
      res.statusCode = 200;
      res.headers
        ..contentType = ContentType('text', 'event-stream', charset: 'utf-8')
        ..set(HttpHeaders.cacheControlHeader, 'no-cache');
      res.bufferOutput = false;
      void enviar(Map<String, dynamic> delta, {String? fin}) {
        res.write('data: ${jsonEncode({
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
      await for (final trozo in stream) {
        enviar({'content': trozo});
      }
      enviar({}, fin: 'stop');
      res.write('data: [DONE]\n\n');
      await res.close();
      return;
    }

    final b = StringBuffer();
    await for (final trozo in stream) {
      b.write(trozo);
    }
    return _json(res, 200, {
      'id': id,
      'object': 'chat.completion',
      'created': creado,
      'model': 'vierordt',
      'choices': [
        {
          'index': 0,
          'message': {'role': 'assistant', 'content': b.toString()},
          'finish_reason': 'stop',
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
