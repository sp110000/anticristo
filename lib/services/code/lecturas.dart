// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/lecturas.dart
//
// Qué datos de sus parámetros lee cada función. Estropear el programa nuevo enseña
// qué comprueba cada prueba, pero no lo que ya no está: si «a.Inicio < b.Fin ||
// b.Inicio < a.Fin» se queda en «a.Fin > b.Inicio», no hay nada que estropear.
import 'injerto.dart';
import 'mutantes.dart';

abstract final class Lecturas {
  static final _id = RegExp(r'[A-Za-z_]\w*');

  /// Lo que se pregunta a cualquier colección: cambiar de forma de recorrerla no es
  /// perder un dato.
  static const _medidas = {'length', 'size', 'count', 'len', 'isEmpty', 'isNotEmpty'};

  /// Por función, los datos (`b.Fin`) de un parámetro que leía en [antes] y que ya no
  /// lee en [ahora]. Si el parámetro se entrega entero a otra función o se desmonta,
  /// puede leerlos ella: no se dice nada. Con la menor duda, tampoco.
  static Map<String, List<String>> perdidas(String antes, String ahora, String ruta) {
    final python = ruta.endsWith('.py');
    final viejas = Injerto.funciones(antes, python: python),
        nuevas = Injerto.funciones(ahora, python: python);
    final out = <String, List<String>>{};
    for (final MapEntry(key: nombre, value: vieja) in viejas.entries) {
      final nueva = nuevas[nombre];
      if (nueva == null || nueva == vieja) continue;
      final (cabezaV, cuerpoV) = _partes(vieja);
      final (cabezaN, cuerpoN) = _partes(nueva);
      final comunes = _ids(cabezaV).intersection(_ids(cabezaN))..remove(nombre);
      final faltan = <String>[];
      for (final p in comunes) {
        final leia = _lee(cuerpoV, p), lee = _lee(cuerpoN, p);
        if (leia.isEmpty || _entero(cuerpoN, p)) continue;
        faltan.addAll(leia.difference(lee).map((d) => '$p.$d'));
      }
      if (faltan.isNotEmpty) out[nombre] = faltan;
    }
    return out;
  }

  /// La cabecera acaba donde se cierran sus paréntesis; lo demás es el cuerpo.
  static (String, String) _partes(String f) {
    final t = f.split('\n').map(Mutantes.tapado).join('\n');
    var nivel = 0, i = 0, fin = -1;
    for (; i < t.length; i++) {
      final c = t[i];
      if (c == '(') nivel++;
      if (c == ')' && --nivel == 0) fin = i + 1;
      if (nivel == 0 && (c == '{' || c == '\n' || c == ':' && fin > 0 || t.startsWith('=>', i))) break;
    }
    return (t.substring(0, i), t.substring(i));
  }

  static Set<String> _ids(String cabeza) => {for (final m in _id.allMatches(cabeza)) m[0]!};

  static Set<String> _lee(String cuerpo, String p) => {
        for (final m in RegExp('(?<![\\w.])$p\\s*(?:\\?|!)?\\.\\s*([A-Za-z_]\\w*)\\b(?!\\s*\\()').allMatches(cuerpo))
          if (!_medidas.contains(m[1])) m[1]!
      };

  static bool _entero(String cuerpo, String p) =>
      RegExp('(?<![\\w.])$p\\b(?!\\s*(?:\\?|!)?\\.\\s*[A-Za-z_])').hasMatch(cuerpo);
}
