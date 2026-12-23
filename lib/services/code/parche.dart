// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/parche.dart
//
// Fragmentos de un cambio (para aceptarlos o rechazarlos por separado) y
// parches unificados que `git apply` entiende, también con ficheros nuevos.

import 'line_diff.dart';

/// Grupo contiguo de líneas cambiadas, con su posición (base 0) en cada texto.
class Fragmento {
  final int inicioAntes, inicioDespues;
  final List<String> quitadas, anadidas;
  const Fragmento(
      this.inicioAntes, this.inicioDespues, this.quitadas, this.anadidas);
}

class Parche {
  /// Líneas de [s]; un salto final no crea una línea vacía de más.
  static List<String> lineas(String s) {
    if (s.isEmpty) return const [];
    final l = s.split('\n');
    if (l.last.isEmpty) l.removeLast();
    return l;
  }

  static List<Fragmento> fragmentos(String antes, String despues) {
    final out = <Fragmento>[];
    var a = 0, d = 0;
    var menos = <String>[], mas = <String>[];
    void cerrar() {
      if (menos.isEmpty && mas.isEmpty) return;
      out.add(Fragmento(a - menos.length, d - mas.length, menos, mas));
      menos = [];
      mas = [];
    }

    for (final l in LineDiff.calcular(antes, despues, normalizar: false)) {
      switch (l.op) {
        case DiffOp.igual:
          cerrar();
          a++;
          d++;
        case DiffOp.quitada:
          menos.add(l.texto);
          a++;
        case DiffOp.anadida:
          mas.add(l.texto);
          d++;
      }
    }
    cerrar();
    return out;
  }

  /// [despues] con el fragmento número [indice] devuelto a como estaba.
  static String rechazar(String antes, String despues, int indice) {
    final todos = fragmentos(antes, despues);
    final f = todos[indice];
    final l = [...lineas(despues)];
    l.replaceRange(
        f.inicioDespues, f.inicioDespues + f.anadidas.length, f.quitadas);
    if (l.isEmpty) return '';
    // El salto final solo cambia si el fragmento llega al final del fichero.
    final alFinal =
        f.inicioDespues + f.anadidas.length == lineas(despues).length;
    final salto = (alFinal ? antes : despues).endsWith('\n');
    return l.join('\n') + (salto ? '\n' : '');
  }

  /// Parche unificado de los ficheros de [cambios] (ruta → antes, después).
  /// `antes == null` significa fichero nuevo.
  static String unificado(Map<String, (String?, String)> cambios) {
    final b = StringBuffer();
    for (final e in cambios.entries) {
      final (antes, despues) = e.value;
      if (antes == despues) continue;
      b.write(_fichero(e.key, antes, despues));
    }
    return b.toString();
  }

  static String _fichero(String ruta, String? antes, String despues) {
    final b = StringBuffer('diff --git a/$ruta b/$ruta\n');
    if (antes == null) b.write('new file mode 100644\n');
    if (antes == null && despues.isEmpty) return b.toString();
    b
      ..write('--- ${antes == null ? '/dev/null' : 'a/$ruta'}\n')
      ..write('+++ b/$ruta\n');
    final a = lineas(antes ?? ''), d = lineas(despues);
    // Una diferencia solo en el salto final cambia la última línea.
    final saltoA = antes == null || antes.isEmpty || antes.endsWith('\n');
    final saltoD = despues.isEmpty || despues.endsWith('\n');
    var trozos = fragmentos(antes ?? '', despues);
    if (saltoA != saltoD && a.isNotEmpty && d.isNotEmpty) {
      final ultimo = trozos.lastOrNull;
      final cubreFin = ultimo != null &&
          (ultimo.inicioAntes + ultimo.quitadas.length == a.length) &&
          (ultimo.inicioDespues + ultimo.anadidas.length == d.length) &&
          ultimo.quitadas.isNotEmpty &&
          ultimo.anadidas.isNotEmpty;
      if (!cubreFin) {
        // Se añade la última línea común como quitada y puesta.
        if (ultimo != null &&
            ultimo.inicioAntes + ultimo.quitadas.length == a.length) {
          // Inserción o borrado puro pegado al final: absorbe la línea anterior.
          final i = ultimo.inicioAntes - 1, j = ultimo.inicioDespues - 1;
          trozos = [
            ...trozos.take(trozos.length - 1),
            Fragmento(i, j, [a[i], ...ultimo.quitadas],
                [d[j], ...ultimo.anadidas]),
          ];
        } else {
          trozos = [
            ...trozos,
            Fragmento(a.length - 1, d.length - 1, [a.last], [d.last]),
          ];
        }
      }
    }
    const margen = 3;
    var i = 0;
    while (i < trozos.length) {
      var j = i;
      while (j + 1 < trozos.length &&
          trozos[j + 1].inicioAntes -
                  (trozos[j].inicioAntes + trozos[j].quitadas.length) <=
              margen * 2) {
        j++;
      }
      final primero = trozos[i], ultimo = trozos[j];
      final previas =
          primero.inicioAntes < margen ? primero.inicioAntes : margen;
      final finA = ultimo.inicioAntes + ultimo.quitadas.length;
      final posteriores = a.length - finA < margen ? a.length - finA : margen;
      final desdeA = primero.inicioAntes - previas;
      final desdeD = primero.inicioDespues - previas;
      final hastaA = finA + posteriores;
      final hastaD =
          ultimo.inicioDespues + ultimo.anadidas.length + posteriores;
      String rango(int desde, int hasta) =>
          '${hasta == desde ? desde : desde + 1},${hasta - desde}';
      b.write('@@ -${rango(desdeA, hastaA)} +${rango(desdeD, hastaD)} @@\n');
      void linea(String signo, String texto, {bool finA = false, bool finD = false}) {
        b.write('$signo$texto\n');
        if ((finA && !saltoA) || (finD && !saltoD)) {
          b.write('\\ No newline at end of file\n');
        }
      }

      var pa = desdeA;
      for (var k = i; k <= j; k++) {
        final f = trozos[k];
        for (; pa < f.inicioAntes; pa++) {
          linea(' ', a[pa], finA: pa == a.length - 1);
        }
        for (final q in f.quitadas) {
          linea('-', q, finA: pa == a.length - 1);
          pa++;
        }
        for (var n = 0; n < f.anadidas.length; n++) {
          linea('+', f.anadidas[n], finD: f.inicioDespues + n == d.length - 1);
        }
      }
      for (; pa < hastaA; pa++) {
        linea(' ', a[pa], finA: pa == a.length - 1);
      }
      i = j + 1;
    }
    return b.toString();
  }
}
