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

  /// Argumentos de `prlimit` para ejecutar [comando] con [dir] en /work.
  static List<String> argumentos(String dir, List<String> comando,
          {required List<String> limites,
          bool escribir = false,
          List<String> extra = const []}) =>
      [
        ...limites.map(_posible), '--', '/usr/bin/bwrap', '--unshare-all', '--die-with-parent',
        '--new-session', '--cap-drop', 'ALL', '--ro-bind', '/usr', '/usr',
        // /etc/alternatives: solo enlaces; en Debian, python3 puede ser uno.
        for (final path in ['/lib', '/lib64', '/bin', '/etc/alternatives'])
          if (Directory(path).existsSync()) ...['--ro-bind', path, path],
        '--ro-bind', _hosts, '/etc/hosts',
        '--proc', '/proc', '--dev', '/dev', '--tmpfs', '/tmp',
        escribir ? '--bind' : '--ro-bind', dir, '/work',
        ...extra,
        '--chdir', '/work', '--', ...comando,
      ];

  /// Solo `localhost`: muchos servidores lo piden por su nombre. No se enseña
  /// el archivo del sistema, que puede llevar nombres de otros equipos.
  static final String _hosts = (File(
          '${Directory.systemTemp.createTempSync('anticristo-red-').path}/hosts')
        ..writeAsStringSync('127.0.0.1 localhost\n'))
      .path;

  static const entorno = {'PATH': '/usr/bin:/bin', 'HOME': '/tmp', 'LANG': 'C.UTF-8'};
}
