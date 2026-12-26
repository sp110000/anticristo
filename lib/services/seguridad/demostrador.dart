// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/seguridad/demostrador.dart
//
// Demuestra un hallazgo sin modelo: llama a la función con un dato trampa y mira
// si llega sin proteger al punto peligroso (ver testigos/). La misma prueba, tras
// el arreglo, dice si el hueco se ha cerrado. Nada se ejecuta de verdad.

import 'dart:convert';
import 'dart:math';

import '../code/js_local.dart';
import '../code/repository.dart';
import 'hallazgo.dart';
import 'testigos/testigo_js.dart';
import 'testigos/testigo_py.dart';

enum EstadoDemostracion {
  /// El dato llega sin proteger: el fallo existe.
  dispara,

  /// Se llega a la línea, pero el dato va protegido o no llega.
  protegida,

  /// No se ha conseguido llegar a la línea: no se sabe.
  noLlega,

  /// El programa no carga o la función ya no está.
  rota,
}

class Demostracion {
  final String archivo, cwe;

  /// La línea que dispara y aquella donde empieza su sentencia.
  final int linea, desde;
  final EstadoDemostracion estado;

  /// Función que se ha llamado; vacía si es el propio programa.
  final String funcion;

  /// Lo que se le ha pasado y lo que ha llegado al punto peligroso.
  final String dato, texto;

  /// El archivo tal como estaba y las líneas del hallazgo, para saber al repetir
  /// la prueba qué es este fallo y qué es otro parecido del mismo archivo.
  final String _fuente;
  final int _primera, _ultima;

  /// Todo lo que ha disparado (solo al repetir): línea, texto y dato.
  final List<(int, String, String)> _golpes;

  const Demostracion._(this.archivo, this.cwe, this.linea, this.estado, this._fuente,
      this._primera, this._ultima, this._golpes,
      {int? desde, this.funcion = '', this.dato = '', this.texto = ''}) : desde = desde ?? linea;

  Demostracion _como(EstadoDemostracion e, [(int, String, String)? g]) => Demostracion._(
      archivo, cwe, g?.$1 ?? linea, e, _fuente, _primera, _ultima, const [],
      funcion: funcion, texto: g?.$2 ?? '', dato: g?.$3 ?? '');

  bool get dispara => estado == EstadoDemostracion.dispara;

  static const _destino = {
    'CWE-78': 'la shell recibe',
    'CWE-95': 'se ejecuta como código',
    'CWE-89': 'la base de datos recibe',
    'CWE-79': 'la página recibe',
    'CWE-502': 'pickle deserializa',
    'CWE-20': 'yaml interpreta',
  };

  /// Prueba para la persona y para el modelo.
  String get explicacion => 'Con el dato «$dato»'
      '${funcion.isEmpty || funcion == 'module.exports' ? '' : ', $funcion()'} '
      '${dispara ? 'es vulnerable' : 'está protegida'}: ${_destino[cwe]} «$texto».';
}

class Demostrador {
  final LocalRepo repo;

  /// Solo para las pruebas: como en el navegador, cuyo motor no da la línea.
  final bool sinLineas;
  Demostrador(this.repo, {this.sinLineas = false});

  static final _js = RegExp(r'\.[cm]?js$');
  static const _porLengua = {
    'py': {'CWE-78', 'CWE-95', 'CWE-89', 'CWE-502', 'CWE-20'},
    'js': {'CWE-78', 'CWE-95', 'CWE-89', 'CWE-79'},
  };
  static String _lengua(String ruta) =>
      ruta.endsWith('.py') ? 'py' : _js.hasMatch(ruta) ? 'js' : '';

  /// ¿Hay forma de demostrar este hallazgo (en algún equipo)?
  static bool sabe(Hallazgo h) =>
      h.estado != EstadoHallazgo.confirmada &&
      (_porLengua[_lengua(h.archivo)]?.contains(h.cwe) ?? false);

  Map<String, String> get _actual => {
        for (final n in repo.files.names) n: repo.files.contents(n)
      };

  /// Un resultado por hallazgo; `null` si no se sabe demostrar o aquí no se puede.
  Future<List<Demostracion?>> probar(List<Hallazgo> hs, {bool Function()? parado}) =>
      _lanzar([
        for (final h in hs)
          sabe(h) ? (archivo: h.archivo, linea: h.linea, cwe: h.cwe!, funcion: null) : null
      ], _actual, parado);

  /// Los hallazgos con el estado que dice su prueba. [avance] recibe cuántos van.
  Future<List<(Hallazgo, Demostracion?)>> demostrar(List<Hallazgo> hs,
      {bool Function()? parado, void Function(int hechos, int total)? avance}) async {
    final out = [for (final h in hs) (h, null as Demostracion?)];
    final cuales = [for (var i = 0; i < hs.length; i++) if (sabe(hs[i])) i].take(_maximo).toList();
    for (var i = 0; i < cuales.length; i += 20) {
      if (parado?.call() ?? false) break;
      avance?.call(i, cuales.length);
      final grupo = cuales.sublist(i, min(i + 20, cuales.length));
      final ds = await probar([for (final k in grupo) hs[k]], parado: parado);
      for (final (j, k) in grupo.indexed) {
        out[k] = switch (ds[j]?.estado) {
          EstadoDemostracion.dispara => (hs[k].con(EstadoHallazgo.confirmada), ds[j]),
          EstadoDemostracion.protegida => (hs[k].con(EstadoHallazgo.duda), ds[j]),
          _ => (hs[k], null),
        };
      }
    }
    return out;
  }

  /// Más de esto es un proyecto generado o de prueba: el resto queda por comprobar.
  static const _maximo = 200;

  /// Repite una demostración con [archivos] (la copia actual si no se dan). Vale
  /// cualquier línea: el arreglo puede haberla movido. Lo que ya disparaba en otro
  /// sitio del original es otro fallo y no cuenta.
  Future<Demostracion?> repetir(Demostracion d, [Map<String, String>? archivos]) async {
    final nuevos = archivos ?? _actual;
    Future<Demostracion?> todo(Map<String, String> a) async =>
        (await _lanzar([(archivo: d.archivo, linea: 0, cwe: d.cwe, funcion: d.funcion)], a, null)).single;
    final r = await todo(nuevos);
    if (r == null || !r.dispara && r.estado != EstadoDemostracion.rota) return r;
    final antes = await todo({...nuevos, d.archivo: d._fuente});
    if (antes == null) return null;
    if (!r.dispara) {
      // Ya fallaba igual por otra cosa.
      return antes.texto == r.texto ? r._como(EstadoDemostracion.noLlega) : r;
    }
    String clave(String fuente, (int, String, String) g) =>
        '${fuente.split('\n').elementAtOrNull(g.$1 - 1)?.trim()}\n${g.$2}';
    final otros = <String, int>{};
    for (final g in antes._golpes) {
      if (g.$1 == d.linea || g.$1 >= d._primera && g.$1 <= d._ultima) continue;
      otros.update(clave(d._fuente, g), (n) => n + 1, ifAbsent: () => 1);
    }
    for (final g in r._golpes) {
      final k = clave(nuevos[d.archivo] ?? '', g), n = otros[k] ?? 0;
      if (n == 0) return r._como(EstadoDemostracion.dispara, g);
      otros[k] = n - 1;
    }
    return r._como(EstadoDemostracion.protegida);
  }

  Future<List<Demostracion?>> _lanzar(
      List<({String archivo, int linea, String cwe, String? funcion})?> casos,
      Map<String, String> archivos, bool Function()? parado) async {
    final out = List<Demostracion?>.filled(casos.length, null);
    for (final (lengua, tanda) in const [('py', 40), ('js', 6)]) {
      final mios = [
        for (var i = 0; i < casos.length; i++)
          if (casos[i] case final c? when _lengua(c.archivo) == lengua) i
      ];
      for (var i = 0; i < mios.length; i += tanda) {
        if (parado?.call() ?? false) return out;
        final grupo = mios.sublist(i, min(i + tanda, mios.length));
        var r = await _correr(lengua, [for (final k in grupo) casos[k]!], archivos);
        if (r.isEmpty && grupo.length > 1 && lengua == 'js') {
          // Un bucle sin fin se lleva la tanda entera: de uno en uno.
          r = {
            for (final (j, k) in grupo.indexed)
              if (await _correr(lengua, [casos[k]!], archivos) case final x when x.isNotEmpty)
                j: x[0]!
          };
        }
        for (final (j, k) in grupo.indexed) {
          final c = casos[k]!, m = r[j];
          if (m == null) continue;
          var e = EstadoDemostracion.values.byName('${m['estado']}');
          // Que lo leído de un archivo no traiga la trampa no dice nada de su origen.
          if (e == EstadoDemostracion.protegida && const {'CWE-502', 'CWE-20'}.contains(c.cwe) &&
              c.linea > 0) {
            e = EstadoDemostracion.noLlega;
          }
          final primera = m['desde'] as int? ?? c.linea;
          out[k] = Demostracion._(c.archivo, c.cwe, m['linea'] as int? ?? c.linea, e,
              archivos[c.archivo] ?? '', primera, m['hasta'] as int? ?? primera,
              [for (final g in m['golpes'] as List? ?? const []) (g[0] as int, '${g[1]}', '${g[2]}')],
              desde: m['desde'] as int?,
              funcion: '${m['funcion'] ?? c.funcion ?? ''}',
              dato: '${m['dato'] ?? ''}', texto: '${m['texto'] ?? ''}');
        }
      }
    }
    return out;
  }

  Future<Map<int, Map<String, dynamic>>> _correr(
      String lengua,
      List<({String archivo, int linea, String cwe, String? funcion})> casos,
      Map<String, String> archivos) async {
    // Para que el proyecto no pueda escribir el resultado por su cuenta.
    final azar = Random.secure();
    final ficha = '@${List.generate(12, (_) => azar.nextInt(36).toRadixString(36)).join()}@';
    final filas = [
      for (final c in casos)
        {
          'archivo': c.archivo,
          'linea': c.linea,
          'cwe': c.cwe,
          'funcion': c.funcion,
          if (lengua == 'js') 'hasta': _finSentencia(archivos[c.archivo] ?? '', c.linea),
        }
    ];
    final leidos = <int, Map<String, dynamic>>{};
    void anotar(List<dynamic> f) => leidos[f[0] as int] = (f[1] as Map).cast<String, dynamic>();
    try {
      if (lengua == 'py') {
        final datos = jsonEncode(jsonEncode([ficha, filas]));
        final salida = await repo.guionPython(
            testigoPy.replaceFirst('__DATOS__', datos), archivos);
        for (final l in (salida ?? '').split('\n')) {
          if (l.startsWith(ficha)) anotar(jsonDecode(l.substring(ficha.length)) as List);
        }
      } else if (JsLocal.disponible) {
        final datos = jsonEncode(jsonEncode([ficha, filas, _fuentes(casos, archivos), sinLineas]));
        final r = await JsLocal.probar({
          'testigo.test.js': testigoJs.replaceFirst('__DATOS__', datos)
        });
        final trozos = [
          for (final l in r.output.split('\n'))
            if (l.startsWith('"$ficha')) '${jsonDecode(l)}'.substring(ficha.length)
        ].join();
        if (trozos.isNotEmpty) {
          for (final f in jsonDecode(trozos) as List) {
            anotar(f as List);
          }
        }
      }
    } on StateError {
      // Cancelado o sin tiempo: queda sin demostrar.
    } on FormatException {
      // Salida cortada: igual.
    }
    return leidos;
  }

  /// Última línea de la llamada que empieza en [linea]: hasta cerrar paréntesis.
  static int _finSentencia(String texto, int linea) {
    final l = texto.split('\n');
    var abiertos = 0;
    for (var i = linea - 1; i >= 0 && i < l.length && i < linea + 20; i++) {
      final sinTexto = l[i].replaceAll(RegExp(r'''"(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*'|`(?:\\.|[^`\\])*`'''), '');
      abiertos += '('.allMatches(sinTexto).length - ')'.allMatches(sinTexto).length;
      if (abiertos <= 0) return i + 1;
    }
    return linea;
  }

  static final _requiere = RegExp(r'''(?:require\(|from|import)\s*['"](\.[^'"]+)['"]''');

  /// El archivo y lo que importa del proyecto, con un tope.
  static Map<String, String> _fuentes(
      List<({String archivo, int linea, String cwe, String? funcion})> casos,
      Map<String, String> archivos) {
    final out = <String, String>{};
    final cola = [for (final c in casos) c.archivo];
    var total = 0;
    while (cola.isNotEmpty) {
      final n = cola.removeAt(0), t = archivos[n];
      if (t == null || out.containsKey(n) || (total += t.length) > 1500000 || out.length > 60) continue;
      out[n] = t;
      final base = n.split('/')..removeLast();
      for (final m in _requiere.allMatches(t)) {
        final p = [...base];
        for (final x in m[1]!.split('/')) {
          if (x == '..') {
            if (p.isNotEmpty) p.removeLast();
          } else if (x != '.' && x.isNotEmpty) {
            p.add(x);
          }
        }
        final b = p.join('/');
        cola.addAll([b, '$b.js', '$b.cjs', '$b.mjs', '$b.json', '$b/index.js'].where(archivos.containsKey));
      }
    }
    return out;
  }
}
