// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Servidor local compatible con OpenAI: protecciones de seguridad y rutas.
// La generación con un modelo real no se prueba aquí (requiere un GGUF).

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vierordt/services/generation_coordinator.dart';
import 'package:vierordt/services/server/local_api_server.dart';

void main() {
  late Directory tmp;
  final api = LocalApiServer.instance;
  const puerto = 18765;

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
    await api.start(puerto: puerto);
  });

  tearDownAll(() async {
    await api.stop();
    await tmp.delete(recursive: true);
  });

  Future<(int, Map<String, dynamic>)> pedir(
    String metodo,
    String ruta, {
    Map<String, String> cabeceras = const {},
    Object? cuerpo,
    String host = '127.0.0.1',
  }) async {
    final c = HttpClient();
    try {
      final req =
          await c.openUrl(metodo, Uri.parse('http://127.0.0.1:$puerto$ruta'));
      req.headers.host = host;
      req.headers.port = puerto;
      cabeceras.forEach(req.headers.set);
      if (cuerpo != null) req.write(jsonEncode(cuerpo));
      final res = await req.close();
      final texto = await utf8.decodeStream(res);
      return (res.statusCode, jsonDecode(texto) as Map<String, dynamic>);
    } finally {
      c.close();
    }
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

  group('chat con un modelo de mentira', () {
    late List<String> trozos;
    String prompt = '';
    GenerationOptions? opciones;
    setUp(() => api.generador = (p, o) {
          prompt = p;
          opciones = o;
          return Stream.fromIterable(trozos);
        });
    tearDown(() => api.generador = null);

    const leer = {
      'type': 'function',
      'function': {
        'name': 'leer',
        'description': 'Lee un archivo',
        'parameters': {
          'type': 'object',
          'properties': {'ruta': {'type': 'string'}, 'lineas': {'type': 'integer'}},
        },
      },
    };
    Future<Map<String, dynamic>> chat(Map<String, dynamic> c) async {
      final (code, j) = await pedir('POST', '/v1/chat/completions',
          cabeceras: {'authorization': 'Bearer ${api.token}'}, cuerpo: c);
      expect(code, 200, reason: '$j');
      return j['choices'][0] as Map<String, dynamic>;
    }

    test('respeta los parámetros de la petición', () async {
      trozos = ['ho', 'la'];
      final r = await chat({
        'messages': [{'role': 'user', 'content': 'x'}],
        'temperature': 0, 'top_p': .5, 'seed': 7, 'max_tokens': 12, 'stop': ['FIN'],
      });
      expect(r['message']['content'], 'hola');
      expect(r['finish_reason'], 'stop');
      expect([opciones!.temperature, opciones!.topP, opciones!.seed, opciones!.maxTokens, opciones!.stop],
          [0, .5, 7, 12, ['FIN']]);
    });

    test('el modelo pide una herramienta y recibe su resultado', () async {
      trozos = ['Voy.\n<tool', '_call>\n{"name": "leer", "argu', 'ments": {"ruta": "a.txt"}}\n</tool_call>'];
      final r = await chat({
        'messages': [{'role': 'user', 'content': 'lee a.txt'}], 'tools': [leer],
      });
      expect(prompt, contains('"name":"leer"'));
      expect(r['finish_reason'], 'tool_calls');
      expect(r['message']['content'], 'Voy.\n');
      final l = r['message']['tool_calls'][0] as Map;
      expect(l['function']['name'], 'leer');
      // Sin tope pedido no se corta un archivo largo, y el resultado de la
      // herramienta no se lo inventa el modelo.
      expect(opciones!.maxTokens, greaterThan(4096));
      expect(opciones!.stop, ['<tool_response>']);
      expect(jsonDecode(l['function']['arguments'] as String), {'ruta': 'a.txt'});

      trozos = ['Pone hola.'];
      await chat({
        'messages': [
          {'role': 'user', 'content': 'lee a.txt'},
          {'role': 'assistant', 'content': null, 'tool_calls': [l]},
          {'role': 'tool', 'tool_call_id': l['id'], 'content': 'hola'},
        ],
        'tools': [leer],
      });
      expect(prompt, contains('<tool_call>\n{"name":"leer","arguments":{"ruta":"a.txt"}}\n</tool_call>'));
      expect(prompt, contains('<tool_response>\nhola\n</tool_response>'));
    });

    test('formato de Qwen3.5, con los tipos del esquema', () async {
      trozos = ['<tool_call>\n<function=leer>\n<parameter=ruta>\n12\n</parameter>\n'
          '<parameter=lineas>\n30\n</parameter>\n</function>\n</tool_call>'];
      final r = await chat({'messages': [{'role': 'user', 'content': 'x'}], 'tools': [leer]});
      expect(jsonDecode(r['message']['tool_calls'][0]['function']['arguments'] as String),
          {'ruta': '12', 'lineas': 30});
    });

    test('una llamada a algo que no se ofreció se enseña como texto', () async {
      trozos = ['<tool_call>{"name": "borrar", "arguments": {}}</tool_call>'];
      final r = await chat({'messages': [{'role': 'user', 'content': 'x'}], 'tools': [leer]});
      expect(r['finish_reason'], 'stop');
      expect(r['message']['content'], contains('borrar'));
      expect(r['message']['tool_calls'], isNull);
    });

    Future<String> flujo(Map<String, dynamic> c) async {
      final cliente = HttpClient();
      final req = await cliente.postUrl(Uri.parse('http://127.0.0.1:$puerto/v1/chat/completions'));
      req.headers.set('authorization', 'Bearer ${api.token}');
      req.write(jsonEncode({...c, 'stream': true}));
      final t = await utf8.decodeStream(await req.close());
      cliente.close();
      return t;
    }

    test('en flujo: el texto llega por partes y la llamada, entera', () async {
      trozos = ['á <', ' b', '<tool_call>{"name": "leer", "arguments": {"ruta": "z"}}</tool_', 'call>'];
      final t = await flujo({'messages': [{'role': 'user', 'content': 'x'}], 'tools': [leer]});
      final d = [
        for (final l in t.split('\n'))
          if (l.startsWith('data: {')) jsonDecode(l.substring(6))['choices'][0] as Map
      ];
      expect(d.map((x) => x['delta']['content'] ?? '').join(), 'á < b');
      expect(d.expand((x) => x['delta']['tool_calls'] as List? ?? const []).single['function']['name'], 'leer');
      expect(d.last['finish_reason'], 'tool_calls');
      expect(t.trim(), endsWith('data: [DONE]'));
    });

    test('dos peticiones a la vez no se cortan: la segunda espera', () async {
      var activas = 0, maximo = 0;
      api.generador = (p, o) async* {
        maximo = ++activas > maximo ? activas : maximo;
        for (var i = 0; i < 3; i++) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
          yield '$i';
        }
        activas--;
      };
      final m = {'messages': [{'role': 'user', 'content': 'x'}]};
      final r = await Future.wait([chat(m), chat(m)]);
      expect(r.map((x) => x['message']['content']), ['012', '012']);
      expect(maximo, 1);
    });

    // Varias veces: la conexión puede morir en cualquier punto de la escritura.
    for (var vez = 0; vez < 12; vez++) {
    test('si el programa se va, se deja de generar ($vez)', () async {
      var dados = 0;
      final parado = Completer<void>();
      api.generador = (p, o) async* {
        try {
          for (; dados < 5000; dados++) {
            await Future<void>.delayed(const Duration(milliseconds: 2));
            yield 'palabra ';
          }
        } finally {
          parado.complete();
        }
      };
      final s = await Socket.connect('127.0.0.1', puerto);
      final c = jsonEncode({'messages': [{'role': 'user', 'content': 'x'}], 'stream': true});
      s.write('POST /v1/chat/completions HTTP/1.1\r\nHost: 127.0.0.1:$puerto\r\n'
          'Authorization: Bearer ${api.token}\r\nContent-Length: ${c.length}\r\n\r\n$c');
      await s.flush();
      await s.first;
      s.destroy();
      await parado.future.timeout(const Duration(seconds: 6));
      expect(dados, lessThan(5000));
    });
    }
  });
}
