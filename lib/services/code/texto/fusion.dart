// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/texto/fusion.dart
//
// Unión a tres de un archivo que han cambiado dos a la vez. El agrupado de los
// cambios es el del editor de fusiones de Visual Studio Code
// (mergeEditor/browser/model/mapping.ts), portado a Dart. Licencia MIT:
// Copyright (c) Microsoft Corporation. Ver assets/licencias/vscode.txt.

import 'diferencias.dart';

/// Donde los dos han cambiado lo mismo de forma distinta.
class Choque {
  /// Primera línea en el texto de partida (base 1).
  final int linea;
  final List<String> mio, suyo;
  const Choque(this.linea, this.mio, this.suyo);
}

abstract final class Fusion {
  /// [mio] y [suyo] salen de [base]. Los choques se resuelven con lo mío y se
  /// devuelven: quien llama decide si eso vale.
  static ({String texto, List<Choque> choques}) unir(String base, String mio, String suyo) {
    if (mio == suyo || suyo == base) return (texto: mio, choques: const []);
    if (mio == base) return (texto: suyo, choques: const []);
    // Con separadores incluidos: el salto final es una diferencia más.
    final b = base.split('\n'), m = mio.split('\n'), s = suyo.split('\n');
    final dm = Diferencias.calcular(b, m), ds = Diferencias.calcular(b, s);
    final out = <String>[];
    final choques = <Choque>[];
    var pos = 0, i = 0, j = 0;
    var saltoM = 0, saltoS = 0; // cuánto va desplazado cada texto respecto a la base
    while (i < dm.length || j < ds.length) {
      final desdeI = i, desdeJ = j;
      var ini = 0, fin = -1;
      // Los cambios que se solapan o se tocan se resuelven juntos.
      while (true) {
        final mia = i < dm.length && (j >= ds.length || dm[i].a0 <= ds[j].a0);
        final t = mia ? dm[i] : j < ds.length ? ds[j] : null;
        if (t == null || fin >= 0 && t.a0 > fin) break;
        if (fin < 0) ini = t.a0;
        if (t.a1 > fin) fin = t.a1;
        mia ? i++ : j++;
      }
      out.addAll(b.sublist(pos, ini));
      List<String> lado(List<String> l, List<Tramo> d, int desde, int hasta, int salto) {
        var nuevo = salto;
        for (final t in d.sublist(desde, hasta)) {
          nuevo += t.pone - t.quita;
        }
        return l.sublist(ini + salto, fin + nuevo);
      }

      final lm = lado(m, dm, desdeI, i, saltoM), ls = lado(s, ds, desdeJ, j, saltoS);
      saltoM += (lm.length - (fin - ini));
      saltoS += (ls.length - (fin - ini));
      if (i == desdeI) {
        out.addAll(ls);
      } else {
        out.addAll(lm);
        if (j != desdeJ && !_iguales(lm, ls)) choques.add(Choque(ini + 1, lm, ls));
      }
      pos = fin;
    }
    out.addAll(b.sublist(pos));
    return (texto: out.join('\n'), choques: choques);
  }

  static bool _iguales(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
