// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/memoria_proyecto.dart
//
// Lo que Code recuerda de un proyecto entre una tarea y otra. Vive en el equipo
// de la persona, fuera del proyecto, y se puede ver y borrar. La estructura y las
// dependencias se leen del código cada vez; un arreglo solo entra si después de
// aplicarlo pasaron las pruebas que antes fallaban.
import 'dart:convert';

import 'filtro_fuentes.dart';
import 'source_map.dart';

class ErrorResuelto {
  final String firma, archivo, arreglo;
  int veces;
  ErrorResuelto(this.firma, this.archivo, this.arreglo, {this.veces = 1});
  Map<String, dynamic> aJson() => {'f': firma, 'a': archivo, 'd': arreglo, 'n': veces};
}

class MemoriaProyecto {
  static const _tope = 40;
  List<String> dependencias = [];

  /// Carpeta → cuántos archivos de código tiene.
  Map<String, int> carpetas = {};
  final List<String> decisiones, preferencias, pendientes, tareas;
  final List<ErrorResuelto> errores;

  /// Archivo → símbolos («nombre:línea») y archivos que importa.
  Map<String, ({List<String> simbolos, List<String> usa})> indice = {};

  MemoriaProyecto({List<String>? decisiones, List<String>? preferencias, List<String>? pendientes,
      List<String>? tareas, List<ErrorResuelto>? errores})
      : decisiones = decisiones ?? [], preferencias = preferencias ?? [], pendientes = pendientes ?? [],
        tareas = tareas ?? [], errores = errores ?? [];

  /// Un texto que no se entiende da una memoria vacía: no puede impedir trabajar.
  factory MemoriaProyecto.leer(String? texto) {
    if (texto == null || texto.isEmpty) return MemoriaProyecto();
    List<String> l(Object? x) => x is List ? x.whereType<String>().toList() : [];
    try {
      final j = jsonDecode(texto);
      if (j is List) return MemoriaProyecto(tareas: l(j)); // formato de la 1.13
      j as Map;
      final m = MemoriaProyecto(
          decisiones: l(j['decisiones']), preferencias: l(j['preferencias']),
          pendientes: l(j['pendientes']), tareas: l(j['tareas']),
          errores: [
            for (final e in j['errores'] as List? ?? const [])
              if (e is Map && e['f'] is String && e['a'] is String && e['d'] is String)
                ErrorResuelto(e['f'] as String, e['a'] as String, e['d'] as String, veces: (e['n'] as num?)?.toInt() ?? 1)
          ])
        ..dependencias = l(j['dependencias'])
        ..carpetas = {
          for (final e in (j['carpetas'] as Map? ?? const {}).entries)
            if (e.value is num) '${e.key}': (e.value as num).toInt()
        }
        ..indice = {
          for (final e in (j['indice'] as Map? ?? const {}).entries)
            if (e.value is List) '${e.key}': (simbolos: l((e.value as List).first), usa: l((e.value as List).last))
        };
      return m;
    } catch (_) {
      return MemoriaProyecto();
    }
  }

  String json() => jsonEncode({
        'version': 1, 'dependencias': dependencias, 'carpetas': carpetas, 'decisiones': decisiones,
        'preferencias': preferencias, 'pendientes': pendientes, 'tareas': tareas,
        'errores': [for (final e in errores) e.aJson()],
        'indice': {for (final e in indice.entries) e.key: [e.value.simbolos, e.value.usa]},
      });

  /// Nada con pinta de contraseña llega al disco.
  static String? _limpio(String s, int max) {
    final t = s.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (t.isEmpty || FiltroFuentes.contieneSecreto(t)) return null;
    return t.length > max ? '${t.substring(0, max - 1)}…' : t;
  }

  static void _anota(List<String> l, String s, {int max = 300, int tope = _tope}) {
    final t = _limpio(s, max);
    if (t == null) return;
    l..remove(t)..insert(0, t);
    if (l.length > tope) l.removeRange(tope, l.length);
  }

  void decide(String s) => _anota(decisiones, s);
  void prefiere(String s) => _anota(preferencias, s);
  void pendiente(String s) => _anota(pendientes, s);
  void hecho(String tarea) {
    _anota(tareas, tarea);
    pendientes.removeWhere((p) => tarea.startsWith(p) || p.startsWith(tarea));
  }

  static final _gusto = RegExp(
      r'(?:^|[.\n;])\s*((?:siempre|nunca|prefiero|a partir de ahora|de ahora en adelante|no uses nunca|recuerda que)\b[^.\n;]{4,240})',
      caseSensitive: false);

  /// «Siempre con comillas simples» vale también para la próxima tarea.
  void preferenciasDe(String encargo) {
    for (final m in _gusto.allMatches(encargo)) {
      prefiere(m[1]!);
    }
  }

  /// Estructura, dependencias, símbolos y relaciones, leídos de [archivos].
  void indexar(Map<String, String> archivos, {SourceMap? mapa}) {
    final m = (mapa ?? SourceMap())..refresh(archivos);
    final codigo = archivos.keys.where((n) => !RegExp(r'\.(md|txt|json|ya?ml|svg|csv|html?|css|lock)$').hasMatch(n)).toList();
    carpetas = {};
    for (final n in codigo) {
      final p = n.split('/');
      final c = p.length == 1 ? '.' : p.take(p.length > 3 ? 3 : p.length - 1).join('/');
      carpetas[c] = (carpetas[c] ?? 0) + 1;
    }
    dependencias = _dependencias(archivos);
    indice = {
      for (final n in codigo.take(1500))
        n: (simbolos: m.simbolos(n).take(40).toList(), usa: m.usa(n))
    };
  }

  static List<String> _dependencias(Map<String, String> a) {
    final out = <String>{};
    Iterable<String> de(String f, RegExp re) => re.allMatches(a[f] ?? '').map((m) => m[1]!);
    for (final m in RegExp(r'^(?:dev_)?dependencies:[ \t]*\n((?:[ \t#].*\n|\n)*)', multiLine: true).allMatches('${a['pubspec.yaml'] ?? ''}\n')) {
      out.addAll(RegExp(r'^  (\w+):', multiLine: true).allMatches(m[1]!).map((x) => x[1]!));
    }
    if (a['package.json'] case final t?) {
      try {
        final j = jsonDecode(t) as Map;
        for (final k in ['dependencies', 'devDependencies']) {
          out.addAll([for (final d in (j[k] as Map? ?? const {}).keys) '$d']);
        }
      } catch (_) {/* a medio escribir */}
    }
    out
      ..addAll(de('requirements.txt', RegExp(r'^([A-Za-z][\w.-]*)', multiLine: true)))
      ..addAll(de('go.mod', RegExp(r'^\s*(?:require\s+)?([\w.-]+\.[\w.-]+/\S+)\s+v', multiLine: true)));
    final cargo = RegExp(r'\[dependencies\]\n([^\[]*)').firstMatch(a['Cargo.toml'] ?? '')?[1] ?? '';
    out.addAll(RegExp(r'^([\w-]+)\s*=', multiLine: true).allMatches(cargo).map((m) => m[1]!));
    return out.take(80).toList();
  }

  static final _ruido = RegExp(r'''0x[0-9a-f]+|\d+([.,:]\d+)*|/tmp/\S+|/work/|'[^'\n]{0,60}'|"[^"\n]{0,60}"|\bexit=\S+''', caseSensitive: false);

  /// Lo que identifica un fallo sin líneas, números ni datos: el mismo fallo en
  /// otro momento da la misma firma.
  static String firma(String salida) {
    final l = salida.split('\n').firstWhere(
        (l) => RegExp(r'(error|exception|assert|panic|expected|undefined|cannot|not found|failed|no se)', caseSensitive: false).hasMatch(l) &&
            !RegExp(r'^\s*(PRUEBAS|Ran|exit=)').hasMatch(l),
        orElse: () => '');
    final f = l.replaceAll(_ruido, '#').replaceAll(RegExp(r'\s+'), ' ').trim();
    return f.length > 160 ? f.substring(0, 160) : f;
  }

  /// [salida] fallaba, se aplicó [parche] y pasó todo: eso es saber algo.
  void aprende(String salida, String archivo, String parche) {
    final f = firma(salida);
    if (f.length < 12 || FiltroFuentes.contieneSecreto(parche)) return;
    final lineas = parche.split('\n').where((l) => RegExp(r'^[-+](?![-+])').hasMatch(l) && l.trim().length > 1).take(12).join('\n');
    if (lineas.isEmpty) return;
    final ya = errores.indexWhere((e) => e.firma == f);
    final n = ya < 0 ? 1 : errores.removeAt(ya).veces + 1;
    errores.insert(0, ErrorResuelto(f, archivo, lineas.length > 900 ? lineas.substring(0, 900) : lineas, veces: n));
    if (errores.length > _tope) errores.removeLast();
  }

  ErrorResuelto? conocido(String salida) {
    final f = firma(salida);
    return f.length < 12 ? null : errores.where((e) => e.firma == f).firstOrNull;
  }

  // Prioriza coincidencias con rutas, nombres y términos. En un empate gana
  // el recuerdo más reciente de la categoría. No requiere embeddings.
  static Set<String> _terminos(String texto) {
    const comunes = {'para','con','que','del','los','las','una','por','sin',
      'este','esta','como','desde','archivo','archivos','the','and','src'};
    return RegExp(r'[a-z0-9áéíóúñü_]{3,}')
        .allMatches(texto.toLowerCase()).map((m) => m[0]!)
        .where((t) => !comunes.contains(t)).toSet();
  }

  String relevante(String objetivo, int max) {
    if (max <= 0) return '';
    final palabras = _terminos(objetivo);
    final candidatos = <({int puntos, int orden, String texto})>[];
    final vistos = <String>{};
    void grupo(String titulo, List<String> lista, int peso) {
      for (final entrada in lista.take(_tope)) {
        final t = _limpio(entrada, 300);
        if (t == null || !vistos.add(t)) continue;
        final afinidad = _terminos(t).intersection(palabras).length;
        if (afinidad == 0 && lista != preferencias) continue;
        candidatos.add((puntos: afinidad * 10 + peso, orden: candidatos.length,
            texto: '$titulo: $t'));
      }
    }
    grupo('Preferencia', preferencias, 4);
    grupo('Decisión', decisiones, 3);
    grupo('Pendiente', pendientes, 2);
    grupo('Hecho', tareas, 1);
    candidatos.sort((a,b) => a.puntos == b.puntos
        ? a.orden.compareTo(b.orden) : b.puntos.compareTo(a.puntos));
    final salida = StringBuffer();
    for (final c in candidatos) {
      final libre = max - salida.length - (salida.isEmpty ? 0 : 1);
      if (libre <= 0) break;
      if (c.texto.length > libre && salida.isNotEmpty) continue;
      if (salida.isNotEmpty) salida.writeln();
      salida.write(c.texto.length <= libre ? c.texto : '${c.texto.substring(0, libre - 1)}…');
    }
    return salida.toString();
  }

  /// Lo que le sirve al modelo para esta tarea, en pocas líneas.
  String contexto(int max) {
    final b = StringBuffer();
    void pon(String t, Iterable<String> l) {
      if (l.isNotEmpty) b.writeln('$t: ${l.join('; ')}');
    }

    pon('La persona quiere', preferencias.take(6));
    pon('Decidido antes', decisiones.take(4));
    pon('Queda pendiente', pendientes.take(3));
    pon('Hecho hace poco', tareas.take(3));
    final t = b.toString().trim();
    return t.length > max ? '${t.substring(0, max)}…' : t;
  }

  /// Para la persona: qué se guarda, sin adornos.
  String get resumen => [
        if (carpetas.isNotEmpty) 'Estructura: ${carpetas.entries.map((e) => '${e.key} (${e.value})').take(12).join(', ')}',
        if (dependencias.isNotEmpty) 'Dependencias: ${dependencias.join(', ')}',
        'Índice: ${indice.length} archivos, ${indice.values.fold(0, (s, e) => s + e.simbolos.length)} símbolos, '
            '${indice.values.fold(0, (s, e) => s + e.usa.length)} relaciones',
        for (final (t, l) in [('Preferencia', preferencias), ('Decisión', decisiones), ('Pendiente', pendientes), ('Tarea', tareas)])
          for (final x in l) '$t: $x',
        for (final e in errores) 'Error resuelto en ${e.archivo} (${e.veces}): ${e.firma}',
      ].join('\n');
}
