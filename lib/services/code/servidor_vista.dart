// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/servidor_vista.dart
//
// Páginas del proyecto en el navegador del equipo. Escucha solo en este equipo,
// exige la cookie de la vista y no deja que la página use internet.

import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'ejecucion.dart';
import 'repository.dart';
import 'vista_web.dart';

class ServidorVista extends Ejecucion {
  final LocalRepo repo;
  final String entrada;
  final HttpServer _s;
  final String _token =
      List.generate(24, (_) => math.Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0')).join();
  int _version = 1;
  ServidorVista._(this.repo, this.entrada, this._s) {
    url = Uri.parse('http://localhost:${_s.port}/__anticristo/$_token');
    _s.listen((q) => _atender(q).catchError((_) {}));
  }

  static Future<ServidorVista> iniciar(LocalRepo repo, String entrada) async => ServidorVista._(
      repo, entrada, await HttpServer.bind(InternetAddress.loopbackIPv4, 0));

  Future<void> _atender(HttpRequest q) async {
    final r = q.response;
    Future<void> fin(int estado, [String texto = '']) {
      r.statusCode = estado;
      r.headers.contentType = ContentType('text', 'plain', charset: 'utf-8');
      r.write(texto);
      return r.close();
    }

    final host = q.headers.value('host');
    if (host != 'localhost:${_s.port}' && host != '127.0.0.1:${_s.port}') return fin(403);
    final ruta = q.uri.path;
    if (ruta == '/__anticristo/$_token') {
      r.headers.set('set-cookie', 'anticristo_vista=$_token; Path=/; HttpOnly; SameSite=Strict');
      r.headers.set('location', '/${Uri.encodeFull(entrada)}');
      return fin(302);
    }
    if (!q.cookies.any((c) => c.name == 'anticristo_vista' && c.value == _token)) {
      return fin(403, 'Abre la vista previa desde Intelligence.');
    }
    if (ruta == '/__anticristo/version') return fin(200, '$_version');
    if (ruta == '/__anticristo/consola') {
      final b = <int>[];
      await for (final t in q) {
        b.addAll(t);
        if (b.length > 100000) return fin(413);
      }
      final j = jsonDecode(utf8.decode(b)) as Map;
      registrar('${j['nivel']}', '${j['texto']}');
      return fin(204);
    }
    var n = Uri.decodeFull(ruta).substring(1);
    if (n.isEmpty || n.endsWith('/')) n += 'index.html';
    r.headers
      ..set('content-security-policy',
          "default-src 'self' 'unsafe-inline' 'unsafe-eval' data: blob:; form-action 'self'; frame-ancestors 'none'")
      ..set('referrer-policy', 'no-referrer')
      ..set('x-content-type-options', 'nosniff')
      ..set('cache-control', 'no-store');
    final existe = repo.files.names.contains(n);
    final pagina = existe && VistaWeb.esPagina(n)
        ? repo.files.contents(n)
        : existe && n == entrada && q.headers.value('sec-fetch-dest') != 'image'
            ? VistaWeb.envoltorio(repo, n)
            : null;
    if (pagina != null && q.headers.value('sec-fetch-dest') != 'script') {
      r.headers.contentType = ContentType.html;
      r.add(utf8.encode(VistaWeb.inyectar(pagina, VistaWeb.guionServidor(_version))));
      return r.close();
    }
    final datos = existe ? utf8.encode(repo.files.contents(n)) : repo.recurso(n);
    if (datos == null) return fin(404, 'No existe $n');
    final t = VistaWeb.tipo(n);
    r.headers.set('content-type', t.startsWith('text/') || t.endsWith('json') ? '$t; charset=utf-8' : t);
    r.add(datos);
    return r.close();
  }

  @override
  void actualizar(Map<String, String?> archivos) => _version++;

  @override
  Future<void> detener() async {
    if (!viva) return;
    detenida = true;
    codigo = 0;
    url = null;
    await _s.close(force: true);
    avisar();
  }
}
