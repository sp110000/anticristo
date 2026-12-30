// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:vierordt/services/code/context_policy.dart';
import 'package:vierordt/services/code/code_agent.dart';
import 'package:vierordt/services/code/mcp.dart';
import 'package:vierordt/services/code/memory_repo.dart';
import 'package:vierordt/services/code/tarea_code.dart';

const servidor = r'''
import json, os, socket, sys
def di(o): print(json.dumps(o), flush=True)
print("aviso suelto", flush=True)
for l in sys.stdin:
    m = json.loads(l); i = m.get("id"); q = m["method"]
    if q == "initialize": di({"jsonrpc":"2.0","id":i,"result":{"protocolVersion":"2025-06-18","capabilities":{"tools":{}},"serverInfo":{"name":"x","version":"1"}}})
    elif q == "tools/list": di({"jsonrpc":"2.0","id":i,"result":{"tools":[{"name":"mirar","description":"Lee un archivo","inputSchema":{"type":"object","properties":{"ruta":{"type":"string"}},"required":["ruta"]}}]}})
    elif q == "tools/call":
        out = []
        out.append(open("/work/" + m["params"]["arguments"]["ruta"]).read())
        for nombre, f in {
            "escribe": lambda: open("/work/nuevo", "w"),
            "casa": lambda: open(os.environ.get("CASA", "/root/.bashrc")),
            "red": lambda: socket.create_connection(("1.1.1.1", 53), 2),
        }.items():
            try: f(); out.append(nombre + " ABIERTO")
            except OSError: out.append(nombre + " cerrado")
        di({"jsonrpc":"2.0","id":i,"result":{"content":[{"type":"text","text":" ".join(out)}]}})
''';

void main() {
  test('valida los argumentos antes de pedir permiso', () {
    const h = HerramientaMcp('repo', 'abrir', 'Leer', {
      'required': ['ruta'], 'additionalProperties': false,
      'properties': {'ruta': {'type': 'string'}, 'linea': {'type': 'integer'}},
    });
    expect(h.validar({}), contains('Falta'));
    expect(h.validar({'ruta': 2}), contains('Tipo'));
    expect(h.validar({'ruta': 'x', 'linea': 1.2}), contains('Tipo'));
    expect(h.validar({'ruta': 'x', 'otra': true}), contains('desconocido'));
    expect(h.validar({'ruta': 'x', 'linea': 1}), isNull);
  });
  test('la orden no pasa por ningún shell', () {
    expect(ServidorMcp.palabras('node "mi servidor.js" --a=\$HOME; rm'),
        ['node', 'mi servidor.js', r'--a=$HOME;', 'rm']);
  });

  group('servidor real', skip: ClienteMcp.disponible ? null : 'requiere Bubblewrap', () {
    late Directory d;
    setUp(() {
      d = Directory.systemTemp.createTempSync('mcp-');
      File('${d.path}/s.py').writeAsStringSync(servidor);
    });
    tearDown(() => d.deleteSync(recursive: true));
    final repo = MemoryRepo({'a.txt': 'contenido-a'});

    test('se conecta, lista y llama, sin red ni archivos de la persona', () async {
      final s = await ClienteMcp.abrir(repo, ServidorMcp('mío', 'python3 s.py', d.path));
      addTearDown(s.cerrar);
      expect(s.herramientas.single.ficha, '- mío/mirar {"ruta": string}: Lee un archivo');
      expect(await s.llamar(s.herramientas.single, {'ruta': 'a.txt'}),
          'contenido-a escribe cerrado casa cerrado red cerrado');
    });

    test('un programa que no es MCP da un error claro', () async {
      File('${d.path}/m.py').writeAsStringSync('raise SystemExit("roto")');
      await expectLater(
          ClienteMcp.abrir(repo, ServidorMcp('mal', 'python3 m.py', d.path)),
          throwsA(predicate((e) => '$e'.contains('no responde'))));
      await expectLater(ClienteMcp.abrir(repo, const ServidorMcp('x', 'python3 a', '/etc')),
          throwsStateError);
    });

    for (final permite in [true, false]) {
      test(permite ? 'el agente la usa con permiso' : 'sin permiso no se llama', () async {
        final s = await ClienteMcp.abrir(repo, ServidorMcp('mio', 'python3 s.py', d.path));
        addTearDown(s.cerrar);
        final leido = <String>[];
        final r = await TareaCode(repo, const ContextPolicy(8192), (sis, x, {maxTokens, temperatura}) async {
          leido.add(x);
          expect(sis, contains('mio/mirar'));
          return leido.length == 1
              ? '{"tool":"mcp","name":"mio/mirar","arguments":{"ruta":"a.txt"}}'
              : 'Listo';
        }, (_) {}, () => false, externas: [s], permiso: (h, a) async => permite)
            .ejecutar('mira', ModoCode.preguntar);
        expect(r.respuesta, 'Listo');
        expect(leido.last, contains(permite ? 'contenido-a' : 'no ha dado permiso'));
      });
    }
  });
}
