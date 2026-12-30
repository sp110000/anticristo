// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/orden_archivo.dart
//
// «Borra src/viejo.js» o «mueve a.js a lib/» no necesitan un modelo: dicen
// exactamente qué hacer y se comprueba mirando los archivos.

class OrdenArchivo {
  final String de;

  /// Adónde va; `null` si se borra.
  final String? a;
  const OrdenArchivo(this.de, [this.a]);

  Map<String, dynamic> get accion => a == null
      ? {'tool': 'delete', 'file': de} : {'tool': 'move', 'file': de, 'to': a};
  bool hecha(Iterable<String> nombres) => !nombres.contains(de) && (a == null || nombres.contains(a));
  String get texto => a == null ? 'borrado $de' : '$de ahora es $a';

  static const _cita = r'''["'`«]?((?:[\w.@-]+/)*[\w@-][\w.@-]*\.[A-Za-z]\w{0,9})["'`»]?''';
  static const _cosa = r'(?:(?:el|la|los|the)\s+)?(?:(?:archivo|fichero|m[oó]dulo|file|module)\s+)?';
  static final _borra = RegExp('^(?:por favor,?\\s+)?(?:borra|borrar|elimina|eliminar|suprime|quita|delete|remove)\\s+$_cosa$_cita\$',
      caseSensitive: false);
  static final _mueve = RegExp(
      '^(?:por favor,?\\s+)?(?:mueve|mover|renombra|renombrar|traslada|move|rename)\\s+$_cosa$_cita\\s+(?:a|como|por|hacia|to|as|→|->)\\s+'
      '$_cosa(?:carpeta\\s+)?'
      r'''["'`«]?((?:[\w.@-]+/)*[\w.@-]*/?)["'`»]?$''',
      caseSensitive: false);

  /// La orden que da [exigencia] entera, o `null` si pide otra cosa, sobra algo o no
  /// está claro de qué archivo habla.
  static OrdenArchivo? leer(String exigencia, Iterable<String> nombres) {
    // `Contraste.requisitos` añade la frase entera a los trozos cortos.
    final t = exigencia.split('» (en «').first.trim();
    String? cual(String x) {
      if (nombres.contains(x)) return x;
      final l = x.contains('/') ? const <String>[] : [for (final n in nombres) if (n.endsWith('/$x')) n];
      return l.length == 1 ? l.single : null;
    }

    if (_borra.firstMatch(t) case final m?) {
      final de = cual(m[1]!);
      return de == null ? null : OrdenArchivo(de);
    }
    final m = _mueve.firstMatch(t);
    final de = m == null ? null : cual(m[1]!);
    if (m == null || de == null || m[2]!.isEmpty) return null;
    final base = de.split('/').last, dir = de.contains('/') ? de.substring(0, de.lastIndexOf('/') + 1) : '';
    var a = m[2]!;
    final carpeta = a.endsWith('/') || nombres.any((n) => n.startsWith('$a/'));
    if (carpeta) {
      a = '${a.replaceFirst(RegExp(r'/$'), '')}/$base';
    } else if (!a.split('/').last.contains('.')) {
      return null; // «mueve a.js a utilidades»: ¿carpeta o nombre?
    } else if (!a.contains('/')) {
      a = '$dir$a';
    }
    return a == de || nombres.contains(a) ? null : OrdenArchivo(de, a);
  }
}
