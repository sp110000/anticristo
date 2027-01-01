// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/aislamiento_mac.dart
//
// Pruebas del proyecto en macOS con el aislamiento del propio sistema (sandbox-exec): sin
// red, sin los archivos de la persona y escribiendo solo en la copia desechable. macOS no
// monta carpetas en otro sitio como Bubblewrap, así que las rutas que Linux llama /work,
// /cache o /tmp se cambian aquí por las de verdad, y al revés en lo que se lee después.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

abstract final class AislamientoMac {
  static const _sandbox = '/usr/bin/sandbox-exec';

  /// Que esté no basta: dentro de otra app aislada no se puede crear. Se prueba una vez,
  /// y también que de verdad impida algo.
  static final bool disponible = Platform.isMacOS && File(_sandbox).existsSync() && _funciona();
  static bool _funciona() {
    try {
      int con(String perfil) => Process.runSync(_sandbox, ['-p', perfil, '/usr/bin/true']).exitCode;
      return con('(version 1)(allow default)') == 0 &&
          con('(version 1)(allow default)(deny process-exec)') != 0;
    } on ProcessException {
      return false;
    }
  }

  static final String? node = disponible ? _buscar('node') : null;
  static final String? python = disponible ? _buscar('python3') : null;

  static String? _buscar(String nombre) {
    // Una app abierta desde el Dock no hereda el PATH de la terminal.
    for (final d in {...(Platform.environment['PATH'] ?? '').split(':'), ...rutas}) {
      if (!d.startsWith('/')) continue;
      if (real('$d/$nombre') case final r?) return r;
    }
    return null;
  }

  static const rutas = ['/opt/homebrew/bin', '/usr/local/bin', '/usr/local/go/bin', '/usr/bin'];

  /// El programa de verdad. Los de /usr/bin que dependen de las herramientas de línea de
  /// órdenes son un aviso para instalarlas: el bueno está en su carpeta.
  static String? real(String ruta) {
    if (!File(ruta).existsSync()) return null;
    final r = File(ruta).resolveSymbolicLinksSync();
    if (r != '/usr/bin/python3') return r;
    final suyo = File('/Library/Developer/CommandLineTools/usr/bin/python3');
    return suyo.existsSync() ? suyo.resolveSymbolicLinksSync() : null;
  }

  /// Lo que hace falta del sistema para arrancar un programa. Nada de /Users.
  static String perfil({required int lecturas, required bool escribir}) => '''
(version 1)
(deny default)
(allow process-fork)
(allow process-info* (target same-sandbox))
(allow signal (target same-sandbox))
(allow sysctl-read)
(allow mach-lookup
  (global-name "com.apple.system.opendirectoryd.libinfo")
  (global-name "com.apple.system.notification_center")
  (global-name "com.apple.system.logger"))
(allow ipc-posix-sem)
(allow file-read-metadata
  (literal "/") (literal "/etc") (literal "/tmp") (literal "/var") (literal "/private")
  (literal "/private/etc") (literal "/private/var") (literal "/opt") (literal "/Library")
  (literal "/private/etc/localtime")
  (path-ancestors (param "COPIA")) (path-ancestors (param "TMP")) (path-ancestors (param "CACHE"))
  ${[for (var i = 0; i < lecturas; i++) '(path-ancestors (param "L$i"))'].join(' ')})
(allow file-read* process-exec*
  (subpath "/usr") (subpath "/bin") (subpath "/sbin") (subpath "/System")
  (subpath "/Library/Developer/CommandLineTools") (subpath "/Library/Frameworks")
  (subpath "/opt/homebrew/Cellar") (subpath "/opt/homebrew/opt") (subpath "/opt/homebrew/lib")
  (subpath "/opt/homebrew/bin") (subpath "/opt/homebrew/share")
  (subpath (param "COPIA")) (subpath (param "TMP")) (subpath (param "CACHE"))
  ${[for (var i = 0; i < lecturas; i++) '(subpath (param "L$i"))'].join(' ')})
(deny file-read* (subpath "/usr/local/var") (subpath "/usr/local/etc"))
(allow file-read*
  (literal "/") (literal "/dev/null") (literal "/dev/zero") (literal "/dev/random")
  (literal "/dev/urandom") (literal "/dev/dtracehelper") (subpath "/dev/fd")
  (literal "/private/etc/localtime") (literal "/private/etc/ssl/openssl.cnf")
  (regex #"^(/opt/homebrew|/usr/local)/etc/openssl@[0-9.]+/openssl[.]cnf\$")
  (subpath "/private/var/db/timezone") (subpath "/private/var/db/dyld"))
(allow file-write* (literal "/dev/null") (literal "/dev/zero") (literal "/dev/dtracehelper"))
(allow file-ioctl (literal "/dev/null") (literal "/dev/dtracehelper"))
(allow file-write* (subpath (param "TMP")) (subpath (param "CACHE"))${escribir ? ' (subpath (param "COPIA"))' : ''})
''';

  /// Fuera del aislamiento. Da a las pruebas su propio grupo de procesos y lo cierra entero
  /// al terminar, o si desaparece la app: macOS no tiene un aislamiento que muera con ella.
  static const _vigilado = r'''
app=$PPID; yo=$$; cpu=$1; fsize=$2; shift 2
ulimit -t $cpu; ulimit -f $fsize; ulimit -c 0
n=$(( $(ps -U "$(id -u)" -o pid= | wc -l) + 512 ))
ulimit -u $n 2>/dev/null
set -m
"$@" </dev/null &
hijo=$!
# Lo que el propio shell diga de sus procesos no es de las pruebas.
exec 2>/dev/null
( while kill -0 $app 2>/dev/null && kill -0 $yo 2>/dev/null; do sleep 1; done
  kill -9 -$hijo ) >/dev/null 2>&1 </dev/null &
vigia=$!
set +m
wait $hijo; codigo=$?
kill -9 -$hijo 2>/dev/null
kill -9 -$vigia 2>/dev/null
exit $codigo
''';

  /// Sin red, macOS tampoco resuelve «localhost»: lo hace el mismo servicio que consulta
  /// nombres de fuera, y abrirlo dejaría salir datos en la pregunta. Vite lo pide al
  /// arrancar, aunque no vaya a escuchar: se le contesta aquí.
  static const _localhost = r'''
const dns = require('node:dns');
const fija = (o) => { const a = { address: '127.0.0.1', family: 4 }; return o && o.all ? [a] : a; };
const { lookup } = dns, promesa = dns.promises.lookup;
dns.lookup = function (n, o, f) {
  if (n !== 'localhost') return lookup.apply(this, arguments);
  const a = fija(o), listo = f || o;
  process.nextTick(() => Array.isArray(a) ? listo(null, a) : listo(null, a.address, a.family));
};
dns.promises.lookup = function (n, o) {
  return n === 'localhost' ? Promise.resolve(fija(o)) : promesa.apply(this, arguments);
};
require('node:module').syncBuiltinESMExports();
''';

  /// Ejecuta [comando] con [dir] como copia del proyecto. [montajes]: carpeta del equipo →
  /// la ruta con que la nombra [comando].
  static Future<({int codigo, String salida})> ejecutar(String dir, List<String> comando,
      {required bool Function() cancelado,
      Map<String, String> montajes = const {},
      Map<String, String> variables = const {},
      String? cache,
      bool escribir = false,
      Duration maximo = const Duration(seconds: 40)}) async {
    final copia = Directory(dir).resolveSymbolicLinksSync();
    final suya = Directory.systemTemp.createTempSync('lili-tmp-');
    try {
      final tmp = suya.resolveSymbolicLinksSync();
      final guarda = cache == null ? tmp : Directory(cache).resolveSymbolicLinksSync();
      final lecturas = <String>{_base(comando.first)};
      final sitios = {'/work': copia, '/cache': guarda, '/tmp': tmp};
      for (final MapEntry(key: origen, value: destino) in montajes.entries) {
        final de = Directory(origen).resolveSymbolicLinksSync();
        lecturas.add(de);
        if (p.isWithin('/work', destino)) {
          await Link(p.join(copia, p.relative(destino, from: '/work'))).create(de);
        } else if (destino != origen) {
          sitios[destino] = de;
        }
      }
      String aqui(String t) => traducir(t, sitios);
      final lista = lecturas.toList();
      final conNode = p.basename(comando.first) == 'node';
      if (conNode) File('$tmp/localhost.cjs').writeAsStringSync(_localhost);
      final proc = await Process.start('/bin/sh', [
        '-c', _vigilado, 'sh', '${maximo.inSeconds + 5}', escribir ? '1048576' : '16384',
        _sandbox,
        '-D', 'COPIA=$copia', '-D', 'TMP=$tmp', '-D', 'CACHE=$guarda',
        for (final (i, l) in lista.indexed) ...['-D', 'L$i=$l'],
        '-p', perfil(lecturas: lista.length, escribir: escribir),
        ...comando.map(aqui),
      ], workingDirectory: copia, includeParentEnvironment: false, environment: {
        'PATH': '${p.dirname(comando.first)}:/usr/bin:/bin',
        'HOME': tmp, 'TMPDIR': tmp, 'LANG': 'en_US.UTF-8', 'LC_ALL': 'en_US.UTF-8',
        if (conNode) 'NODE_OPTIONS': '--require $tmp/localhost.cjs',
        for (final v in variables.entries) v.key: aqui(v.value),
      });
      unawaited(proc.stdin.close());
      final b = StringBuffer();
      const decoder = Utf8Decoder(allowMalformed: true);
      void junta(String t) {
        if (b.length < 4000000) b.write(t);
      }

      final leido = Future.wait([
        proc.stdout.transform(decoder).forEach(junta),
        proc.stderr.transform(decoder).forEach(junta),
      ]);
      var fuera = false;
      final reloj = Stopwatch()..start();
      final mira = Timer.periodic(const Duration(milliseconds: 100), (_) {
        if (fuera || !cancelado() && reloj.elapsed < maximo) return;
        fuera = true;
        // El vigilante, al ver que falta, cierra el grupo.
        proc.kill(ProcessSignal.sigkill);
      });
      try {
        final codigo = await proc.exitCode;
        if (fuera) throw StateError('Cancelado o tiempo agotado');
        await leido.timeout(const Duration(seconds: 5), onTimeout: () => const []);
        final salida = '$b';
        if (salida.startsWith('sandbox-exec:')) throw StateError(salida);
        return (codigo: codigo, salida: salida.replaceAll(copia, '/work').replaceAll(tmp, '/tmp'));
      } finally {
        mira.cancel();
      }
    } finally {
      await _borrar(suya);
    }
  }

  /// La instalación de un programa: `<base>/bin/x`.
  static String _base(String exe) {
    final base = p.dirname(p.dirname(exe));
    // Nunca la raíz ni la carpeta de la persona, aunque tenga ahí el programa.
    return base.split('/').length < 3 || base == Platform.environment['HOME'] ? exe : base;
  }

  static Future<void> _borrar(Directory d) async {
    try {
      await d.delete(recursive: true);
    } on FileSystemException {
      // Go deja su caché de solo lectura.
      await Process.run('/bin/chmod', ['-R', 'u+w', d.path]);
      if (d.existsSync()) await d.delete(recursive: true);
    }
  }

  /// Cambia en [t] las rutas que empiezan por las de [sitios].
  static String traducir(String t, Map<String, String> sitios) {
    final claves = sitios.keys.toList()..sort((a, b) => b.length - a.length);
    return t.replaceAllMapped(
        RegExp('(?<![\\w./-])(${claves.map(RegExp.escape).join('|')})(?=\$|[/:\\s])'), (m) => sitios[m[1]]!);
  }
}
