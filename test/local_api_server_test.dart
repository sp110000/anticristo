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
import 'package:vierordt/services/server/api_openai.dart';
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

  test('un cuerpo que no es un objeto JSON → 400', () async {
    for (final ruta in ['/v1/chat/completions', '/v1/responses']) {
      final (code, r) = await pedir('POST', ruta,
          cabeceras: {'authorization': 'Bearer ${api.token}'}, cuerpo: ['no', 'vale']);
      expect(code, 400);
      expect(r['error']['message'], contains('JSON'));
    }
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

    test('llamadas sin la marca, y lo que solo lo parece', () {
      List<String> lee(String t) {
        // Letra a letra: es como más se puede equivocar.
        final l = LectorLlamadas([leer['function'] as Map]);
        final b = StringBuffer();
        t.split('').forEach((c) => b.write(l.leer(c)));
        b.write(l.terminar());
        return ['$b', for (final x in l.llamadas) '${x.nombre} ${x.argumentos}'];
      }

      const una = '{"name": "leer", "arguments": {"ruta": "a}\\"```.txt"}}';
      const dada = r'leer {"ruta":"a}\"```.txt"}';
      expect(lee('```json\n$una\n```\n'), ['', dada]);
      expect(lee('```json\n{\n  "name": "leer",\n  "arguments": {"ruta": "z"}\n}\n```'), ['', 'leer {"ruta":"z"}']);
      expect(lee('Voy.\n\n$una'), ['Voy.\n\n', dada]);
      expect(lee('```\n$una\n```\n```json\n$una\n```'), ['', dada, dada]);
      for (final t in [
        'Se llama así:\n```json\n$una\n```\ny devuelve el archivo.',
        'Usa $una',
        '```json\n{"name": "borrar", "arguments": {}}\n```',
        '```json\n{"name": "leer", "version": "1.0"}\n```',
        '```json\n{"name": "leer", "arguments": {}, "private": true}\n```',
        '```json\n{"name": "leer", "arguments": {"ruta": ',
        '```js\nconst a = {};\n```\n{\n  b\n}\n``',
      ]) {
        expect(lee(t), [t], reason: t);
      }
      // Un bloque de código normal no espera al final para verse.
      final l = LectorLlamadas([leer['function'] as Map]);
      expect(l.leer('```json\n{"nombre": 1'), '```json\n{"nombre": 1');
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

    group('en el formato propio del modelo', () {
      Map peticion(Map<String, dynamic> c) => jsonDecode(ApiOpenAi.nativa(c)!.peticion) as Map;
      const persona = {'role': 'user', 'content': 'Lee a.txt'};

      test('solo si hay herramientas, su historia o JSON', () {
        expect(ApiOpenAi.nativa({'messages': [persona]}), isNull);
        expect(ApiOpenAi.nativa({'messages': [persona], 'tools': [leer], 'tool_choice': 'none'}), isNull);
        expect(ApiOpenAi.nativa({'messages': [persona], 'tools': [leer]}), isNotNull);
        expect(ApiOpenAi.nativa({
          'messages': [persona, {'role': 'tool', 'tool_call_id': 'a', 'content': 'x'}],
        }), isNotNull);
      });

      test('un solo mensaje de sistema y al principio; los de en medio, de la persona', () {
        final m = peticion({
          'messages': [
            {'role': 'system', 'content': 'A'},
            {'role': 'developer', 'content': [{'type': 'text', 'text': 'B'}]},
            persona,
            {'role': 'system', 'content': 'C'},
          ],
          'tools': [leer],
          'tool_choice': 'required',
        });
        expect([for (final x in m['messages'] as List) (x as Map)['role']], ['system', 'user', 'user']);
        expect(((m['messages'] as List).first as Map)['content'], 'A\n\nB');
        expect(m['tool_choice'], 'required');
        expect(m.containsKey('enable_thinking'), isFalse);
      });

      test('razona si el programa lo pide', () {
        expect(peticion({
          'messages': [persona], 'tools': [leer],
          'chat_template_kwargs': {'enable_thinking': true},
        })['enable_thinking'], isTrue);
      });

      test('el esquema JSON llega como esquema, salvo con herramientas', () {
        final c = {
          'messages': [persona],
          'response_format': {'type': 'json_schema', 'json_schema': {'name': 'x', 'schema': {'type': 'object'}}},
        };
        expect(peticion(c)['json_schema'], {'type': 'object'});
        expect(peticion({...c, 'tools': [leer]}).containsKey('json_schema'), isFalse);
      });

      for (final vez in [false, true]) {
        test('las llamadas que ya leyó el motor salen como tales (flujo: $vez)', () async {
          api.generador = (prompt, o) async* {
            yield 'Miro. ';
            o.nativa!.anotar('{"content":"Miro. ","tool_calls":'
                '[{"name":"leer","arguments":"{\\"ruta\\":\\"a.txt\\"}"}]}');
          };
          final c = {'messages': [persona], 'tools': [leer]};
          final texto = vez ? await flujo(c) : jsonEncode(await chat(c));
          expect(texto, contains('Miro. '));
          expect(texto, contains('"name":"leer"'));
          expect(texto, contains('"finish_reason":"tool_calls"'));
          expect('"name":"leer"'.allMatches(texto).length, 1);
        });
      }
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

    group('/v1/responses (Codex)', () {
      const parche = {'type': 'custom', 'name': 'apply_patch', 'description': 'Parche'};
      final leerR = {'type': 'function', ...leer['function'] as Map};
      Future<(int, Map<String, dynamic>)> pide(Map<String, dynamic> c) => pedir('POST', '/v1/responses',
          cabeceras: {'authorization': 'Bearer ${api.token}'}, cuerpo: c);
      Future<List<Map>> eventos(Map<String, dynamic> c) async {
        final cliente = HttpClient();
        final req = await cliente.postUrl(Uri.parse('http://127.0.0.1:$puerto/v1/responses'));
        req.headers.set('authorization', 'Bearer ${api.token}');
        req.write(jsonEncode({...c, 'stream': true}));
        final t = await utf8.decodeStream(await req.close());
        cliente.close();
        return [
          for (final l in t.split('\n'))
            if (l.startsWith('data: ')) jsonDecode(l.substring(6)) as Map
        ];
      }

      test('una vuelta entera con herramientas', () async {
        trozos = ['ok'];
        final (code, j) = await pide({
          'instructions': 'Eres breve.',
          'input': [
            {'type': 'message', 'role': 'developer', 'content': [{'type': 'input_text', 'text': 'Permisos.'}]},
            {'type': 'message', 'role': 'user', 'content': [{'type': 'input_text', 'text': 'lee a.txt'}]},
            {'type': 'reasoning', 'encrypted_content': 'zzz'},
            {'type': 'message', 'role': 'assistant', 'content': [{'type': 'output_text', 'text': 'Voy.'}]},
            {'type': 'function_call', 'name': 'leer', 'arguments': '{"ruta":"a.txt"}', 'call_id': 'c1'},
            {'type': 'function_call_output', 'call_id': 'c1', 'output': 'hola'},
            {'type': 'custom_tool_call', 'name': 'apply_patch', 'input': '*** Begin', 'call_id': 'c2'},
            {'type': 'custom_tool_call_output', 'call_id': 'c2', 'output': [{'type': 'input_text', 'text': 'hecho'}]},
          ],
          'tools': [leerR, parche, {'type': 'web_search'}],
          'max_output_tokens': 40,
        });
        expect(code, 200, reason: '$j');
        expect(j['status'], 'completed');
        expect(j['output'].single['content'].single['text'], 'ok');
        expect(j['usage'], contains('total_tokens'));
        expect(opciones!.maxTokens, 40);
        for (final t in ['Eres breve.', 'Permisos.', '"name":"leer"', '"name":"apply_patch"', 'Voy.\n<tool_call>',
            '<tool_response>\nhola\n</tool_response>', '{"input":"*** Begin"}', 'hecho']) {
          expect(prompt, contains(t));
        }
        expect(prompt, isNot(contains('zzz')));
        expect(prompt, isNot(contains('web_search')));
      });

      test('en flujo, texto y dos clases de llamada', () async {
        trozos = ['Vo', 'y.', '<tool_call>{"name":"leer","arguments":{"ruta":"z"}}</tool_call>',
          '<tool_call>{"name":"apply_patch","arguments":{"input":"*** X"}}</tool_call>'];
        final e = await eventos({'input': 'x', 'tools': [leerR, parche]});
        expect([for (final x in e) x['sequence_number']], [for (var i = 0; i < e.length; i++) i]);
        expect(e.first['type'], 'response.created');
        expect(e.where((x) => x['type'] == 'response.output_text.delta').map((x) => x['delta']).join(), 'Voy.');
        final hechos = [for (final x in e) if (x['type'] == 'response.output_item.done') x['item'] as Map];
        expect(hechos.map((x) => x['type']), ['message', 'function_call', 'custom_tool_call']);
        expect(jsonDecode(hechos[1]['arguments']), {'ruta': 'z'});
        expect(hechos[2]['input'], '*** X');
        expect(e.last['type'], 'response.completed');
        expect(e.last['response']['output'], hechos);
      });

      test('las agrupadas vuelven con su espacio', () async {
        trozos = ['<tool_call>{"name":"mcp.leer","arguments":{"ruta":"z"}}</tool_call>'];
        final (_, j) = await pide({'input': 'x', 'tools': [
          {'type': 'namespace', 'name': 'mcp', 'tools': [leerR]}
        ]});
        expect((j['output'].single['name'], j['output'].single['namespace']), ('leer', 'mcp'));
      });

      test('sin memoria: previous_response_id se rechaza y se explica', () async {
        final (code, j) = await pide({'input': 'x', 'previous_response_id': 'resp_1'});
        expect(code, 400);
        expect(j['error']['message'], contains('no guarda'));
        expect((await pide({'input': const []})).$1, 400);
      });

      test('un fallo a mitad se cuenta como response.failed', () async {
        api.generador = (p, o) async* {
          yield 'a';
          throw StateError('sin memoria');
        };
        final e = await eventos({'input': 'x'});
        expect(e.last['type'], 'response.failed');
        expect(e.last['response']['error']['message'], contains('sin memoria'));
      });
    });

    test('en flujo, las medidas van al final si se piden', () async {
      trozos = ['a'];
      final t = await flujo({'messages': [{'role': 'user', 'content': 'x'}],
        'stream_options': {'include_usage': true}});
      final l = [for (final x in t.split('\n')) if (x.startsWith('data: {')) jsonDecode(x.substring(6)) as Map];
      expect(l.last['choices'], isEmpty);
      expect(l.last['usage'], contains('completion_tokens'));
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
