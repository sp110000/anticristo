// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/accion_modelo.dart
//
// Convierte la respuesta de un modelo en acciones tipadas. Los modelos
// pequeños no tienen llamadas nativas a herramientas fiables: envuelven el
// JSON en ```json, piensan en voz alta, meten saltos de línea sin escapar
// dentro de las cadenas o ponen el código en un bloque aparte. Aquí se admite
// todo eso, pero el resultado es siempre un objeto JSON validado o `null`:
// ningún texto libre llega a ejecutarse.

import 'dart:convert';
import 'dart:math' as math;

import 'texto/parche_codex.dart';

class AccionModelo {
  static final _pensamiento = RegExp(
      r'<think>[\s\S]*?</think>|<\|channel>[\s\S]*?<channel\|>');
  static final _imitada =
      RegExp(r'^write ([\w./-]+\.\w+) ?(?:→|->|:)?[ \t]*\n(?=```)', multiLine: true);
  static final _bloque = RegExp(r'```[^\n`]*\n([\s\S]*?)\n?```');

  /// Texto visible, sin el razonamiento interno del modelo.
  static String sinPensar(String texto) {
    final limpio = texto.replaceAll(_pensamiento, '');
    // Un razonamiento que se cortó antes de cerrarse no es respuesta.
    final abierto = limpio.indexOf('<think>');
    return (abierto < 0 ? limpio : limpio.substring(0, abierto)).trim();
  }

  static final _consulta = RegExp(
      r'^\s*\{\s*"tool"\s*:\s*"(?:read|search|refs|map|list|git|document)"[^{}]*\}',
      multiLine: true);
  static final _final = RegExp(
      r'^\s*\{\s*"final"\s*:\s*"(?:[^"\\]|\\.)*"\s*\}', multiLine: true);

  // Una respuesta final autónoma ya está completa. No interrumpir una
  // escritura, un bloque de código o una cadena JSON con llaves internas.
  static bool finalCompleto(String texto) {
    final t = texto.trim();
    if (!t.startsWith('{') || !t.endsWith('}')) return false;
    return _final.matchAsPrefix(t)?.end == t.length;
  }

  /// No hace falta seguir generando: ya terminó, está en bucle o ha pedido
  /// consultas cuyo resultado no puede conocer (lo que siga es inventado).
  static bool basta(String texto) {
    if (texto.contains('<think>') && !texto.contains('</think>')) {
      return seRepite(texto);
    }
    return _final.hasMatch(texto) ||
        _consulta.allMatches(texto).take(2).length == 2 ||
        seRepite(texto);
  }

  /// El modelo ha entrado en bucle: el final de [texto] ya ha salido varias
  /// veces seguidas. Seguir generando solo gasta batería.
  static bool seRepite(String texto) {
    if (texto.length < 600) return false;
    for (final n in const [24, 60, 150]) {
      final veces = n == 24 ? 12 : n == 60 ? 7 : 4;
      // Periodo: distancia a la aparición anterior del mismo final.
      final cola = texto.substring(texto.length - n);
      if (cola.trim().isEmpty) return texto.length - texto.trimRight().length > 200;
      final previo = texto.lastIndexOf(cola, texto.length - n - 1);
      if (previo < 0) continue;
      final paso = texto.length - n - previo;
      final k = math.max(veces, 240 ~/ paso);
      if (paso * k > texto.length) continue;
      if (texto.endsWith(texto.substring(texto.length - paso) * k)) return true;
    }
    return false;
  }

  /// Las acciones de un parche de Codex. Uno que no se entiende sigue siendo una
  /// acción: así el modelo se entera de qué línea está mal.
  static List<Map<String, dynamic>> _deParche(String parche) {
    try {
      return [
        for (final p in ParcheCodex.leer(parche))
          ...switch (p) {
            CreaArchivo(:final ruta, :final texto) => [
                {'tool': 'write', 'file': ruta, 'content': texto}
              ],
            BorraArchivo(:final ruta) => [
                {'tool': 'delete', 'file': ruta}
              ],
            CambiaArchivo(:final ruta, :final mueveA, :final trozos) => [
                if (trozos.isNotEmpty) {'tool': 'patch', 'file': ruta, 'trozos': trozos},
                if (mueveA != null) {'tool': 'move', 'file': ruta, 'to': mueveA},
              ],
          }
      ];
    } on FormatException catch (e) {
      return [
        {'tool': 'patch', 'error': e.message}
      ];
    }
  }

  /// Falta el final: un bloque ``` abierto o una acción sin su código.
  static bool incompleta(String texto) {
    final t = sinPensar(texto);
    if (t.lastIndexOf(ParcheCodex.inicio) > t.lastIndexOf(ParcheCodex.fin)) return true;
    if (RegExp(r'^```', multiLine: true).allMatches(t).length.isOdd) return true;
    final a = leerTodas(t).lastOrNull;
    return a != null && _sinCodigo(a);
  }

  static bool _sinCodigo(Map<String, dynamic> a) =>
      a['tool'] == 'write' && a['content'] is! String ||
      a['tool'] == 'replace' && (a['old'] is! String || a['new'] is! String);

  /// Las acciones que llegaron enteras y el archivo de la que se cortó.
  static (List<Map<String, dynamic>>, String?) enteras(List<Map<String, dynamic>> l) =>
      l.isNotEmpty && _sinCodigo(l.last)
          ? (l.sublist(0, l.length - 1), '${l.last['file'] ?? ''}')
          : (l, null);

  /// Primera acción de [texto], o `null` si no hay ningún objeto JSON válido.
  static Map<String, dynamic>? leer(String texto) =>
      leerTodas(texto, max: 1).firstOrNull;

  /// Acciones de [texto] en orden, cada una validada por separado.
  static List<Map<String, dynamic>> leerTodas(String texto, {int max = 12}) {
    // Un modelo pequeño imita las notas («write ruta →») en vez del JSON.
    var limpio = sinPensar(texto).replaceAllMapped(_imitada,
        (m) => '{"tool":"write","file":"${m[1]}"}\n');
    final out = <Map<String, dynamic>>[];
    // Fuera del texto antes de buscar JSON: el código de un parche tiene llaves.
    for (final p in ParcheCodex.buscar(limpio).toList()) {
      out.addAll(_deParche(p));
      limpio = limpio.replaceFirst(p, '');
    }
    if (out.length >= max) return out.sublist(0, max);
    var ini = limpio.indexOf('{');
    while (ini >= 0 && out.length < max) {
      final fin = _cierre(limpio, ini);
      if (fin < 0) break;
      final objeto = _objeto(limpio.substring(ini, fin + 1));
      if (objeto == null ||
          (objeto['tool'] is! String && objeto['final'] is! String)) {
        ini = limpio.indexOf('{', ini + 1);
        continue;
      }
      final (accion, sigue) = _conBloques(objeto, limpio, fin + 1);
      out.add(accion);
      ini = limpio.indexOf('{', sigue);
    }
    return out;
  }

  /// [texto] es una orden, bien o mal escrita: nunca el código de un archivo.
  static bool esOrden(String texto) => _orden.hasMatch(texto);
  static final _orden = RegExp(r'^\s*[{\[(]?\s*"(tool|final)"\s*:');

  /// Contenido del bloque de código más largo, o `null`.
  static String? bloque(String texto) {
    String? mejor;
    for (final m in _bloque.allMatches(sinPensar(texto))) {
      if (mejor == null || m[1]!.length > mejor.length) mejor = m[1];
    }
    return mejor == null || mejor.trim().isEmpty ? null : '$mejor\n';
  }

  /// `write` y `replace` pueden llevar el código en bloques ``` debajo: así el
  /// modelo no tiene que escaparlo dentro de una cadena JSON. Devuelve también
  /// dónde seguir leyendo.
  static (Map<String, dynamic>, int) _conBloques(
      Map<String, dynamic> a, String s, int desde) {
    final cuantos = a['tool'] == 'write' && a['content'] is! String
        ? 1
        : a['tool'] == 'replace' && a['old'] is! String
            ? 2
            : 0;
    if (cuantos == 0) return (a, desde);
    // Un ``` suelto antes del bloque cierra el que envolvía al JSON.
    var pos = desde;
    final cierre = RegExp(r'^\s*```[ \t]*\n(?=\s*```)').firstMatch(s.substring(pos));
    if (cierre != null) pos += cierre.end;
    final siguiente = RegExp(r'\{\s*"(tool|final)"').firstMatch(s.substring(pos));
    // Solo cuentan los bloques que hay antes de la acción siguiente.
    final bloques = _bloque
        .allMatches(s, pos)
        .takeWhile((m) => siguiente == null || m.start < pos + siguiente.start)
        .take(cuantos)
        .toList();
    if (bloques.isEmpty) return (a, desde);
    // Una sustitución truncada no autoriza reescribir el fichero.
    if (bloques.length < cuantos) return (a, bloques.last.end);
    return cuantos == 1
        ? ({...a, 'content': '${bloques[0][1]}\n'}, bloques[0].end)
        : ({...a, 'old': bloques[0][1], 'new': bloques[1][1]}, bloques[1].end);
  }

  /// Índice de la llave que cierra la de [ini], sin contar las que van dentro
  /// de cadenas; -1 si la respuesta se cortó.
  static int _cierre(String s, int ini) {
    var nivel = 0;
    var cadena = false;
    for (var i = ini; i < s.length; i++) {
      final c = s[i];
      if (cadena) {
        if (c == r'\') {
          i++;
        } else if (c == '"') {
          cadena = false;
        }
      } else if (c == '"') {
        cadena = true;
      } else if (c == '{') {
        nivel++;
      } else if (c == '}' && --nivel == 0) {
        return i;
      }
    }
    return -1;
  }

  static Map<String, dynamic>? _objeto(String s) {
    for (final intento in [s, _escaparControles(s)]) {
      try {
        final v = jsonDecode(intento);
        return v is Map<String, dynamic> ? v : null;
      } on FormatException {
        continue;
      }
    }
    return null;
  }

  /// Escapa los saltos de línea y tabuladores que el modelo dejó tal cual
  /// dentro de las cadenas.
  static String _escaparControles(String s) {
    final b = StringBuffer();
    var cadena = false;
    for (var i = 0; i < s.length; i++) {
      final c = s[i];
      if (cadena && c == r'\' && i + 1 < s.length) {
        b
          ..write(c)
          ..write(s[++i]);
        continue;
      }
      if (c == '"') cadena = !cadena;
      b.write(!cadena
          ? c
          : switch (c) { '\n' => r'\n', '\r' => r'\r', '\t' => r'\t', _ => c });
    }
    return b.toString();
  }
}
