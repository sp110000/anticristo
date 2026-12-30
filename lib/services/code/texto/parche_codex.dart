// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/texto/parche_codex.dart
//
// El formato «*** Begin Patch» de Codex, que es el que escriben gpt-oss y otros
// modelos entrenados para programar aunque se les pida otra cosa. Lectura y
// colocación portadas a Dart de OpenCode (packages/util/src/patch.ts), con
// licencia MIT: Copyright (c) 2025 opencode. Ver assets/licencias/opencode.txt.

import 'edicion.dart';

class TrozoParche {
  final List<String> quita = [], pone = [];

  /// Línea (`@@ clase Foo`) detrás de la que hay que buscar.
  final String? contexto;
  bool alFinal = false;
  TrozoParche(this.contexto);
  bool get vacio => quita.isEmpty && pone.isEmpty;
}

sealed class ParteParche {
  final String ruta;
  const ParteParche(this.ruta);
}

class CreaArchivo extends ParteParche {
  final String texto;
  const CreaArchivo(super.ruta, this.texto);
}

class BorraArchivo extends ParteParche {
  const BorraArchivo(super.ruta);
}

class CambiaArchivo extends ParteParche {
  final String? mueveA;
  final List<TrozoParche> trozos;
  const CambiaArchivo(super.ruta, this.mueveA, this.trozos);
}

abstract final class ParcheCodex {
  static const inicio = '*** Begin Patch', fin = '*** End Patch';
  static final _bloque =
      RegExp(r'^[ \t]*\*\*\* Begin Patch[ \t]*\r?\n[\s\S]*?^[ \t]*\*\*\* End Patch[ \t]*$', multiLine: true);

  /// Los parches que hay en [texto], en orden.
  static Iterable<String> buscar(String texto) => _bloque.allMatches(texto).map((m) => m[0]!);

  static bool _limite(String l) =>
      l == fin || l.startsWith('*** Add File: ') || l.startsWith('*** Delete File: ') ||
      l.startsWith('*** Update File: ');

  /// Lanza [FormatException] con la línea que no se entiende.
  static List<ParteParche> leer(String parche) {
    final l = parche.trim().split('\n').map((x) => x.endsWith('\r') ? x.substring(0, x.length - 1) : x).toList();
    if (l.first.trim() != inicio) throw const FormatException('El parche empieza por «$inicio».');
    if (l.length < 2 || l.last.trim() != fin) throw const FormatException('El parche acaba en «$fin».');
    final ultimo = l.length - 1;
    Never mal(int i, String que) => throw FormatException('Línea ${i + 1} del parche: $que');
    final out = <ParteParche>[];
    var i = 1;
    while (i < ultimo) {
      final c = l[i].trim();
      if (c.isEmpty || i == 1 && c.startsWith('*** Environment ID:')) {
        i++;
      } else if (c.startsWith('*** Add File: ')) {
        final ruta = c.substring(14).trim(), b = StringBuffer();
        for (i++; i < ultimo && !_limite(l[i].trim()); i++) {
          if (!l[i].startsWith('+')) mal(i, 'en un archivo nuevo todas empiezan por «+».');
          b.write('${l[i].substring(1)}\n');
        }
        out.add(CreaArchivo(ruta, b.toString()));
      } else if (c.startsWith('*** Delete File: ')) {
        out.add(BorraArchivo(c.substring(17).trim()));
        i++;
      } else if (c.startsWith('*** Update File: ')) {
        final ruta = c.substring(17).trim(), cabecera = i++;
        String? mueve;
        if (i < ultimo && l[i].startsWith('*** Move to:')) {
          mueve = l[i++].substring(12).trim();
          if (mueve.isEmpty) mal(i - 1, 'falta a dónde se mueve $ruta.');
        }
        final trozos = <TrozoParche>[];
        for (; i < ultimo && !_limite(l[i].trimRight()); i++) {
          final x = l[i], t = x.trimRight();
          if (t == '*** End of File') {
            trozos.lastOrNull?.alFinal = true;
          } else if (t == '@@' || t.startsWith('@@ ')) {
            if (trozos.lastOrNull?.vacio ?? false) trozos.removeLast();
            trozos.add(TrozoParche(t == '@@' ? null : t.substring(3)));
          } else {
            if (trozos.isEmpty || trozos.last.alFinal && x.isNotEmpty) trozos.add(TrozoParche(null));
            final h = trozos.last;
            if (h.alFinal) continue;
            switch (x.isEmpty ? ' ' : x[0]) {
              case ' ':
                final s = x.isEmpty ? '' : x.substring(1);
                h.quita.add(s);
                h.pone.add(s);
              case '-':
                h.quita.add(x.substring(1));
              case '+':
                h.pone.add(x.substring(1));
              default:
                mal(i, 'empieza por espacio, «+» o «-», y no «$x».');
            }
          }
        }
        trozos.removeWhere((t) => t.vacio);
        if (trozos.isEmpty && mueve == null) mal(cabecera, 'no dice qué cambia de $ruta.');
        out.add(CambiaArchivo(ruta, mueve, trozos));
      } else {
        mal(i, '«$c» no es una orden de parche.');
      }
    }
    if (out.isEmpty) throw const FormatException('El parche está vacío.');
    return out;
  }

  /// [fuente] con los [trozos] puestos. Conserva sus finales de línea.
  static ResultadoEdicion aplicar(String fuente, List<TrozoParche> trozos) {
    final crlf = fuente.contains('\r\n');
    final l = fuente.replaceAll('\r\n', '\n').split('\n');
    final salto = l.last.isEmpty;
    if (salto) l.removeLast();
    final cambios = <(int, int, List<String>)>[];
    var desde = 0;
    for (final t in trozos) {
      if (t.contexto case final c?) {
        final i = _sitio(l, [c], desde, false);
        if (i < 0) return ResultadoEdicion.fallo('No está la línea «$c» que señala el parche.');
        desde = i + 1;
      }
      if (t.quita.isEmpty) {
        // Sin líneas de referencia: detrás del contexto si lo hay, o al final.
        cambios.add((t.contexto == null ? l.length : desde, 0, t.pone));
        continue;
      }
      var quita = t.quita, pone = t.pone;
      var i = _sitio(l, quita, desde, t.alFinal);
      if (i < 0 && quita.length > 1 && quita.last.isEmpty) {
        quita = quita.sublist(0, quita.length - 1);
        if (pone.isNotEmpty && pone.last.isEmpty) pone = pone.sublist(0, pone.length - 1);
        i = _sitio(l, quita, desde, t.alFinal);
      }
      if (i < 0) {
        return ResultadoEdicion.fallo(desde > 0 && _sitio(l, quita, 0, false) >= 0
            ? 'Los trozos del parche no van en el orden del archivo.'
            : Edicion.pista(l.join('\n'), quita.join('\n')));
      }
      cambios.add((i, quita.length, pone));
      desde = i + quita.length;
    }
    for (final (i, n, pone) in cambios.reversed) {
      l.replaceRange(i, i + n, pone);
    }
    final r = '${l.join('\n')}${salto || fuente.isEmpty ? '\n' : ''}';
    final texto = crlf ? r.replaceAll('\n', '\r\n') : r;
    return texto == fuente
        ? const ResultadoEdicion.fallo('El parche deja el archivo igual que estaba.')
        : ResultadoEdicion.hecho(texto);
  }

  static final _iguales = <String Function(String)>[
    (s) => s,
    (s) => s.trimRight(),
    (s) => s.trim(),
    (s) => Edicion.llano(s.trim()),
  ];

  static int _sitio(List<String> l, List<String> b, int desde, bool alFinal) {
    for (final clave in _iguales) {
      for (var i = alFinal ? l.length - b.length : desde; i >= desde && i + b.length <= l.length; i++) {
        var k = 0;
        while (k < b.length && clave(l[i + k]) == clave(b[k])) {
          k++;
        }
        if (k == b.length) return i;
      }
    }
    return -1;
  }
}
