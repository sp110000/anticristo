// Copyright (c) 2026 Santiago Polo Ballesteros. Ver LICENSE.
import 'package:path/path.dart' as path;

import 'code_agent.dart';

/// Refactorización local de módulos ES planos. Solo una declaración exportada
/// y consumidores directos con alias opcionales. Un árbol de ámbitos requiere otro motor.
class RenombrarModulo {
  final String origen, destino;
  final List<String> rutas;
  RenombrarModulo._(this.origen, this.destino, this.rutas);

  static final _ruta = RegExp(r'@([\w./-]+\.(?:m?js|ts))\b');
  static final _orden = RegExp(
    r'^(?:renombra|rename)\s+([a-z_]\w*)\s+(?:a|por|to)\s+([a-z_]\w*)\s+(?:en|in)\s+'
    r'@(?:\s*(?:,|y|and)\s*@){1,11}\.?(?:\s+(?:mantén|conserva|preserva) el formato\.?)?$',
    caseSensitive: false,
  );
  static const _reservadas = 'arguments eval await break case catch class const continue '
      'debugger default delete do else enum export extends false finally for function '
      'if implements import in instanceof interface let new null package private '
      'protected public return static super switch this throw true try typeof var '
      'void while with yield';

  static RenombrarModulo? pedido(String texto) {
    final rutas = [for (final m in _ruta.allMatches(texto)) m[1]!];
    final m = _orden.firstMatch(texto.replaceAll(_ruta, '@'));
    if (m == null || rutas.length < 2 || rutas.toSet().length != rutas.length ||
        '@'.allMatches(texto).length != rutas.length || m[1] == m[2] ||
        m[1] == 'from' || m[1] == 'as' || _reservadas.split(' ').contains(m[1])) {
      return null;
    }
    return RenombrarModulo._(m[1]!, m[2]!, rutas);
  }

  // La máscara tiene la misma longitud UTF-16 que el original, incluso con
  // emojis. No se cambia una cadena ni se interpreta un comentario como código.
  static final _token = RegExp(
    r'''//[^\r\n]*|/\*[\s\S]*?\*/|'(?:\\[^\r\n]|[^'\\\r\n])*'|"(?:\\[^\r\n]|[^"\\\r\n])*"|[\w\s=,+*;{}()%-]+''',
  );
  static String? _mascara(String s) {
    final b = StringBuffer();
    for (final m in _token.allMatches(s)) {
      if (m.start != b.length) return null;
      final t = m[0]!;
      if (t.startsWith('/')) {
        b.write(t.replaceAll(RegExp(r'[^\r\n]'), ' '));
      } else if (t.startsWith('"') || t.startsWith("'")) {
        b.write('~' * t.length);
      } else {
        b.write(t);
      }
    }
    return b.length == s.length ? b.toString() : null;
  }

  static final _declaracion = RegExp(r'^(export\s+)?const\s+([a-zA-Z_]\w*)\s*=([\w\s~+*%()-]+);$');
  static final _import = RegExp(r'^import\s*\{([\w\s,]+)\}\s*from\s*(~+);$');

  static final _nombre = RegExp(r'^([a-zA-Z_]\w*)(?:\s+as\s+([a-zA-Z_]\w*))?$');

  /// No se aplican sustituciones hasta que todas las rutas estén resueltas.
  /// null indica sintaxis fuera de este subconjunto.
  Map<String, String>? calcular(CodeWorkspace copia) {
    final dibujos = <String, String>{};
    final imports = <String, String>{};
    // Un alias explícito conserva su nombre local, incluso en "x as x".
    final soloImportacion = <String, int>{};
    String? modulo;
    final palabra = RegExp('\\b$origen\\b');
    final ocupada = RegExp('\\b$destino\\b');
    for (final ruta in rutas) {
      final fuente = copia.contents(ruta);
      if (fuente.length > 60000 || RegExp(r'[\u2028\u2029]').hasMatch(fuente)) return null;
      final codigo = _mascara(fuente);
      if (codigo == null) return null;
      if (ocupada.hasMatch(codigo) || _reservadas.split(' ').contains(destino)) {
        throw FormatException('El nombre $destino no está disponible en $ruta.');
      }
      var offset = 0;
      var vinculos = 0;
      var origenLocal = false;
      final locales = <String>{};
      for (final linea in codigo.split('\n')) {
        final t = linea.trim();
        final inicio = offset + linea.length - linea.trimLeft().length;
        offset += linea.length + 1;
        if (t.isEmpty) continue;
        final d = _declaracion.firstMatch(t);
        if (d != null) {
          if (!locales.add(d[2]!)) return null;
          if (d[2] == origen && d[1] == null) {
            origenLocal = true;
          } else if (d[2] == origen) {
            if (modulo != null || palabra.hasMatch(d[3]!)) return null;
            modulo = ruta;
            vinculos++;
          }
          continue;
        }
        final i = _import.firstMatch(t);
        if (i == null) return null;
        final nombres = <String>{};
        final lista = i[1]!;
        var cursor = inicio + t.indexOf('{') + 1;
        for (final parte in lista.split(',')) {
          final nombre = _nombre.firstMatch(parte.trim());
          if (nombre == null) return null;
          final externo = nombre[1]!;
          final local = nombre[2] ?? externo;
          if (!nombres.add(externo) || !locales.add(local)) return null;
          if (externo == origen && nombre[2] != null) {
            soloImportacion[ruta] = cursor + parte.indexOf(externo);
          } else if (local == origen && externo != origen) {
            return null;
          }
          cursor += parte.length + 1;
        }
        if (nombres.contains(origen)) {
          final pos = inicio + t.indexOf('~');
          final ref = fuente.substring(pos + 1, pos + i[2]!.length - 1);
          if (!RegExp(r'^\.\.?/[\w./-]+$').hasMatch(ref)) return null;
          imports[ruta] = path.posix.normalize(path.posix.join(path.posix.dirname(ruta), ref));
          vinculos++;
        }
      }
      if (vinculos != 1 || (origenLocal && !soloImportacion.containsKey(ruta))) return null;
      dibujos[ruta] = codigo;
    }
    if (modulo == null) return null;
    if (imports.values.any((ruta) => ruta != modulo)) {
      throw const FormatException('La importación apunta a otro módulo.');
    }
    // Un tercer consumidor fuera del alcance necesita revisión de la persona.
    var restante = 8000000;
    for (final ruta in copia.names) {
      if (dibujos.containsKey(ruta) || !RegExp(r'\.[cm]?[jt]sx?$').hasMatch(ruta)) continue;
      final s = copia.contents(ruta);
      restante -= s.length;
      if (restante < 0) return null;
      if (s.contains(origen) && palabra.hasMatch(s)) {
        throw FormatException('Hay otra posible referencia en @$ruta. Revisa el alcance.');
      }
    }
    final salida = <String, String>{};
    for (final e in dibujos.entries) {
      final texto = copia.contents(e.key);
      final pos = soloImportacion[e.key];
      if (pos != null) {
        salida[e.key] = texto.replaceRange(pos, pos + origen.length, destino);
        continue;
      }
      var desde = 0;
      final b = StringBuffer();
      for (final m in palabra.allMatches(e.value)) {
        b.write(texto.substring(desde, m.start));
        b.write(destino);
        desde = m.end;
      }
      b.write(texto.substring(desde));
      salida[e.key] = b.toString();
    }
    return salida;
  }
}
