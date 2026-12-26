// La aplicación del proyecto en marcha: consola, servidor web y ventanas,
// dentro del aislamiento.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data' show Endian;

import 'package:test/test.dart';
import 'package:vierordt/services/code/ejecucion.dart';
import 'package:vierordt/services/code/lanzador_io.dart';
import 'package:vierordt/services/code/memory_repo.dart';

void main() {
  if (!Lanzador.disponible) return;
  bool hay(String exe) => (Platform.environment['PATH'] ?? '')
      .split(':').any((d) => File('$d/$exe').existsSync());

  Future<void> hasta(Ejecucion e, bool Function() f) async {
    final reloj = Stopwatch()..start();
    while (!f()) {
      if (reloj.elapsed.inSeconds > 40) fail('No llegó. Salida:\n${e.salida}');
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
  }

  Future<Ejecucion> lanza(Map<String, String> archivos, [String? abierto]) async {
    final r = MemoryRepo(archivos);
    final a = Lanzador.programas(r, abierto: abierto);
    expect(a, isNotEmpty);
    final e = await Lanzador.lanzar(r, a.first);
    addTearDown(e.detener);
    return e;
  }

  final hola = <String, (String, String)>{
    'python3': ('main.py', "print('hola ñ')"),
    'node': ('main.js', "console.log('hola ñ')"),
    'ruby': ('main.rb', "puts 'hola ñ'"),
    'php': ('main.php', "<?php echo 'hola ñ';"),
    'perl': ('main.pl', "print 'hola ñ';"),
    'bash': ('main.sh', "echo 'hola ñ'"),
    'gcc': ('main.c', '#include <stdio.h>\nint main(void){puts("hola ñ");return 0;}'),
    'g++': ('main.cpp', '#include <iostream>\nint main(){std::cout<<"hola ñ";}'),
    'javac': ('Main.java', 'class Main { public static void main(String[] a){ System.out.println(new String("hola \\u00f1".getBytes(java.nio.charset.StandardCharsets.UTF_8), java.nio.charset.StandardCharsets.UTF_8)); } }'),
    'go': ('main.go', 'package main\nimport "fmt"\nfunc main() { fmt.Println("hola ñ") }'),
    'cargo': ('main.rs', 'fn main() { println!("hola ñ"); }'),
  };
  for (final MapEntry(key: exe, value: (archivo, codigo)) in hola.entries) {
    test('ejecuta $archivo', () async {
      final e = await lanza({archivo: codigo});
      await hasta(e, () => !e.viva);
      expect(e.salida, contains(exe == 'javac' ? 'hola' : 'hola ñ'));
      expect(e.codigo, 0);
    }, skip: hay(exe) ? false : 'falta $exe');
  }

  test('ejecuta un proyecto de C#', () async {
    final e = await lanza({
      'Hola/Hola.csproj': '<Project Sdk="Microsoft.NET.Sdk"><PropertyGroup><OutputType>Exe</OutputType>'
          '<TargetFramework>net8.0</TargetFramework></PropertyGroup></Project>',
      'Hola/Program.cs': 'System.Console.WriteLine("hola ñ");',
    });
    await hasta(e, () => !e.viva);
    expect(e.salida, contains('hola ñ'));
    expect(e.codigo, 0);
  }, skip: hay('dotnet') ? false : 'falta dotnet');

  test('habla con un programa que pregunta', () async {
    final e = await lanza({'main.py': "n = input('¿Nombre? ')\nprint('Hola,', n)\nraise SystemExit(3)"});
    await hasta(e, () => e.salida.contains('¿Nombre?'));
    e.escribir('Ana\n');
    await hasta(e, () => !e.viva);
    expect(e.salida, contains('Hola, Ana'));
    expect(e.codigo, 3);
  });

  test('sin red ni archivos de la persona', () async {
    final suyo = await Directory(Platform.environment['HOME']!).createTemp('de-la-persona-');
    addTearDown(() => suyo.delete(recursive: true));
    final e = await lanza({'main.py': '''
import os, socket
print('casa', os.path.exists('${suyo.path}'))
print('localhost', socket.gethostbyname('localhost'))
try:
    socket.create_connection(('1.1.1.1', 53), 2)
    print('RED')
except OSError:
    print('sin red')
try:
    open('/puente/x', 'w')
    print('ESCRIBE')
except OSError:
    print('puente cerrado')
'''});
    await hasta(e, () => !e.viva);
    expect(e.salida, contains('casa False'));
    expect(e.salida, contains('localhost 127.0.0.1'));
    expect(e.salida, contains('sin red'));
    expect(e.salida, contains('puente cerrado'));
  });

  test('servidor web: se ve con la dirección de la app y con nada más', () async {
    final e = await lanza({'server.py': '''
from http.server import *
class H(BaseHTTPRequestHandler):
    def do_GET(self):
        b = (open('dato.txt').read() + self.path + str(self.headers.get('Cookie'))).encode()
        self.send_response(200); self.send_header('Content-Length', str(len(b))); self.end_headers(); self.wfile.write(b)
ThreadingHTTPServer(('127.0.0.1', 8080), H).serve_forever()
''', 'dato.txt': 'uno'});
    await hasta(e, () => e.url != null);
    final c = HttpClient();
    addTearDown(() => c.close(force: true));
    Future<(int, String)> pide(Uri u, {String? cookie, String? host, String? origen}) async {
      final r = await c.openUrl('GET', u);
      r.followRedirects = false;
      if (cookie != null) r.headers.set('cookie', cookie);
      if (host != null) r.headers.set('host', host);
      if (origen != null) r.headers.set('origin', origen);
      final x = await r.close();
      final t = await utf8.decodeStream(x);
      return (x.statusCode, x.statusCode == 302 ? x.headers.value('set-cookie')! : t);
    }

    final raiz = e.url!.replace(path: '/hola');
    expect((await pide(raiz)).$1, 403);
    expect((await pide(e.url!, host: 'malo.example')).$1, 403);
    final (cod, galleta) = await pide(e.url!);
    expect(cod, 302);
    final mia = '${galleta.split(';').first}; suya=1';
    expect(await pide(raiz, cookie: mia), (200, 'uno/holasuya=1'));
    expect((await pide(raiz, cookie: mia, host: 'malo.example')).$1, 403);
    expect((await pide(raiz, origen: 'http://malo.example')).$1, 403);
    expect((await pide(raiz, origen: 'http://localhost:${e.url!.port}')).$1, 200);

    // Editar mientras corre.
    e.actualizar({'dato.txt': 'dos'});
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect((await pide(raiz, cookie: mia)).$2, startsWith('dos'));
    await e.detener();
    await hasta(e, () => e.codigo != null);
    expect(e.url, isNull);
    // Cerrado, u otra prueba en paralelo que ha cogido el mismo puerto.
    expect(await pide(raiz, cookie: mia).then((r) => r.$1, onError: (_) => 0), isNot(200));
  });

  test('ventanas: se ven, y reciben ratón y teclado', () async {
    // Sin toolkit: Xlib desde Python, que está en cualquier equipo con X11.
    final e = await lanza({'main.py': '''
import ctypes, struct
X = ctypes.CDLL('libX11.so.6')
X.XOpenDisplay.restype = ctypes.c_void_p
P, U = ctypes.c_void_p, ctypes.c_ulong
X.XCreateSimpleWindow.restype = U
X.XCreateSimpleWindow.argtypes = [P, U] + [ctypes.c_int]*2 + [ctypes.c_uint]*3 + [U]*2
X.XDefaultRootWindow.restype = U
X.XDefaultRootWindow.argtypes = [P]
X.XSelectInput.argtypes = [P, U, ctypes.c_long]
X.XMapWindow.argtypes = [P, U]
X.XNextEvent.argtypes = [P, P]
X.XLookupString.argtypes = [P, P, ctypes.c_int, P, P]
d = X.XOpenDisplay(None)
w = X.XCreateSimpleWindow(d, X.XDefaultRootWindow(d), 10, 20, 300, 200, 0, 0, 0xff8000)
X.XSelectInput(d, w, 1 | 4)
X.XMapWindow(d, w)
print('abierta', flush=True)
ev = (ctypes.c_byte * 192)()
while True:
    X.XNextEvent(d, ev)
    t = struct.unpack_from('i', ev, 0)[0]
    if t == 4:
        print('clic', *struct.unpack_from('ii', ev, 64), flush=True)
    if t == 2:
        ks = U()
        X.XLookupString(ev, None, 0, ctypes.byref(ks), None)
        print('tecla', hex(ks.value), flush=True)
'''});
    await hasta(e, () => e.pantalla != null);
    final v = e.pantalla!;
    int color(int x, int y) => v.bgra.buffer.asByteData(v.bgra.offsetInBytes).getUint32((y * v.ancho + x) * 4, Endian.little);
    await hasta(e, () => e.pantalla!.bgra[(100 * v.ancho + 100) * 4 + 2] == 0xff);
    expect(color(1000, 700) & 0xffffff, 0);
    e.raton(60, 70, boton: 1, abajo: true);
    e.raton(60, 70, boton: 1);
    await hasta(e, () => e.salida.contains('clic 50 50'));
    e.texto('ñ');
    await hasta(e, () => e.salida.contains('tecla 0xf1'));
    e.tecla(0xff0d, true);
    e.tecla(0xff0d, false);
    await hasta(e, () => e.salida.contains('tecla 0xff0d'));
  }, skip: File('/usr/bin/Xvfb').existsSync() ? false : 'falta Xvfb');
}
