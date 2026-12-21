// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Servidor local compatible con OpenAI: protecciones de seguridad, rutas y
// contrato OpenAI (parámetros, usage, finish_reason, errores, desconexión,
// límites). La generación usa un backend FALSO: el modelo real no se prueba
// aquí (requiere un GGUF; ver test/llama_cpp_engine_test.dart).

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vierordt/services/chat_template.dart';
import 'package:vierordt/services/generation_coordinator.dart';
import 'package:vierordt/services/server/local_api_server_io.dart';

/// Backend falso: emite [tokens], rellena el uso y registra lo recibido.
class _FakeBackend implements ApiBackend {
  List<String> tokens = ['Hola', ' mundo'];
  bool sinModelo = false;
  bool colgar = false;
  Object? errorTrasPrimero;
  GenerationOptions? ultimas;
  List<TemplateTurn>? ultimosMensajes;
  Completer<void> cancelado = Completer<void>();

  @override
  Future<Stream<String>?> generar(
      List<TemplateTurn> mensajes, GenerationOptions opciones) async {
    ultimas = opciones;
    ultimosMensajes = mensajes;
    if (sinModelo) return null;
    late final StreamController<String> c;
    c = StreamController<String>(onCancel: () {
      if (!cancelado.isCompleted) cancelado.complete();
    });
    () async {
      if (colgar) return; // prefill eterno: solo termina si se cancela
      for (final t in tokens) {
        await Future<void>.delayed(Duration.zero);
        c.add(t);
        if (errorTrasPrimero != null) {
          c.addError(errorTrasPrimero!);
          return;
        }
      }
      opciones.usage
        ?..completionTokens = tokens.length
        ..truncated =
            opciones.maxTokens != null && tokens.length >= opciones.maxTokens!;
      await c.close();
    }();
    return c.stream;
  }
}

void main() {
  late Directory tmp;
  final api = LocalApiServer.instance;
  const puerto = 18765;
  late _FakeBackend fake;

  setUp(() {
    fake = _FakeBackend();
    api.backend = fake;
  });

  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    // El binding de test sustituye HttpClient por uno falso (todo 400): aquí
    // se necesita la conexión real a 127.0.0.1.
    HttpOverrides.global = null;
    tmp = await Directory.systemTemp.createTemp('vierordt_api_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => tmp.path,
    );
    await api.regenerarToken();
    LocalApiServer.latido = const Duration(milliseconds: 50);
    await api.start(puerto: puerto);
  });

  tearDownAll(() async {
    await api.stop();
    await tmp.delete(recursive: true);
  });

  Future<(int, String)> pedirTexto(
    String metodo,
    String ruta, {
    Map<String, String> cabeceras = const {},
    Object? cuerpo,
    String? cuerpoCrudo,
    String host = '127.0.0.1',
    String ip = '127.0.0.1',
  }) async {
    final c = HttpClient();
    try {
      final req = await c.openUrl(metodo, Uri.parse('http://$ip:$puerto$ruta'));
      req.headers.host = host;
      req.headers.port = puerto;
      cabeceras.forEach(req.headers.set);
      if (cuerpoCrudo != null) req.write(cuerpoCrudo);
      if (cuerpo != null) req.write(jsonEncode(cuerpo));
      final res = await req.close();
      return (res.statusCode, await utf8.decodeStream(res));
    } finally {
      c.close();
    }
  }

  Future<(int, Map<String, dynamic>)> pedir(
    String metodo,
    String ruta, {
    Map<String, String> cabeceras = const {},
    Object? cuerpo,
    String? cuerpoCrudo,
    String host = '127.0.0.1',
  }) async {
    final (code, texto) = await pedirTexto(metodo, ruta,
        cabeceras: cabeceras,
        cuerpo: cuerpo,
        cuerpoCrudo: cuerpoCrudo,
        host: host);
    return (code, jsonDecode(texto) as Map<String, dynamic>);
  }

  Map<String, String> auth() => {'authorization': 'Bearer ${api.token}'};

  Future<(int, Map<String, dynamic>)> chat(Map<String, dynamic> cuerpo) =>
      pedir('POST', '/v1/chat/completions', cabeceras: auth(), cuerpo: cuerpo);

  const hola = [
    {'role': 'user', 'content': 'hola'},
  ];

  void esErrorOpenAI(Map<String, dynamic> j) {
    final e = j['error'] as Map<String, dynamic>;
    expect(e.keys, containsAll(['message', 'type', 'param', 'code']));
    expect(e['message'], isA<String>());
  }

  test('escucha solo en el propio equipo', () {
    expect(api.running, isTrue);
    expect(api.baseUrl, 'http://127.0.0.1:$puerto/v1');
  });

  test('sin token → 401', () async {
    final (code, _) = await pedir('GET', '/v1/models');
    expect(code, 401);
  });

  test('desde una página web (Origin) → 403 aunque lleve token', () async {
    final (code, _) = await pedir('GET', '/v1/models', cabeceras: {
      'authorization': 'Bearer ${api.token}',
      'origin': 'https://ejemplo.com',
    });
    expect(code, 403);
  });

  test('Host no local (DNS rebinding) → 403', () async {
    final (code, _) = await pedir('GET', '/v1/models',
        host: 'ataque.example',
        cabeceras: {'authorization': 'Bearer ${api.token}'});
    expect(code, 403);
  });

  test('con token: lista el modelo', () async {
    final (code, j) = await pedir('GET', '/v1/models',
        cabeceras: {'authorization': 'Bearer ${api.token}'});
    expect(code, 200);
    expect(j['data'][0]['id'], 'vierordt');
  });

  test('chat sin mensajes → 400', () async {
    final (code, _) = await pedir('POST', '/v1/chat/completions',
        cabeceras: {'authorization': 'Bearer ${api.token}'},
        cuerpo: {'messages': []});
    expect(code, 400);
  });

  test('ruta desconocida → 404', () async {
    final (code, _) = await pedir('GET', '/v1/nada',
        cabeceras: {'authorization': 'Bearer ${api.token}'});
    expect(code, 404);
  });

  group('contrato OpenAI', () {
    test('JSON inválido → 400 con formato de error OpenAI (antes 500)',
        () async {
      final (code, j) = await pedir('POST', '/v1/chat/completions',
          cabeceras: auth(), cuerpoCrudo: '{"messages": [');
      expect(code, 400);
      esErrorOpenAI(j);
      expect(j['error']['type'], 'invalid_request_error');
    });

    test('cuerpo que no es un objeto → 400', () async {
      final (code, j) = await pedir('POST', '/v1/chat/completions',
          cabeceras: auth(), cuerpoCrudo: '[1,2]');
      expect(code, 400);
      esErrorOpenAI(j);
    });

    test('los errores de seguridad también siguen el formato', () async {
      final (code, j) = await pedir('GET', '/v1/models');
      expect(code, 401);
      esErrorOpenAI(j);
      expect(j['error']['code'], 'invalid_api_key');
    });

    test('respeta temperature, top_p, max_tokens, stop y seed', () async {
      final (code, _) = await chat({
        'messages': hola,
        'temperature': 0,
        'top_p': 0.5,
        'max_tokens': 7,
        'stop': '###',
        'seed': 42,
      });
      expect(code, 200);
      final o = fake.ultimas!;
      expect(o.temperature, 0);
      expect(o.topP, 0.5);
      expect(o.maxTokens, 7);
      expect(o.stop, ['###']);
      expect(o.seed, 42);
    });

    test('max_completion_tokens tiene prioridad y stop admite lista', () async {
      await chat({
        'messages': hola,
        'max_tokens': 100,
        'max_completion_tokens': 5,
        'stop': ['a', 'b'],
      });
      expect(fake.ultimas!.maxTokens, 5);
      expect(fake.ultimas!.stop, ['a', 'b']);
    });

    test('sin parámetros: el motor usa sus valores por defecto (null)',
        () async {
      await chat({'messages': hola});
      final o = fake.ultimas!;
      expect([o.temperature, o.topP, o.maxTokens, o.seed], everyElement(null));
      expect(o.stop, isEmpty);
    });

    for (final (campo, valor) in [
      ('temperature', 3),
      ('temperature', 'alta'),
      ('top_p', 1.5),
      ('max_tokens', 0),
      ('max_tokens', 2.5),
      ('stop', 5),
      ('stop', ['a', 'b', 'c', 'd', 'e']),
      ('seed', 'x'),
    ]) {
      test('$campo=$valor → 400 con param', () async {
        final (code, j) = await chat({'messages': hola, campo: valor});
        expect(code, 400);
        esErrorOpenAI(j);
        expect(j['error']['param'], campo);
      });
    }

    test('respuesta: finish_reason stop y usage', () async {
      final (code, j) = await chat({'messages': hola});
      expect(code, 200);
      expect(j['object'], 'chat.completion');
      expect(j['choices'][0]['message']['content'], 'Hola mundo');
      expect(j['choices'][0]['finish_reason'], 'stop');
      expect(j['usage']['completion_tokens'], 2);
      expect(j['usage'].containsKey('prompt_tokens'), isTrue);
    });

    test('finish_reason length al agotar max_tokens', () async {
      final (_, j) = await chat({'messages': hola, 'max_tokens': 2});
      expect(j['choices'][0]['finish_reason'], 'length');
    });

    test('stream: trozos SSE, finish_reason y [DONE]', () async {
      final (code, texto) = await pedirTexto('POST', '/v1/chat/completions',
          cabeceras: auth(),
          cuerpo: {'messages': hola, 'stream': true, 'max_tokens': 2});
      expect(code, 200);
      final datos = texto
          .split('\n\n')
          .where((l) => l.startsWith('data: '))
          .map((l) => l.substring(6))
          .toList();
      expect(datos.last, '[DONE]');
      final trozos = datos
          .take(datos.length - 1)
          .map((d) => jsonDecode(d) as Map<String, dynamic>)
          .toList();
      expect(trozos.first['choices'][0]['delta']['role'], 'assistant');
      final contenido =
          trozos.map((t) => t['choices'][0]['delta']['content'] ?? '').join();
      expect(contenido, 'Hola mundo');
      expect(trozos.last['choices'][0]['finish_reason'], 'length');
      expect(trozos.last['usage']['completion_tokens'], 2);
    });

    test('sin modelo cargado → 503', () async {
      fake.sinModelo = true;
      final (code, j) = await chat({'messages': hola});
      expect(code, 503);
      esErrorOpenAI(j);
    });

    test('fallo del motor a mitad → cuerpo de error (estado ya enviado)',
        () async {
      fake.errorTrasPrimero = Exception('motor roto');
      final (code, j) = await chat({'messages': hola});
      expect(code, 200);
      esErrorOpenAI(j);
      expect(j['error']['type'], 'server_error');
    });
  });

  group('límites y desconexión', () {
    test('cuerpo mayor que el límite → 413', () async {
      final grande = 'x' * (LocalApiServer.maxCuerpoBytes + 1);
      final (code, j) = await pedir('POST', '/v1/chat/completions',
          cabeceras: auth(), cuerpoCrudo: grande);
      expect(code, 413);
      esErrorOpenAI(j);
    });

    test('segunda generación simultánea → 429 (no aborta la primera)',
        () async {
      fake.colgar = true;
      final c = HttpClient();
      final req = await c.post('127.0.0.1', puerto, '/v1/chat/completions');
      req.headers.set('authorization', 'Bearer ${api.token}');
      req.write(jsonEncode({'messages': hola}));
      final primera = req.close();
      await Future<void>.delayed(const Duration(milliseconds: 200));

      final (code, j) = await chat({'messages': hola});
      expect(code, 429);
      expect(j['error']['type'], 'rate_limit_error');
      expect(fake.cancelado.isCompleted, isFalse);

      c.close(force: true); // el cliente se va → se cancela la primera
      await primera.then((_) {}, onError: (_) {});
      await fake.cancelado.future.timeout(const Duration(seconds: 5));
      // Liberado el hueco, se puede volver a generar.
      fake.colgar = false;
      await Future<void>.delayed(const Duration(milliseconds: 200));
      final (code2, _) = await chat({'messages': hola});
      expect(code2, 200);
    });

    for (final sse in [false, true]) {
      test('cliente desconectado durante el prefill cancela (stream=$sse)',
          () async {
        fake.colgar = true;
        final s = await Socket.connect('127.0.0.1', puerto);
        final cuerpo = jsonEncode({'messages': hola, 'stream': sse});
        s.write('POST /v1/chat/completions HTTP/1.1\r\n'
            'Host: 127.0.0.1:$puerto\r\n'
            'Authorization: Bearer ${api.token}\r\n'
            'Content-Type: application/json\r\n'
            'Content-Length: ${utf8.encode(cuerpo).length}\r\n\r\n'
            '$cuerpo');
        await s.flush();
        await Future<void>.delayed(const Duration(milliseconds: 200));
        expect(fake.cancelado.isCompleted, isFalse);
        s.destroy();
        await fake.cancelado.future.timeout(const Duration(seconds: 5));
      });
    }
  });

  test('escucha también en ::1 si el sistema tiene IPv6', () async {
    if (!api.escuchaIPv6) {
      markTestSkipped('sin IPv6 loopback en este entorno');
      return;
    }
    final (code, _) = await pedirTexto('GET', '/v1/models',
        cabeceras: auth(), host: '[::1]', ip: '[::1]');
    expect(code, 200);
  });
}
