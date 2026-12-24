// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/aislamiento.dart
//
// Bubblewrap para todo lo que ejecuta código del proyecto: sin red, sin
// procesos ni archivos de la persona, y solo con la copia desechable.

import 'dart:io';

class Aislamiento {
  static final bool disponible = Platform.isLinux &&
      File('/usr/bin/bwrap').existsSync() && File('/usr/bin/prlimit').existsSync();

  /// Argumentos de `prlimit` para ejecutar [comando] con [dir] en /work.
  static List<String> argumentos(String dir, List<String> comando,
          {required List<String> limites,
          bool escribir = false,
          List<String> extra = const []}) =>
      [
        ...limites, '--', '/usr/bin/bwrap', '--unshare-all', '--die-with-parent',
        '--new-session', '--cap-drop', 'ALL', '--ro-bind', '/usr', '/usr',
        // /etc/alternatives: solo enlaces; en Debian, python3 puede ser uno.
        for (final path in ['/lib', '/lib64', '/bin', '/etc/alternatives'])
          if (Directory(path).existsSync()) ...['--ro-bind', path, path],
        '--proc', '/proc', '--dev', '/dev', '--tmpfs', '/tmp',
        escribir ? '--bind' : '--ro-bind', dir, '/work',
        ...extra,
        '--chdir', '/work', '--', ...comando,
      ];

  static const entorno = {'PATH': '/usr/bin:/bin', 'HOME': '/tmp', 'LANG': 'C.UTF-8'};
}
