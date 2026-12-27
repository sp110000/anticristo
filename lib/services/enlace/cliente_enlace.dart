// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/enlace/cliente_enlace.dart
//
// La parte del teléfono: emparejarse con un PC y pedirle texto. Sirve igual para un
// servidor propio con la API de OpenAI (llama-server, vLLM): solo cambia que ese lleva
// un certificado público y la clave la pone su dueño.

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../chat_template.dart';
import '../code/code_agent.dart' show TestResult;
import 'pruebas_code.dart';
import '../generation_coordinator.dart';
import 'certificado.dart';
import 'emparejamiento.dart';
import 'enlace.dart';

class EnlaceException implements Exception {
  final String mensaje;
  const EnlaceException(this.mensaje);
  @override
  String toString() => mensaje;
}

class ClienteEnlace {
  final DestinoRemoto destino;
  ClienteEnlace(this.destino);

  static const _espera = Duration(seconds: 10);

  /// Con [huella] solo vale ese certificado; sin ella, los que avala el sistema.
  static HttpClient _http(bool Function(X509Certificate)? vale) {
    final c = vale == null
        ? HttpClient()
        : (HttpClient(context: SecurityContext(withTrustedRoots: false))
          ..badCertificateCallback = ((x, _, __) => vale(x))
          ..findProxy = ((_) => 'DIRECT'));
    return c..connectionTimeout = _espera;
  }

  HttpClient _cliente() {
    final h = destino.huella;
    return _http(h == null ? null : (c) => igual(huellaDe(c.der), h));
  }

  /// [direccion]: `192.168.1.20` o `192.168.1.20:8766`, como la enseña el PC.
  static Future<DestinoRemoto> emparejar(
      {required String direccion, required String codigo, required String nombre}) async {
    final u = Uri.tryParse('https://${direccion.trim()}');
    if (u == null || InternetAddress.tryParse(u.host) == null || u.path.isNotEmpty) {
      throw const FormatException('Escribe la dirección que enseña el PC, como 192.168.1.20:8766');
    }
    final base = u.replace(port: u.hasPort ? u.port : 8766);
    var huella = '';
    final c = _http((x) {
      // Aún no se sabe si es el PC: lo dirá la prueba, que incluye esta huella.
      final h = huellaDe(x.der);
      if (huella.isEmpty) huella = h;
      return h == huella;
    });
    try {
      final nonce = azarHex(32);
      // Primero la conexión, sin decir nada: la prueba necesita ver el certificado.
      final req = await c.postUrl(base.replace(path: '/enlace/emparejar')).timeout(_espera);
      final cuerpo = utf8.encode(jsonEncode({
        'nonce': nonce, 'nombre': nombre,
        'prueba': pruebaDe(codigo, 'telefono', nonce, huella),
      }));
      req
        ..followRedirects = false
        ..headers.contentType = ContentType.json
        ..contentLength = cuerpo.length
        ..add(cuerpo);
      final res = await req.close().timeout(_espera);
      final j = await _leer(res);
      final clave = '${j['clave']}';
      if (!igual('${j['prueba']}', pruebaDe(codigo, 'pc', nonce, huella, clave))) {
        throw const EnlaceException('Ese equipo no es tu PC. No se ha guardado nada.');
      }
      return DestinoRemoto(nombre: 'PC', url: base, token: clave, huella: huella,
          dispositivo: j['dispositivo'] as String?);
    } on HandshakeException {
      throw const EnlaceException('La conexión no es segura.');
    } on SocketException {
      throw const EnlaceException('No se encuentra el PC. ¿Están los dos en el mismo wifi?');
    } on TimeoutException {
      throw const EnlaceException('El PC no contesta. ¿Lo bloquea su cortafuegos?');
    } finally {
      c.close(force: true);
    }
  }

  static Future<Map> _leer(HttpClientResponse res) async {
    final t = await utf8.decodeStream(res).timeout(_espera);
    Object? j;
    try {
      j = jsonDecode(t);
    } on FormatException {
      j = null;
    }
    if (res.statusCode == 200 && j is Map) return j;
    final e = j is Map ? j['error'] : null;
    throw EnlaceException(e is Map && e['message'] is String
        ? e['message'] as String : 'El otro equipo respondió con un error (${res.statusCode}).');
  }

  Future<HttpClientRequest> _abre(HttpClient c, String metodo, String ruta) async {
    final req = await c.openUrl(metodo, destino.ruta(ruta)).timeout(_espera);
    return req
      // Una redirección se llevaría la clave a otro sitio.
      ..followRedirects = false
      ..headers.set(HttpHeaders.authorizationHeader, 'Bearer ${destino.token}');
  }

  /// Comprueba primero el permiso en el PC sin enviar código.
  Future<TestResult> probar(Map<String,String> archivos, {Future<void>? corte}) =>
      _conAvisos(() async {
        if (destino.huella == null || !destino.url.isScheme('https')) {
          throw const EnlaceException('Selecciona un PC emparejado.');
        }
        final bytes = PruebasCode.preparar(archivos);
        final c = _cliente();
        var cancelado = false;
        unawaited(corte?.then((_) {
          cancelado = true;
          c.close(force: true);
        }));
        try {
          final consulta = await _abre(c, 'GET', PruebasCode.ruta);
          final estado = await _leer(await consulta.close().timeout(_espera));
          if (cancelado || estado['quickjs'] != true) {
            throw const EnlaceException('El PC no está listo para ejecutar pruebas.');
          }
          final req = await _abre(c, 'POST', PruebasCode.ruta);
          req.headers.contentType = ContentType.json;
          req.contentLength = bytes.length;
          req.add(bytes);
          final j = await _leer(await req.close().timeout(const Duration(seconds: 20)));
          if (j['passed'] is! bool || j['output'] is! String || cancelado) {
            throw const EnlaceException('Informe incompleto del PC.');
          }
          return (passed: j['passed'] as bool, output: j['output'] as String);
        } finally {
          c.close(force: true);
        }
      });

  /// Comprueba la conexión y la clave, y pregunta por el modelo.
  Future<FichaRemota> ficha() => _conAvisos(() async {
        final c = _cliente();
        try {
          final m = await _leer(await (await _abre(c, 'GET', '/v1/models')).close().timeout(_espera));
          final d = (m['data'] as List).first as Map;
          if (d['anticristo'] case final Map a) {
            if (a['aviso'] case final String x) throw EnlaceException(x);
            return (modelo: '${a['modelo']}', jinja: a['jinja'] as String?,
                bos: '${a['bos'] ?? ''}', eos: '${a['eos'] ?? ''}',
                plantilla: ChatTemplate.values.asNameMap()[a['plantilla']],
                ventana: (a['ventana'] as num?)?.toInt());
          }
          // llama-server lo cuenta en /props; vLLM no, y entonces manda la configuración.
          Map props = const {};
          try {
            props = await _leer(await (await _abre(c, 'GET', '/props')).close().timeout(_espera));
          } on EnlaceException catch (_) {}
          final g = props['default_generation_settings'];
          return (modelo: '${d['id']}', jinja: props['chat_template'] as String?,
              bos: '${props['bos_token'] ?? ''}', eos: '${props['eos_token'] ?? ''}',
              plantilla: destino.plantilla,
              ventana: destino.ventana ?? ((g is Map ? g['n_ctx'] : null) as num?)?.toInt());
        } finally {
          c.close(force: true);
        }
      });

  Future<T> _conAvisos<T>(Future<T> Function() f) async {
    try {
      return await f();
    } on HandshakeException {
      throw EnlaceException(destino.huella == null
          ? 'El certificado de ${destino.url.host} no es válido.'
          : 'El PC ha cambiado de certificado. Empareja otra vez.');
    } on SocketException {
      throw EnlaceException('No hay conexión con ${destino.nombre}.');
    } on TimeoutException {
      throw EnlaceException('${destino.nombre} no contesta.');
    }
  }

  /// Genera a partir de [prompt], que ya lleva el formato del modelo. Completar [corte]
  /// cierra la conexión, y el otro equipo deja de generar.
  Future<String> completar(String prompt, {required String modelo, required List<String> paradas,
      GenerationOptions? opciones, void Function(String)? alTrozo, required Future<void> corte}) =>
      _conAvisos(() async {
        final c = _cliente();
        var cortado = false;
        unawaited(corte.then((_) {
          cortado = true;
          c.close(force: true);
        }));
        final b = StringBuffer();
        try {
          final req = await _abre(c, 'POST', '/v1/completions');
          final cuerpo = utf8.encode(jsonEncode({
            'model': modelo, 'prompt': prompt, 'stream': true,
            'stop': {...paradas, ...?opciones?.stop}.toList(),
            if (opciones?.maxTokens case final n?) 'max_tokens': n,
            if (opciones?.temperature case final n?) 'temperature': n,
            if (opciones?.topP case final n?) 'top_p': n,
            if (opciones?.seed case final n?) 'seed': n,
            if (opciones?.repeatPenalty case final n?) 'repeat_penalty': n,
            'stream_options': {'include_usage': true},
          }));
          req
            ..headers.contentType = ContentType.json
            ..contentLength = cuerpo.length
            ..add(cuerpo);
          final res = await req.close();
          if (res.statusCode != 200) await _leer(res);
          int? contados;
          var trozos = 0, largo = false, completo = false;
          await for (final l in res.transform(utf8.decoder).transform(const LineSplitter())) {
            if (!l.startsWith('data:')) continue;
            final dato = l.substring(5).trim();
            if (dato == '[DONE]') {
              completo = true;
              break;
            }
            final j = jsonDecode(dato) as Map;
            if (j['error'] case final e?) {
              throw EnlaceException('${e is Map ? e['message'] : e}');
            }
            if (j['usage'] case final Map u) {
              contados = (u['completion_tokens'] as num?)?.toInt() ?? contados;
            }
            final op = j['choices'] as List?;
            if (op == null || op.isEmpty) continue;
            if ((op.first as Map)['finish_reason'] == 'length') largo = true;
            final t = (op.first as Map)['text'] as String? ?? '';
            if (t.isEmpty) continue;
            trozos++;
            b.write(t);
            alTrozo?.call(t);
          }
          // Una respuesta a medias no se da por buena: en Code sería un archivo cortado.
          if (!completo && !cortado) {
            throw EnlaceException('Se cortó la conexión con ${destino.nombre}.');
          }
          opciones?.usage
            ?..completionTokens = contados ?? trozos
            ..truncated = largo;
          return '$b';
        } on IOException {
          if (cortado) return '$b';
          if (b.isEmpty) rethrow;
          throw EnlaceException('Se cortó la conexión con ${destino.nombre}.');
        } finally {
          c.close(force: true);
        }
      });
}
