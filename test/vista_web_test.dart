// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:vierordt/services/code/memory_repo.dart';
import 'package:vierordt/services/code/servidor_vista.dart';
import 'package:vierordt/services/code/vista_web.dart';

const web = {
  'index.html': '<!doctype html><html><head><title>Hola</title>'
      '<link rel="stylesheet" href="css/uno.css"></head><body><img src="img/a.png">'
      '<a href="otra.html">Otra</a><script src="js/viejo.js"></script>'
      '<script type="module">import {suma} from "./js/suma.js"; document.title = suma(2, 3);</script></body></html>',
  'otra.html': '<p>Otra</p>',
  'css/uno.css': '@import "dos.css"; body{background:url(../img/a.png)}',
  'css/dos.css': 'p{color:red}',
  'js/viejo.js': 'console.log("</script> dentro"); fetch("datos.json")',
  'js/suma.js': 'import {uno} from "./uno.js";\nexport const suma = (a, b) => a + b + uno;',
  'js/uno.js': 'export const uno = 1;',
  'datos.json': '{"ñ": 1}',
};

MemoryRepo repo([Map<String, String> f = web]) =>
    MemoryRepo(f, recursos: {'img/a.png': Uint8List.fromList([137, 80, 78, 71])});

String dentro(String doc, String nombre) => utf8.decode(base64Decode(
    RegExp('"vista:/$nombre":"data:[^,]*,([^"]+)"').firstMatch(doc)![1]!));

void main() {
  test('la página va entera en un documento', () {
    final d = VistaWeb.empaquetar(repo(), 'index.html');
    expect(d, contains('<style>'));
    expect(d, contains('p{color:red}'));
    expect(d, contains('url("data:image/png;base64,iVBORw==")'));
    expect(d, isNot(contains('src="img/a.png"')));
    expect(d, contains('from "vista:/js/suma.js"'));
    expect(dentro(d, 'js/suma.js'), contains('from "vista:/js/uno.js"'));
    expect(dentro(d, 'js/uno.js'), startsWith('export const uno'));
    // Los archivos que el código pide por su nombre viajan también.
    expect(d, contains('"datos.json":"data:application/json'));
    // El mapa va antes de cualquier módulo.
    expect(d.indexOf('importmap'), lessThan(d.indexOf('type="module"')));
  });

  test('la política no deja red ni el origen de la app', () {
    expect(VistaWeb.politica, startsWith('sandbox '));
    expect(VistaWeb.politica, isNot(contains('allow-same-origin')));
    expect(VistaWeb.politica, isNot(contains('allow-top-navigation')));
    expect(VistaWeb.politica, isNot(contains('http')));
    expect(VistaWeb.politica, contains("default-src 'none'"));
  });

  test('Markdown, SVG y JavaScript suelto', () {
    final r = repo({
      'LEEME.md': '# Título\n\n| a | b |\n|---|---|\n| 1 | 2 |',
      'dibujo.svg': '<svg xmlns="http://www.w3.org/2000/svg"/>',
      'main.js': 'const {x} = require("./lib"); console.log(x);',
      'lib.js': 'exports.x = 1;',
    });
    expect(VistaWeb.empaquetar(r, 'LEEME.md'), allOf(contains('<h1'), contains('<table>')));
    expect(VistaWeb.empaquetar(r, 'dibujo.svg'), contains('data:image/svg+xml'));
    expect(VistaWeb.empaquetar(r, 'main.js'), contains('exports.x = 1;'));
    expect(VistaWeb.paginas(r, conJs: true).map((a) => a.archivo), ['main.js']);
    expect(VistaWeb.paginas(r, conJs: false), isEmpty);
    expect(VistaWeb.paginas(r, abierto: 'LEEME.md', conJs: false).single.archivo, 'LEEME.md');
  });

  test('el servidor local solo atiende a su dueño y no sale a internet', () async {
    final r = repo();
    final s = await ServidorVista.iniciar(r, 'index.html');
    addTearDown(s.detener);
    final c = HttpClient();
    addTearDown(() => c.close(force: true));
    Future<HttpClientResponse> pide(String ruta, {String? cookie, String? host}) async {
      final q = await c.getUrl(Uri.parse('http://127.0.0.1:${s.url!.port}$ruta'));
      q.followRedirects = false;
      q.headers.set('host', host ?? 'localhost:${s.url!.port}');
      if (cookie != null) q.headers.set('cookie', cookie);
      return q.close();
    }

    expect((await pide('/index.html')).statusCode, 403);
    expect((await pide(s.url!.path, host: 'malo.example')).statusCode, 403);
    final e = await pide(s.url!.path);
    expect(e.statusCode, 302);
    final cookie = e.headers.value('set-cookie')!.split(';').first;
    final p = await pide('/index.html', cookie: cookie);
    expect(p.statusCode, 200);
    expect(p.headers.value('content-security-policy'), startsWith("default-src 'self'"));
    expect(await utf8.decodeStream(p), contains('__anticristo/version'));
    final img = await pide('/img/a.png', cookie: cookie);
    expect(img.headers.contentType!.mimeType, 'image/png');
    expect((await pide('/../../etc/passwd', cookie: cookie)).statusCode, 404);
    expect((await pide('/%2e%2e/%2e%2e/etc/passwd', cookie: cookie)).statusCode, 404);
    // Lo que se edita se sirve sin guardar nada.
    r.files.updateCopy('otra.html', '<p>Nueva</p>', r.original('otra.html'));
    s.actualizar({'otra.html': '<p>Nueva</p>'});
    expect(await utf8.decodeStream(await pide('/otra.html', cookie: cookie)), contains('Nueva'));
    expect(await utf8.decodeStream(await pide('/__anticristo/version', cookie: cookie)), '2');
  });
}
