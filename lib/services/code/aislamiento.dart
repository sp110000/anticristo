// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/aislamiento.dart
//
// Bubblewrap para todo lo que ejecuta código del proyecto: sin red, sin
// procesos ni archivos de la persona, y solo con la copia desechable.

import 'dart:io';

class Aislamiento {
  static final bool instalado = Platform.isLinux &&
      File('/usr/bin/bwrap').existsSync() && File('/usr/bin/prlimit').existsSync();

  /// Que esté instalado no basta: algunos sistemas (AppArmor, contenedores) no
  /// le dejan crear el aislamiento. Se prueba una vez.
  static final bool disponible = instalado && _funciona();
  static bool _funciona() {
    try {
      return Process.runSync('/usr/bin/prlimit',
              argumentos('/usr', ['/usr/bin/true'], limites: const ['--nproc=256']),
              includeParentEnvironment: false, environment: entorno)
          .exitCode == 0;
    } on ProcessException {
      return false;
    }
  }

  /// Límites que ya impone el sistema. Sin privilegios no se pueden subir, y
  /// pedirlo haría que `prlimit` no ejecutase nada.
  static final Map<String, int> _maximos = () {
    const filas = {
      'cpu': 'Max cpu time', 'nproc': 'Max processes',
      'fsize': 'Max file size', 'as': 'Max address space',
    };
    try {
      final t = File('/proc/self/limits').readAsStringSync();
      return {
        for (final f in filas.entries)
          if (RegExp('^${f.value}\\s+\\S+\\s+(\\d+)', multiLine: true).firstMatch(t) case final m?)
            f.key: int.parse(m[1]!)
      };
    } on FileSystemException {
      return const <String, int>{};
    }
  }();
  static String _posible(String limite) {
    final m = RegExp(r'^--(\w+)=(\d+)$').firstMatch(limite);
    final tope = _maximos[m?[1]];
    return tope != null && int.parse(m![2]!) > tope ? '--${m[1]}=$tope' : limite;
  }

  /// `--die-with-parent` mata el aislamiento cuando muere el HILO que lo creó, y
  /// Dart recicla sus hilos: una prueba larga moría al azar con la señal 9. Aquí
  /// el padre es un `sh` de un solo hilo, que dura lo que la prueba; si se mata
  /// ese `sh` o desaparece la app, el aislamiento muere con ellos. El vigilante
  /// no hereda la salida: la dejaría abierta después de terminar.
  static const _vigilado = r'''
app=$PPID
exec 3<&0
"$@" <&3 3<&- &
hijo=$!
(exec </dev/null >/dev/null 2>&1 3<&-
 while [ -d /proc/$app ] && [ -d /proc/$hijo ]; do sleep 1; done
 kill -9 $hijo) &
vigia=$!
exec 3<&-
wait $hijo; codigo=$?
kill $vigia 2>/dev/null
exit $codigo
''';

  /// Argumentos de `prlimit` para ejecutar [comando] con [dir] en /work.
  static List<String> argumentos(String dir, List<String> comando,
          {required List<String> limites,
          bool escribir = false,
          String carpeta = '',
          List<String> extra = const []}) =>
      [
        ...limites.map(_posible), '--', '/bin/sh', '-c', _vigilado, 'sh',
        '/usr/bin/bwrap', '--unshare-all', '--die-with-parent',
        '--new-session', '--cap-drop', 'ALL', '--ro-bind', '/usr', '/usr',
        // /etc/alternatives: solo enlaces; en Debian, python3 puede ser uno.
        for (final path in ['/lib', '/lib64', '/bin', '/etc/alternatives'])
          if (Directory(path).existsSync()) ...['--ro-bind', path, path],
        '--ro-bind', _hosts, '/etc/hosts',
        '--proc', '/proc', '--dev', '/dev', '--tmpfs', '/tmp',
        escribir ? '--bind' : '--ro-bind', dir, '/work',
        ...extra,
        '--chdir', carpeta.isEmpty ? '/work' : '/work/$carpeta', '--', ...comando,
      ];

  /// Solo `localhost`: muchos servidores lo piden por su nombre. No se enseña
  /// el archivo del sistema, que puede llevar nombres de otros equipos.
  static final String _hosts = () {
    final casa = Platform.environment['XDG_CACHE_HOME'] ??
        '${Platform.environment['HOME'] ?? Directory.systemTemp.createTempSync('anticristo-').path}/.cache';
    final f = File('$casa/anticristo/hosts');
    const texto = '127.0.0.1 localhost\n';
    if (!f.existsSync() || f.readAsStringSync() != texto) {
      f
        ..createSync(recursive: true)
        ..writeAsStringSync(texto);
    }
    return f.path;
  }();

  static const entorno = {'PATH': '/usr/bin:/bin', 'HOME': '/tmp', 'LANG': 'C.UTF-8'};
}
