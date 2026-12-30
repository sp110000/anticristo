// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/mudanza.dart
//
// Al mover un archivo, corrige los imports que lo nombran y los suyos. Es una
// cuenta de rutas: la hace el código, que no se deja ninguno.

import 'package:path/path.dart' as p;

abstract final class Mudanza {
  static final _cita = RegExp(
      r'''((?:^[ \t]*(?:import|export|part(?:\s+of)?)\s+|\bfrom\s+|\brequire\s*\(\s*|\bimport\s*\(\s*|'''
      r'''^[ \t]*@import\s+|^[ \t]*#include\s+))(['"])([^'"\n]+)\2''',
      multiLine: true);
  static final _python = RegExp(r'^([ \t]*(?:from|import)[ \t]+)([.\w]+)', multiLine: true);
  static const _omitibles = ['.js', '.cjs', '.mjs', '.jsx', '.ts', '.tsx', '.rb', '.php'];

  /// Archivos de [archivos] que hay que cambiar para que [de] pase a ser [a],
  /// con su texto nuevo. El propio archivo sale con la ruta nueva.
  static Map<String, String> aplicar(Map<String, String> archivos, String de, String a) {
    final out = <String, String>{a: _suyos(archivos, de, a)};
    archivos.forEach((ruta, texto) {
      if (ruta == de) return;
      final t = _ajenos(ruta, texto, de, a);
      if (t != texto) out[ruta] = t;
    });
    return out;
  }

  static String _relativa(String desde, String hasta) {
    final r = p.posix.relative(hasta, from: p.posix.dirname(desde));
    return r;
  }

  /// La ruta [r] con la forma en que estaba escrita [original].
  static String _comoEstaba(String original, String r, String real) {
    var t = r;
    final ext = p.posix.extension(real);
    if (_omitibles.contains(ext) && !original.endsWith(ext) && t.endsWith(p.posix.extension(t))) {
      t = t.substring(0, t.length - p.posix.extension(t).length);
      if (p.posix.basename(t) == 'index' && p.posix.basename(original) != 'index') {
        t = p.posix.dirname(t);
      }
    }
    return original.startsWith('.') && !t.startsWith('.') ? './$t' : t;
  }

  static bool _es(String destino, String ruta) =>
      destino == ruta ||
      _omitibles.any((e) => '$destino$e' == ruta || '$destino/index$e' == ruta);

  static String _ajenos(String ruta, String texto, String de, String a) {
    if (ruta.endsWith('.py') && de.endsWith('.py') && a.endsWith('.py')) {
      return texto.replaceAllMapped(_python, (m) {
        final n = _modulo(ruta, m[2]!, de, a);
        return '${m[1]}${n ?? m[2]}';
      });
    }
    return texto.replaceAllMapped(_cita, (m) {
      final uri = m[3]!;
      if (uri.startsWith('package:')) {
        final corte = uri.indexOf('/');
        if (corte < 0 || 'lib${uri.substring(corte)}' != de || !a.startsWith('lib/')) return m[0]!;
        return '${m[1]}${m[2]}${uri.substring(0, corte)}/${a.substring(4)}${m[2]}';
      }
      if (uri.contains(':') || uri.startsWith('/')) return m[0]!;
      final destino = p.posix.normalize(p.posix.join(p.posix.dirname(ruta), uri));
      if (!_es(destino, de)) return m[0]!;
      return '${m[1]}${m[2]}${_comoEstaba(uri, _relativa(ruta, a), de)}${m[2]}';
    });
  }

  /// Los imports relativos del archivo que se mueve apuntan a lo mismo de antes.
  static String _suyos(Map<String, String> archivos, String de, String a) {
    final texto = archivos[de]!;
    if (p.posix.dirname(de) == p.posix.dirname(a) || de.endsWith('.py')) return texto;
    return texto.replaceAllMapped(_cita, (m) {
      final uri = m[3]!;
      if (uri.contains(':') || uri.startsWith('/')) return m[0]!;
      final destino = p.posix.normalize(p.posix.join(p.posix.dirname(de), uri));
      if (!archivos.keys.any((r) => _es(destino, r))) return m[0]!;
      final r = _relativa(a, destino);
      return '${m[1]}${m[2]}${uri.startsWith('.') && !r.startsWith('.') ? './$r' : r}${m[2]}';
    });
  }

  static String? _modulo(String ruta, String modulo, String de, String a) {
    String puntos(String r) => r
        .substring(0, r.length - 3)
        .replaceFirst(RegExp(r'/__init__$'), '')
        .replaceAll('/', '.');
    if (!modulo.startsWith('.')) {
      for (final base in ['', 'src/']) {
        if (de.startsWith(base) && a.startsWith(base) && puntos(de.substring(base.length)) == modulo) {
          return puntos(a.substring(base.length));
        }
      }
      return null;
    }
    // Relativo y en la misma carpeta: el resto queda para el analizador.
    final n = p.posix.dirname(ruta);
    if (modulo.lastIndexOf('.') != 0 || p.posix.dirname(de) != n || p.posix.dirname(a) != n) return null;
    return modulo == '.${p.posix.basenameWithoutExtension(de)}'
        ? '.${p.posix.basenameWithoutExtension(a)}'
        : null;
  }
}
