// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/permisos.dart
//
// Qué deja tocar el encargo de lo que está protegido. Lo decide lo que ha escrito
// la persona, nunca el modelo.

import 'repository.dart';

abstract final class Permisos {
  static const _editar = r'actuali[cz]\w*|cambi\w*|modific\w*|edit\w*|reescrib\w*|ampl[ií]\w*|complet\w*|'
      r'añad\w*|agreg\w*|pon|quit\w*|elimin\w*|borr\w*|renombr\w*|muev\w*|mover|mové|sub[ei]|'
      r'update|change|modify|rewrite|extend|add|remove|delete|rename|move|bump';
  static final _verbo = RegExp('(?<![\\p{L}\\p{N}_.])(?:$_editar)(?![\\p{L}\\p{N}_])', caseSensitive: false, unicode: true);

  // «cambia suma.js para que pase test/suma.test.js» nombra la prueba como meta,
  // no como algo que cambiar.
  static final _meta = RegExp(
      r'(?<![\p{L}\p{N}])(?:pas[ae]n?|pasar|seg[uú]n|que|para|sin|no|contra|con|usando|'
      r'mira\w*|l[eé]e\w*|passe?s?|passing|so|that|until|without|not|never|using|with|from|like|como|per)(?![\p{L}\p{N}])',
      caseSensitive: false, unicode: true);
  static final _archivo = RegExp(r'[\w-]+\.[A-Za-z]\w{0,9}(?![\w(])');

  /// Archivos protegidos que [encargo] manda cambiar por su nombre.
  static Set<String> deEncargo(String encargo, Iterable<String> rutas) {
    final out = <String>{};
    final nombres = <String, List<String>>{};
    for (final r in rutas) {
      if (!Proteccion.vedadoAlAgente(r) || Proteccion.esGenerado(r)) continue;
      nombres.putIfAbsent(r, () => []).add(r);
      final base = r.split('/').last;
      if (base != r) nombres.putIfAbsent(base, () => []).add(r);
    }
    for (final e in nombres.entries) {
      if (e.value.length != 1) continue; // dos archivos se llaman igual
      final cita = RegExp('(?<![\\w./-])${RegExp.escape(e.key)}(?![\\w/-]|\\.\\w)');
      for (final m in cita.allMatches(encargo)) {
        final frase = encargo.substring(0, m.start).split(RegExp(r'\n|[.;:!?](?=\s)')).last;
        final v = _verbo.allMatches(frase).lastOrNull;
        if (v == null) continue;
        final antes = frase.substring(0, v.start).trimRight();
        final medio = frase.substring(v.end);
        if (RegExp(r'(?:^|\s)(?:no|sin|nunca|never|not|without)$', caseSensitive: false).hasMatch(antes) ||
            medio.trim().split(RegExp(r'\s+')).length > 8 ||
            _meta.hasMatch(medio) ||
            _archivo.allMatches(medio).any((x) => !Proteccion.vedadoAlAgente(x[0]!))) {
          continue;
        }
        out.addAll(e.value);
      }
    }
    return out;
  }

  static final _borrar = RegExp(
      r'(?<![\p{L}])(?:borr|elimin|quit|suprim|delete|remove)\p{L}*', caseSensitive: false, unicode: true);
  static final _mover = RegExp(
      r'(?<![\p{L}])(?:muev|mover|mové|renombr|traslad|move|rename)\p{L}*', caseSensitive: false, unicode: true);
  static final _cosa = RegExp(
      r'\b(?:archivos?|ficheros?|carpetas?|m[oó]dulos?|files?|folders?|modules?)\b|[\w-]+\.[A-Za-z]\w{0,9}\b(?!\()',
      caseSensitive: false);

  /// ¿Habla de borrar o de mover archivos? Solo entonces existen esas acciones.
  static bool borra(String encargo) => _borrar.hasMatch(encargo) && _cosa.hasMatch(encargo);
  static bool mueve(String encargo) => _mover.hasMatch(encargo) && _cosa.hasMatch(encargo);
}
