// El enlace entre equipos, de verdad y en este equipo: certificado, emparejamiento,
// permisos y generación por TLS. `dart test test/enlace_test.dart`
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:vierordt/services/chat_template.dart';
import 'package:vierordt/services/code/js_local.dart';
import 'package:vierordt/services/enlace/pruebas_code.dart';
import 'package:vierordt/services/enlace/certificado.dart';
import 'package:vierordt/services/enlace/cliente_enlace.dart';
import 'package:vierordt/services/enlace/emparejamiento.dart';
import 'package:vierordt/services/enlace/enlace.dart';
import 'package:vierordt/services/enlace/motor_con_remotos.dart';
import 'package:vierordt/services/enlace/servidor_enlace.dart';
import 'package:vierordt/services/generation_coordinator.dart';
import 'package:vierordt/services/token_bus.dart';

class _SinMotor implements InferenceEngine {
  @override
  TokenBusStats get tokenBusStats => TokenBusStats();
  @override
  dynamic noSuchMethod(Invocation i) => throw StateError('no se debe usar el motor local');
}

bool _hayOpenssl() {
  try {
    return Process.runSync('openssl', ['version']).exitCode == 0;
  } on ProcessException {
    return false;
  }
}

void main() {
  late Directory dir;
  late ServidorEnlace pc;
  late String donde;
  late Stream<String> Function(String, GenerationOptions) generar;
  GenerationOptions? pedido;
  String? texto;
  var modelo = 'Qwen de prueba';

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('enlace');
    modelo = 'Qwen de prueba';
    pedido = null;
    generar = (p, o) async* {
      texto = p;
      pedido = o;
      yield 'Hola, ';
      yield 'mundo';
      o.usage!.completionTokens = 5;
    };
    pc = ServidorEnlace(
      carpeta: dir,
      motor: () async => (aviso: null, plantilla: ChatTemplate.qwen3, generar: generar),
      ficha: () => {'modelo': modelo, 'plantilla': 'qwen3', 'ventana': 32768},
    );
    await pc.abrir(puerto: 0, en: InternetAddress.loopbackIPv4);
    donde = '127.0.0.1:${pc.puerto}';
  });
  tearDown(() async {
    await pc.cerrar();
    dir.deleteSync(recursive: true);
  });

  Future<DestinoRemoto> emparejar() => ClienteEnlace.emparejar(
      direccion: donde, codigo: pc.emparejador.abrir(), nombre: 'Mi móvil');
  Matcher falla(String m) => throwsA(isA<EnlaceException>().having((e) => e.mensaje, 'mensaje', contains(m)));

  test('de fábrica está apagado', () {
    expect(enlaceHabilitado, const bool.hasEnvironment('ANTICRISTO_ENLACE'));
  });

  final proyecto = {
    'src/suma.js': 'module.exports = (a,b) => a + b;',
    'test/suma.test.js': "const s = require('../src/suma'); require('assert').strictEqual(s(2,3),5);",
  };

  test('Code: límites de formato y rutas antes del envío', () {
    expect(PruebasCode.leer(jsonEncode(proyecto)), proyecto);
    for (final archivo in ['.env', '../a.js', 'config.yaml', '/raiz.js']) {
      expect(() => PruebasCode.preparar({...proyecto, archivo: 'dato'}), throwsFormatException);
    }
    expect(() => PruebasCode.preparar({'a.js': 'x'}), throwsFormatException);
    expect(() => PruebasCode.preparar({...proyecto, 'largo.js': 'ñ' * 600000}), throwsFormatException);
    expect(() => PruebasCode.leer('{"test.test.js":3}'), throwsFormatException);
  });

  test('Code: emparejar no concede ejecución y los servidores externos quedan fuera', () async {
    final d = await emparejar();
    await expectLater(ClienteEnlace(d).probar(proyecto), falla('Autoriza'));
    final externo = DestinoRemoto(nombre: 'Otro', url: d.url, token: d.token);
    await expectLater(ClienteEnlace(externo).probar(proyecto), falla('emparejado'));
    final id = pc.equipos.todos.single.id;
    pc.permitirPrueba(id, true);
    expect(pc.autorizado(id), isTrue);
    await pc.retirar(id);
    expect(pc.autorizado(id), isFalse);
    await expectLater(ClienteEnlace(d).probar(proyecto), falla('permiso'));
  });

  test('Code: una autorización, un teléfono, una ejecución QuickJS por TLS', () async {
    final uno = ClienteEnlace(await emparejar());
    final id = pc.equipos.todos.single.id;
    final dos = ClienteEnlace(await emparejar());
    pc.permitirPrueba(id, true);
    await expectLater(dos.probar(proyecto), falla('Autoriza'));
    final bien = await uno.probar(proyecto);
    expect(bien.passed, isTrue, reason: bien.output);
    expect(bien.output, contains('QuickJS'));
    expect(pc.autorizado(id), isFalse);
    await expectLater(uno.probar(proyecto), falla('Autoriza'));
    pc.permitirPrueba(id, true);
    final mal = await uno.probar({...proyecto, 'src/suma.js': 'module.exports = (a,b) => a - b;'});
    expect(mal.passed, isFalse);
    expect(mal.output, contains('expected 5'));
    pc.permitirPrueba(id, true);
    await pc.cerrar();
    expect(pc.autorizado(id), isFalse);
  }, skip: !JsLocal.disponible);

  test('certificado: lo aceptan TLS y OpenSSL, y no se repite', () async {
    final a = crearCertificado(), b = crearCertificado();
    expect(a.cadena, isNot(b.cadena));
    final f = File('${dir.path}/c.pem')..writeAsStringSync(a.cadena);
    final k = File('${dir.path}/k.pem')..writeAsStringSync(a.clave);
    final r = await Process.run('openssl', ['verify', '-check_ss_sig', '-CAfile', f.path, f.path]);
    expect('${r.stdout}${r.stderr}', contains('OK'));
    final q = await Process.run('openssl', ['ec', '-in', k.path, '-check', '-noout']);
    expect('${q.stdout}${q.stderr}', contains('valid'));
    final x = await Process.run('openssl', ['x509', '-in', f.path, '-noout', '-pubkey']);
    final y = await Process.run('openssl', ['ec', '-in', k.path, '-pubout']);
    expect(x.stdout, y.stdout);
  }, skip: _hayOpenssl() ? false : 'sin openssl');

  test('emparejar, preguntar y generar', () async {
    final d = await emparejar();
    expect(d.huella, pc.huella);
    expect(d.dispositivo, pc.equipos.todos.single.id.substring(0, 6));
    expect(pc.equipos.todos.single.nombre, 'Mi móvil');
    // La clave no queda escrita en el PC.
    expect(File('${dir.path}/equipos.json').readAsStringSync(), isNot(contains(d.token)));

    final m = MotorConRemotos(_SinMotor());
    final f = await m.registrar(d);
    expect((f.modelo, f.plantilla, f.ventana), ('Qwen de prueba', ChatTemplate.qwen3, 32768));
    final id = (await m.loadContext(d.locator, nCtx: 1, nThreads: 1, useMlock: false))!;
    final uso = GenerationUsage();
    final trozos = <String>[];
    final r = await m.complete(id, '<|im_start|>user\nhola', onToken: trozos.add,
        options: GenerationOptions(maxTokens: 9, temperature: 0, seed: 7,
            repeatPenalty: 1.1, stop: ['FIN'], usage: uso));
    expect(r, 'Hola, mundo');
    expect(trozos, ['Hola, ', 'mundo']);
    expect(uso.completionTokens, 5);
    expect(uso.truncated, false);
    expect(texto, '<|im_start|>user\nhola', reason: 'el texto llega tal cual, sin otro formato encima');
    expect((pedido!.maxTokens, pedido!.temperature, pedido!.seed, pedido!.repeatPenalty), (9, 0, 7, 1.1));
    expect(pedido!.stop, contains('FIN'));
  });

  test('el permiso sobrevive a un reinicio y se puede retirar', () async {
    final d = await emparejar();
    final puerto = pc.puerto!;
    await pc.cerrar();
    pc = ServidorEnlace(carpeta: dir, ficha: pc.ficha,
        motor: () async => (aviso: null, plantilla: ChatTemplate.qwen3, generar: generar));
    await pc.abrir(puerto: puerto, en: InternetAddress.loopbackIPv4);
    expect((await ClienteEnlace(d).ficha()).modelo, 'Qwen de prueba');
    await pc.retirar(pc.equipos.todos.single.id);
    await expectLater(ClienteEnlace(d).ficha(), falla('no tiene permiso'));
  });

  test('sin código, con uno malo o usado dos veces no se entra', () async {
    Future<DestinoRemoto> con(String c) =>
        ClienteEnlace.emparejar(direccion: donde, codigo: c, nombre: 'x');
    await expectLater(con('AAAA-AAAA-AAAA'), falla('incorrecto o caducado'));
    final bueno = pc.emparejador.abrir();
    await con(bueno.toLowerCase().replaceAll('-', ' '));
    await expectLater(con(bueno), falla('incorrecto o caducado'));
    final otro = pc.emparejador.abrir();
    for (var i = 0; i < 5; i++) {
      await expectLater(con('AAAA-AAAA-AAAA'), falla('incorrecto'));
    }
    await expectLater(con(otro), falla('incorrecto'), reason: 'cinco fallos lo anulan');
    expect(pc.equipos.todos, hasLength(1));
  });

  test('el código caduca a los cinco minutos', () {
    var ahora = DateTime(2030);
    final e = Emparejador(() => ahora);
    final c = e.abrir(), n = azarHex(32);
    ahora = ahora.add(const Duration(minutes: 4, seconds: 59));
    expect(e.abierto, true);
    ahora = ahora.add(const Duration(seconds: 1));
    expect(e.comprobar(n, 'h', pruebaDe(c, 'telefono', n, 'h')), null);
  });

  /// Alguien en medio: descifra con su certificado y reenvía al PC de verdad.
  Future<SecureServerSocket> intruso() async {
    final c = crearCertificado();
    final s = await SecureServerSocket.bind(InternetAddress.loopbackIPv4, 0,
        SecurityContext()
          ..useCertificateChainBytes(utf8.encode(c.cadena))
          ..usePrivateKeyBytes(utf8.encode(c.clave)));
    s.listen((x) async {
      final y = await SecureSocket.connect('127.0.0.1', pc.puerto!, onBadCertificate: (_) => true);
      unawaited(x.cast<List<int>>().pipe(y).catchError((_) {}));
      unawaited(y.cast<List<int>>().pipe(x).catchError((_) {}));
    }, onError: (_) {});
    addTearDown(s.close);
    return s;
  }

  test('alguien en medio no puede emparejarse ni leer después', () async {
    final s = await intruso();
    final codigo = pc.emparejador.abrir();
    await expectLater(ClienteEnlace.emparejar(direccion: '127.0.0.1:${s.port}', codigo: codigo, nombre: 'x'),
        falla('incorrecto o caducado'));
    expect(pc.equipos.todos, isEmpty);
    // Ya emparejado: el certificado del intruso no es el guardado, y la clave no sale.
    final d = await ClienteEnlace.emparejar(direccion: donde, codigo: codigo, nombre: 'x');
    final desviado = DestinoRemoto(nombre: 'PC', url: Uri.parse('https://127.0.0.1:${s.port}'),
        token: d.token, huella: d.huella);
    await expectLater(ClienteEnlace(desviado).ficha(), falla('ha cambiado de certificado'));
  });

  test('un PC falso que acepta cualquier código tampoco cuela', () async {
    final c = crearCertificado();
    final s = await HttpServer.bindSecure(InternetAddress.loopbackIPv4, 0, SecurityContext()
      ..useCertificateChainBytes(utf8.encode(c.cadena))
      ..usePrivateKeyBytes(utf8.encode(c.clave)));
    addTearDown(() => s.close(force: true));
    s.listen((r) async {
      await r.drain<void>();
      r.response.write(jsonEncode({'clave': 'x', 'prueba': 'y'}));
      await r.response.close();
    });
    await expectLater(ClienteEnlace.emparejar(direccion: '127.0.0.1:${s.port}', codigo: 'AAAA', nombre: 'x'),
        falla('no es tu PC'));
  });

  test('no contesta a páginas web, dominios, claves malas ni peticiones enormes', () async {
    final d = await emparejar();
    Future<int> pedir({String ruta = '/v1/models', Map<String, String> cab = const {}, String? token}) async {
      final c = HttpClient()..badCertificateCallback = (_, __, ___) => true;
      final r = await c.getUrl(Uri.parse('https://$donde$ruta'));
      r.headers.set('authorization', 'Bearer ${token ?? d.token}');
      cab.forEach(r.headers.set);
      final s = (await r.close()).statusCode;
      c.close(force: true);
      return s;
    }

    expect(await pedir(), 200);
    expect(await pedir(token: 'otra'), 401);
    expect(await pedir(token: ''), 401);
    expect(await pedir(cab: {'origin': 'https://malo.example'}), 403);
    expect(await pedir(cab: {'host': 'malo.example'}), 403);
    expect(await pedir(ruta: '/otra'), 404);
    final c = HttpClient()..badCertificateCallback = (_, __, ___) => true;
    final r = await c.postUrl(Uri.parse('https://$donde/v1/completions'));
    r.headers.set('authorization', 'Bearer ${d.token}');
    r.contentLength = 9 << 20;
    unawaited(r.done.then((_) {}, onError: (_) {}));
    r.add([1]);
    await r.flush();
    final s = await Socket.connect('127.0.0.1', pc.puerto!);
    s.write('GET / HTTP/1.1\r\n\r\n'); // sin cifrar
    expect(utf8.decode(await s.expand((x) => x).toList().catchError((_) => <int>[]), allowMalformed: true),
        isNot(contains('HTTP/1.1 200')));
    c.close(force: true);
    s.destroy();
    expect(await pedir(), 200, reason: 'sigue en pie');
  });

  test('solo direcciones de casa', () {
    bool casa(String d) => esDeCasa(InternetAddress(d));
    for (final d in ['127.0.0.1', '10.1.2.3', '192.168.1.5', '172.16.0.1', '172.31.9.9',
        '169.254.1.1', '100.64.0.1', '::1', 'fe80::1', 'fd12::1', '::ffff:192.168.1.5']) {
      expect(casa(d), true, reason: d);
    }
    for (final d in ['8.8.8.8', '172.32.0.1', '172.15.0.1', '192.169.1.1', '100.128.0.1',
        '100.63.0.1', '2001:4860::1', '::ffff:8.8.8.8', '0.0.0.0', '::']) {
      expect(casa(d), false, reason: d);
    }
  });

  test('un destino exige https y clave', () {
    DestinoRemoto d(String u, [String t = 'k']) => DestinoRemoto(nombre: 'n', url: Uri.parse(u), token: t);
    d('https://ia.example.com/api/');
    d('http://127.0.0.1:8080');
    for (final u in ['http://192.168.1.2', 'https://', 'ftp://x', 'https://u:p@x', 'https://x?a=1', 'x']) {
      expect(() => d(u), throwsFormatException, reason: u);
    }
    expect(() => d('https://x', ''), throwsFormatException);
    expect(() => d('https://x', 'a\nb'), throwsFormatException);
    final j = DestinoRemoto.fromJson(jsonDecode(jsonEncode(DestinoRemoto(nombre: 'n', url: Uri.parse('https://x/b/'),
        token: 't', plantilla: ChatTemplate.gemma, ventana: 9))) as Map);
    expect((j.nombre, '${j.url}', j.token, j.huella, j.plantilla, j.ventana),
        ('n', 'https://x/b/', 't', null, ChatTemplate.gemma, 9));
    expect('${j.ruta('/v1/models')}', 'https://x/b/v1/models');
  });

  test('detener corta también en el PC', () async {
    final parado = Completer<void>();
    generar = (p, o) async* {
      try {
        for (var i = 0; ; i++) {
          yield '$i ';
          await Future<void>.delayed(const Duration(milliseconds: 5));
        }
      } finally {
        parado.complete();
      }
    };
    final d = await emparejar();
    final m = MotorConRemotos(_SinMotor());
    await m.registrar(d);
    final id = (await m.loadContext(d.locator, nCtx: 1, nThreads: 1, useMlock: false))!;
    var n = 0;
    final r = m.complete(id, 'x', onToken: (_) {
      if (++n == 5) m.stop(id);
    });
    expect(await r.timeout(const Duration(seconds: 5)), startsWith('0 1 2 '));
    await parado.future.timeout(const Duration(seconds: 5));
  });

  test('una respuesta a medias es un error, no un texto corto', () async {
    final d = await emparejar();
    generar = (p, o) async* {
      yield 'medio archivo';
      await Future<void>.delayed(const Duration(milliseconds: 100));
      await pc.cerrar();
      yield 'x';
    };
    final m = MotorConRemotos(_SinMotor());
    await m.registrar(d);
    final id = (await m.loadContext(d.locator, nCtx: 1, nThreads: 1, useMlock: false))!;
    await expectLater(m.complete(id, 'x').timeout(const Duration(seconds: 5)), falla('Se cortó la conexión'));
    await expectLater(m.complete(id, 'x'), falla('No hay conexión con PC'));
  });

  test('un fallo del modelo llega con su explicación', () async {
    final d = await emparejar();
    generar = (p, o) => Stream.error(StateError('sin memoria'));
    final m = MotorConRemotos(_SinMotor());
    await m.registrar(d);
    final id = (await m.loadContext(d.locator, nCtx: 1, nThreads: 1, useMlock: false))!;
    await expectLater(m.complete(id, 'x'), falla('sin memoria'));
  });

  test('si el PC cambia de modelo, se dice y se puede volver a conectar', () async {
    final d = await emparejar();
    final m = MotorConRemotos(_SinMotor());
    await m.registrar(d);
    var id = (await m.loadContext(d.locator, nCtx: 1, nThreads: 1, useMlock: false))!;
    modelo = 'Gemma';
    await expectLater(m.complete(id, 'x'), falla('ha cambiado de modelo'));
    await m.releaseContext(id);
    id = (await m.loadContext(d.locator, nCtx: 1, nThreads: 1, useMlock: false))!;
    expect(await m.complete(id, 'x'), 'Hola, mundo');
  });

  test('servidor propio: habla con llama-server y no sigue redirecciones', () async {
    final s = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => s.close(force: true));
    final claves = <String?>[];
    s.listen((r) async {
      final cuerpo = await utf8.decodeStream(r);
      claves.add(r.headers.value('authorization'));
      final w = r.response;
      if (r.uri.path == '/v1/models') {
        w.write('{"object":"list","data":[{"id":"mi.gguf","object":"model"}]}');
      } else if (r.uri.path == '/props') {
        w.write(jsonEncode({'chat_template': '<|im_start|>', 'bos_token': '<s>', 'eos_token': '</s>',
            'default_generation_settings': {'n_ctx': 8192}}));
      } else if (r.uri.path == '/v1/completions') {
        expect((jsonDecode(cuerpo) as Map)['model'], 'mi.gguf');
        w.write('data: {"choices":[{"text":"Pa","finish_reason":null}]}\n\n'
            'data: {"choices":[{"text":"rís","finish_reason":"length"}]}\n\n'
            'data: {"choices":[],"usage":{"completion_tokens":2}}\n\ndata: [DONE]\n\n');
      } else {
        w
          ..statusCode = 302
          ..headers.set('location', 'http://127.0.0.1:${s.port}/v1/models');
      }
      await w.close();
    });
    final raiz = 'http://127.0.0.1:${s.port}';
    final d = DestinoRemoto(nombre: 'Mi servidor', url: Uri.parse(raiz), token: 'k');
    final m = MotorConRemotos(_SinMotor());
    final f = await m.registrar(d);
    expect((f.modelo, f.jinja, f.bos, f.eos, f.ventana, f.plantilla),
        ('mi.gguf', '<|im_start|>', '<s>', '</s>', 8192, null));
    final id = (await m.loadContext(d.locator, nCtx: 1, nThreads: 1, useMlock: false))!;
    final uso = GenerationUsage();
    expect(await m.complete(id, 'x', options: GenerationOptions(usage: uso)), 'París');
    expect((uso.completionTokens, uso.truncated), (2, true));
    expect(claves.toSet(), {'Bearer k'});
    claves.clear();
    await expectLater(ClienteEnlace(DestinoRemoto(nombre: 'Mi servidor', url: Uri.parse('$raiz/viejo'), token: 'k'))
        .ficha(), falla('302'));
    expect(claves, hasLength(1), reason: 'la clave no viaja al sitio de la redirección');
  });
}
