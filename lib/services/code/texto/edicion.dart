// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/texto/edicion.dart
//
// Cambiar un fragmento por otro cuando quien lo pide es un modelo. Portado a
// Dart de OpenCode (packages/core/src/tool/plugin/edit.ts), con licencia MIT:
// Copyright (c) 2025 opencode. Ver assets/licencias/opencode.txt.
//
// Se busca literal; si no está, sin mirar las variantes tipográficas de comillas,
// guiones y espacios; si no, sin los espacios del final de cada línea; y si no,
// sin la sangría, que se recoloca. Los finales de línea del archivo (LF o CRLF)
// se conservan siempre. Si no se encuentra, o está repetido, se dice dónde mirar.

import 'dart:math' as math;

class ResultadoEdicion {
  final String? texto;

  /// Por qué no se ha podido, con las líneas del archivo que ayudan a corregirlo.
  final String motivo;
  const ResultadoEdicion.hecho(String this.texto) : motivo = '';
  const ResultadoEdicion.fallo(this.motivo) : texto = null;
}

typedef _Sitio = ({int ini, int fin});

abstract final class Edicion {
  static final _simples = RegExp('[‘’‚‛]'), _dobles = RegExp('[“”„‟]');
  static final _guiones = RegExp('[‐‑‒–—―−]');
  static final _espacios = RegExp('[\u00A0\u2002-\u200A\u202F\u205F\u3000]');

  /// Cambia una letra por otra: las posiciones no se mueven.
  static String llano(String s) => s
      .replaceAll(_simples, "'")
      .replaceAll(_dobles, '"')
      .replaceAll(_guiones, '-')
      .replaceAll(_espacios, ' ');

  static ResultadoEdicion aplicar(String fuente, String viejo, String nuevo) {
    if (viejo.trim().isEmpty) return const ResultadoEdicion.fallo('Falta el texto que hay que cambiar.');
    if (viejo == nuevo) return const ResultadoEdicion.fallo('El texto nuevo es igual que el viejo: no cambia nada. En el segundo va la línea ya corregida.');
    final v = fuente.replaceAll('\r\n', '\n');
    final busca = viejo.replaceAll('\r\n', '\n');
    var pone = nuevo.replaceAll('\r\n', '\n');
    var sitios = _literal(v, busca);
    if (sitios.isEmpty) sitios = _literal(llano(v), llano(busca));
    if (sitios.isEmpty) sitios = _porLineas(v, busca, (l) => llano(l.trimRight()));
    if (sitios.isEmpty) {
      sitios = _porLineas(v, busca.replaceAll(RegExp(r'^\s*\n|\s+$'), ''), (l) => llano(l.trim()));
      if (sitios.length == 1) pone = _sangrar(v, sitios.single, pone);
    }
    if (sitios.isEmpty) return ResultadoEdicion.fallo(_pista(v, busca, pone));
    if (sitios.length > 1) return ResultadoEdicion.fallo(_repetido(v, sitios));
    final s = sitios.single;
    final r = v == fuente
        ? v.replaceRange(s.ini, s.fin, pone)
        : _conSaltos(fuente, v, s, pone);
    return r == fuente
        ? const ResultadoEdicion.fallo('El cambio deja el archivo igual que estaba.')
        : ResultadoEdicion.hecho(r);
  }

  /// Por qué no se encuentra [viejo] en [fuente], con lo más parecido que hay.
  static String pista(String fuente, String viejo) =>
      _pista(fuente.replaceAll('\r\n', '\n'), viejo.replaceAll('\r\n', '\n'), '');

  static List<_Sitio> _literal(String t, String b) {
    final out = <_Sitio>[];
    for (var i = t.indexOf(b); i >= 0; i = t.indexOf(b, i + b.length)) {
      out.add((ini: i, fin: i + b.length));
    }
    return out;
  }

  static List<_Sitio> _porLineas(String t, String b, String Function(String) clave) {
    final conSalto = b.endsWith('\n');
    final quiere = (conSalto ? b.substring(0, b.length - 1) : b).split('\n').map(clave).toList();
    final l = t.split('\n');
    final claves = l.map(clave).toList();
    final empieza = <int>[0];
    for (final x in l) {
      empieza.add(empieza.last + x.length + 1);
    }
    final out = <_Sitio>[];
    for (var i = 0; i + quiere.length <= l.length; i++) {
      var k = 0;
      while (k < quiere.length && claves[i + k] == quiere[k]) {
        k++;
      }
      if (k < quiere.length) continue;
      final u = i + quiere.length - 1;
      if (conSalto && u == l.length - 1) continue;
      out.add((ini: empieza[i], fin: conSalto ? empieza[u + 1] : empieza[u] + l[u].length));
      i = u;
    }
    return out;
  }

  static String _sangria(String l) => l.substring(0, l.length - l.trimLeft().length);

  /// [pone] con la sangría que tiene en el archivo el sitio que sustituye.
  static String _sangrar(String t, _Sitio s, String pone) {
    final nuevas = pone.replaceAll(RegExp(r'^\n+|\s+$'), '').split('\n');
    final quita = _sangria(nuevas.first), va = _sangria(t.substring(s.ini, s.fin));
    return [
      for (final l in nuevas)
        l.trim().isEmpty ? '' : va + (l.startsWith(quita) ? l.substring(quita.length) : l.trimLeft())
    ].join('\n');
  }

  /// Vuelve a poner los `\r\n`: cada línea conservada sigue con su final, y las
  /// nuevas llevan el más usado en el archivo.
  static String _conSaltos(String fuente, String v, _Sitio s, String pone) {
    final saltos = [for (final m in RegExp(r'\r?\n').allMatches(fuente)) m[0]!];
    final crlf = saltos.where((x) => x.length == 2).length;
    final comun = crlf * 2 >= saltos.length ? '\r\n' : '\n';
    int cuantos(String x) => '\n'.allMatches(x).length;
    final antes = cuantos(v.substring(0, s.ini)), dentro = cuantos(v.substring(s.ini, s.fin));
    final nuevos = cuantos(pone);
    final region = saltos.sublist(antes, antes + dentro);
    final uno = region.isEmpty || region.every((x) => x == region.first);
    final finales = [
      ...saltos.take(antes),
      for (var i = 0; i < nuevos; i++)
        uno ? (region.isEmpty ? comun : region.first) : i < dentro ? region[i] : comun,
      ...saltos.skip(antes + dentro),
    ];
    final l = v.replaceRange(s.ini, s.fin, pone).split('\n');
    final b = StringBuffer();
    for (var i = 0; i < l.length; i++) {
      b.write(l[i]);
      if (i < finales.length) b.write(finales[i]);
    }
    return b.toString();
  }

  static const _maxPista = 12, _largo = 160;
  static String _recorte(String l) => l.length > _largo ? '${l.substring(0, _largo)}…' : l;

  static String _repetido(String v, List<_Sitio> sitios) {
    final l = v.split('\n');
    final donde = [
      for (final s in sitios.take(5))
        () {
          // Un fragmento que empieza por un salto señala la línea siguiente.
          var i = s.ini;
          while (i < s.fin - 1 && v[i] == '\n') {
            i++;
          }
          final n = '\n'.allMatches(v.substring(0, i)).length;
          return '${n + 1}: ${_recorte(l[n].trim())}';
        }()
    ];
    return 'Ese texto está ${sitios.length} veces: copia también alguna línea de alrededor para que '
        'solo haya una.\n${donde.join('\n')}${sitios.length > 5 ? '\n…' : ''}';
  }

  static String _pista(String v, String busca, String pone) {
    if (pone.trim().length >= 20 && llano(v).contains(llano(pone))) {
      // «Parece hecho» era lo que se decía antes, y un modelo pequeño daba por
      // arreglado un archivo que seguía mal.
      return 'El archivo ya tiene tu texto nuevo y no tiene el viejo, así que no ha cambiado nada. '
          'Si algo sigue fallando, la línea que hay que cambiar es otra.';
    }
    const no = 'Ese texto no está en el archivo.';
    String clave(String l) => llano(l).replaceAll(RegExp(r'\s+'), ' ').trim();
    final l = v.split('\n').map(clave).toList();
    final b = busca.split('\n').map(clave).toList();
    final dice = RegExp(r'[\p{L}\p{N}]', unicode: true);
    final donde = <String, List<int>>{};
    for (var i = 0; i < l.length; i++) {
      if (dice.hasMatch(l[i])) (donde[l[i]] ??= []).add(i);
    }
    // Cada línea reconocida vota dónde empezaría el fragmento; manda la mayoría.
    final votos = <int, int>{};
    var cuentan = 0;
    for (var k = 0; k < b.length; k++) {
      if (!dice.hasMatch(b[k])) continue;
      cuentan++;
      for (final i in donde[b[k]] ?? const <int>[]) {
        votos[i - k] = (votos[i - k] ?? 0) + 1;
      }
    }
    int? desde;
    var hasta = 0;
    if (votos.isNotEmpty) {
      final m = votos.entries.reduce((a, e) => e.value > a.value ? e : a);
      if (m.value * 2 >= cuentan) {
        final p = b.indexWhere((x) => x.isNotEmpty), u = b.lastIndexWhere((x) => x.isNotEmpty);
        desde = math.max(0, m.key + p);
        hasta = math.min(l.length, m.key + u + 1);
        if (hasta - desde > _maxPista) {
          // Centrado en la primera línea que no coincide.
          var k = p;
          while (k < u && m.key + k >= 0 && m.key + k < l.length && l[m.key + k] == b[k]) {
            k++;
          }
          desde = math.max(desde, math.min(m.key + k - 3, hasta - _maxPista));
          hasta = desde + _maxPista;
        }
      }
    }
    if (desde == null) {
      final b2 = b.where((x) => x.isNotEmpty).toList();
      if (b2.isEmpty || b2.length > 3) return no;
      final aguja = b2.join(' ');
      if (aguja.length < 6 || aguja.length > 400 || !dice.hasMatch(aguja)) return no;
      final pares = _pares(aguja);
      var mejor = 0.6;
      for (var i = 0; i + b2.length <= l.length && i < 20000; i++) {
        final c = l.sublist(i, i + b2.length).join(' ').trim();
        if (c.length < aguja.length * 0.4 || c.length > aguja.length * 2.5) continue;
        final s = _dice(pares, aguja.length - 1, c);
        if (s > mejor) {
          mejor = s;
          desde = i;
          hasta = i + b2.length;
        }
      }
    }
    if (desde == null || desde >= hasta) return no;
    final reales = v.split('\n');
    return '$no Lo más parecido:\n'
        '${[for (var i = desde; i < hasta; i++) '${i + 1}: ${_recorte(reales[i])}'].join('\n')}';
  }

  static Map<String, int> _pares(String s) {
    final out = <String, int>{};
    for (var i = 0; i + 1 < s.length; i++) {
      final p = s.substring(i, i + 2);
      out[p] = (out[p] ?? 0) + 1;
    }
    return out;
  }

  /// Coeficiente de Dice sobre pares de letras: 1 es el mismo texto.
  static double _dice(Map<String, int> a, int n, String otro) {
    final m = otro.length - 1;
    if (n <= 0 || m <= 0) return 0;
    var comunes = 0;
    _pares(otro).forEach((p, k) => comunes += math.min(k, a[p] ?? 0));
    return 2 * comunes / (n + m);
  }
}
