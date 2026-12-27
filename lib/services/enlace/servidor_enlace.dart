// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/enlace/servidor_enlace.dart
//
// La puerta del PC para sus teléfonos. No es la API local de Ajustes, que sigue
// escuchando solo en 127.0.0.1:
//   - siempre cifrada, con el certificado propio del PC (`certificado.dart`);
//   - solo contesta a la red de casa: una dirección de internet se rechaza;
//   - cada teléfono tiene su clave, y se le puede retirar;
//   - nada de páginas web: ni `Origin` ni un `Host` con nombre de dominio.

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;

import '../code/js_local.dart';
import '../server/servidor_openai.dart';
import 'pruebas_code.dart';
import 'certificado.dart';
import 'emparejamiento.dart';

/// Direcciones que no salen de casa: privadas, de enlace local, de este equipo y las
/// de una red privada virtual como Tailscale (100.64.0.0/10).
bool esDeCasa(InternetAddress d) {
  var b = d.rawAddress;
  if (d.type == InternetAddressType.IPv6) {
    if (d.isLoopback || d.isLinkLocal || b[0] & 0xfe == 0xfc) return true;
    if (b.take(10).any((x) => x != 0) || b[10] != 0xff || b[11] != 0xff) return false;
    b = Uint8List.sublistView(b, 12); // IPv4 escrita como IPv6
  }
  return b[0] == 127 || b[0] == 10 || b[0] == 192 && b[1] == 168 ||
      b[0] == 172 && b[1] & 0xf0 == 16 || b[0] == 169 && b[1] == 254 ||
      b[0] == 100 && b[1] & 0xc0 == 64;
}

class ServidorEnlace {
  static final _log = Logger('ServidorEnlace');
  static const puertoPorDefecto = 8766;
  static const _maximo = 8 * 1024 * 1024;

  /// Carpeta privada con el certificado y los equipos.
  final Directory carpeta;

  /// Nombre, plantilla y ventana del modelo que responde ahora.
  final Map<String, Object?> Function() ficha;
  final ServidorOpenAi _api;
  final Emparejador emparejador;
  late final equipos = Equipos(carpeta);
  HttpServer? _servidor;
  String _huella = '';

  ServidorEnlace({required this.carpeta, required Future<Motor> Function() motor,
      required this.ficha, Emparejador? emparejador})
      : _api = ServidorOpenAi(token: () => '', motor: motor),
        emparejador = emparejador ?? Emparejador();

  int? get puerto => _servidor?.port;
  String get huella => _huella;

  Future<void> abrir({int puerto = puertoPorDefecto, InternetAddress? en}) async {
    if (_servidor != null) return;
    final cert = File(p.join(carpeta.path, 'certificado.pem'));
    final clave = File(p.join(carpeta.path, 'clave.pem'));
    if (!cert.existsSync() || !clave.existsSync()) {
      final nuevo = crearCertificado();
      escribirPrivado(clave, nuevo.clave);
      escribirPrivado(cert, nuevo.cadena);
    }
    final pem = cert.readAsStringSync();
    _huella = huellaDe(base64.decode(
        pem.split('\n').where((l) => !l.startsWith('-')).join()));
    final s = await HttpServer.bindSecure(en ?? InternetAddress.anyIPv4, puerto,
        SecurityContext(withTrustedRoots: false)
          ..useCertificateChainBytes(utf8.encode(pem))
          ..usePrivateKeyBytes(clave.readAsBytesSync()));
    s.autoCompress = false;
    s.idleTimeout = const Duration(seconds: 30);
    // Un saludo TLS a medias (un escáner, un certificado viejo) no es un fallo nuestro.
    s.listen(_atender, onError: (Object e) => _log.fine('[ENLACE] $e'));
    _servidor = s;
  }

  // Permisos efímeros, de un solo uso. Compartir inferencia no los concede.
  final _permisos = <String, Stopwatch>{};
  String? _enCurso;
  void Function()? _cancelar;
  bool get admitePruebas => JsLocal.disponible;
  bool autorizado(String id) {
    final reloj = _permisos[id];
    return reloj != null && reloj.elapsed < const Duration(minutes: 5);
  }

  void permitirPrueba(String id, bool permitir) {
    if (permitir && puerto != null && equipos.todos.any((e) => e.id == id)) {
      _permisos[id] = Stopwatch()..start();
    } else {
      _permisos.remove(id);
      if (_enCurso == id) _cancelar?.call();
    }
  }

  Future<void> cerrar() async {
    _permisos.clear();
    _cancelar?.call();
    emparejador.cerrar();
    await _servidor?.close(force: true);
    _servidor = null;
    await _api.cerrar();
  }

  /// Quita el permiso a un teléfono y corta lo que se estuviera generando.
  Future<void> retirar(String id) async {
    permitirPrueba(id, false);
    equipos.retirar(id);
    await _api.cerrar();
  }

  Future<void> _atender(HttpRequest req) async {
    final res = req.response;
    try {
      final de = req.connectionInfo?.remoteAddress;
      if (de == null || !esDeCasa(de) || req.headers.value('origin') != null ||
          !_hostValido(req.headers.host)) {
        return await _no(res, 403, 'No permitido.');
      }
      if (req.contentLength > _maximo || req.method == 'POST' && req.contentLength < 0) {
        return await _no(res, 413, 'Petición demasiado grande.');
      }
      if (req.method == 'POST' && req.uri.path == '/enlace/emparejar') {
        return await _emparejar(req);
      }
      final auth = req.headers.value(HttpHeaders.authorizationHeader) ?? '';
      final equipo = auth.startsWith('Bearer ') ? equipos.de(auth.substring(7)) : null;
      if (equipo == null) {
        return await _no(res, 401, 'Este equipo no tiene permiso. Empareja otra vez.');
      }
      if (req.uri.path == PruebasCode.ruta) return await _probar(req, equipo.id);
      return await _api.despachar(req, ficha: ficha());
    } catch (e) {
      // Sin detalles hacia fuera ni el texto de la petición en el registro.
      _log.warning('[ENLACE] fallo atendiendo ${req.uri.path}: ${e.runtimeType}');
      try {
        await _no(res, 500, 'Fallo en el PC.');
      } catch (_) {}
    }
  }

  Future<void> _probar(HttpRequest req, String id) async {
    final res = req.response;
    if (!autorizado(id)) return _no(res, 403, 'Autoriza una prueba para este dispositivo en el PC.');
    if (_enCurso != null) return _no(res, 409, 'El PC ya está ejecutando una prueba.');
    if (!admitePruebas) return _no(res, 503, 'No hay QuickJS en este equipo.');
    if (req.method == 'GET') {
      res.headers.contentType = ContentType.json;
      res.write('{"quickjs":true}');
      await res.close();
      return;
    }
    if (req.method != 'POST' || req.headers.contentType?.mimeType != 'application/json') {
      return _no(res, 400, 'Solicitud no admitida.');
    }
    if (req.contentLength > PruebasCode.maxBytes) return _no(res, 413, 'Proyecto demasiado grande.');
    final permiso = _permisos[id];
    _enCurso = id;
    try {
      final cuerpo = await utf8.decodeStream(req).timeout(const Duration(seconds: 10));
      final archivos = PruebasCode.leer(cuerpo);
      if (!autorizado(id) || _permisos[id] != permiso) {
        return await _no(res, 403, 'El permiso ya no es válido.');
      }
      _permisos.remove(id);
      final ejecucion = PruebasCode.iniciar(archivos);
      _cancelar = ejecucion.cancelar;
      unawaited(res.done.then<void>((_) => ejecucion.cancelar(),
          onError: (Object _) => ejecucion.cancelar()));
      final informe = PruebasCode.resultado(await ejecucion.resultado);
      res.headers.contentType = ContentType.json;
      res.write(jsonEncode({'passed': informe.passed, 'output': informe.output}));
      await res.close();
    } on FormatException {
      await _no(res, 400, 'El PC rechazó los archivos.');
    } on TimeoutException {
      await _no(res, 408, 'Se agotó el tiempo de recepción.');
    } finally {
      _cancelar = null;
      _enCurso = null;
    }
  }

  static bool _hostValido(String? h) =>
      h == 'localhost' || h != null && InternetAddress.tryParse(h) != null;

  Future<void> _emparejar(HttpRequest req) async {
    final res = req.response;
    if (req.contentLength > 4096) return _no(res, 413, 'Petición demasiado grande.');
    final j = jsonDecode(await utf8.decodeStream(req)
        .timeout(const Duration(seconds: 10))) as Map;
    final nonce = '${j['nonce']}';
    final codigo = emparejador.comprobar(nonce, _huella, '${j['prueba']}');
    if (codigo == null) return _no(res, 403, 'Código incorrecto o caducado.');
    final clave = equipos.autorizar('${j['nombre']}');
    res.headers.contentType = ContentType.json;
    res.write(jsonEncode({
      'clave': clave,
      'dispositivo': equipos.de(clave)!.id.substring(0, 6),
      'prueba': pruebaDe(codigo, 'pc', nonce, _huella, clave),
    }));
    await res.close();
  }

  Future<void> _no(HttpResponse res, int codigo, String mensaje) async {
    res
      ..statusCode = codigo
      ..persistentConnection = false
      ..headers.contentType = ContentType.json
      ..write(jsonEncode({'error': {'message': mensaje, 'code': codigo}}));
    await res.close();
  }
}
