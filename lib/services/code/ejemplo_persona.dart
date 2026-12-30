// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/ejemplo_persona.dart
//
// Un ejemplo de la persona («total(3) da 12») resuelve una duda que el modelo no
// puede resolver solo: es la única opinión que no sale del propio modelo. El
// código lo convierte en una prueba, sin preguntar a nadie.

import 'casos.dart';
import 'code_agent.dart';
import 'repository.dart';

class ResultadoEjemplo {
  /// Se ha podido ejecutar. Si no, [detalle] dice por qué.
  final bool ejecutado;
  final bool pasa;

  /// Fallaba con el código de antes: el ejemplo habla del cambio.
  final bool antesFallaba;
  final String detalle, ruta, prueba;
  const ResultadoEjemplo(this.ejecutado,
      {this.pasa = false, this.antesFallaba = false, this.detalle = '', this.ruta = '', this.prueba = ''});
}

abstract final class EjemploPersona {
  static final _linea = RegExp(
      r'^\W*?([A-Za-z_$][\w.$]*\(.*\)(?:\.\w+(?:\(.*?\))?)*)`?\s*'
      r'(?:→|=>|->|={1,3}|devuelve|debe dar|tiene que dar|da|returns?|gives?|should be|es)\s*`?(.+?)[`.;]?\s*$');
  static final _error = RegExp(r'^(?:un\s+|an?\s+)?error\b', caseSensitive: false);

  /// Un ejemplo por línea.
  static List<Caso> leer(String texto) => [
        for (final l in texto.split('\n'))
          if (_linea.firstMatch(l.trim()) case final m?)
            Caso('ejemplo de la persona', const [], m[1]!,
                _error.hasMatch(m[2]!) ? 'ERROR' : m[2]!,
                delEncargo: true)
      ];

  static final _apoyo = RegExp(r'(^|/)(tests?|spec|__tests__)/|[._-]test\.|(^|/)test_|_spec\.');

  /// Los archivos que definen lo que se llama en [casos].
  static Map<String, String> _codigo(CodeWorkspace files, List<Caso> casos) {
    final nombres = {
      for (final c in casos)
        for (final m in RegExp(r'[A-Za-z_]\w*(?=\s*[(.])').allMatches(c.llama)) m[0]!
    };
    final define = RegExp(
        '\\b(?:class|function|def|const|let|var|fn|func|fun|struct|enum|module|interface|static)\\s+'
        '(?:\\([^)]*\\)\\s*)?(?:${nombres.map(RegExp.escape).join('|')})\\b|'
        // Dart, C y Java no tienen palabra para las funciones.
        '^\\s*[\\w<>?,\\[\\]*& ]+\\s[*&]?(?:${nombres.map(RegExp.escape).join('|')})\\s*\\([^;]*\\)\\s*(?:async\\s*)?(?:\\{|=>)',
        multiLine: true);
    // JavaScript: `exports.f = …`, y el archivo que exporta una sola cosa.
    final exporta = RegExp('\\bexports\\.(?:${nombres.map(RegExp.escape).join('|')})\\s*=');
    bool solo(String n) =>
        nombres.contains(n.split('/').last.split('.').first) &&
        RegExp(r'^\s*(?:module\.exports\s*=|export\s+default\b)', multiLine: true).hasMatch(files.contents(n));
    return {
      for (final n in files.names)
        if (!_apoyo.hasMatch(n) && (define.hasMatch(files.contents(n)) || exporta.hasMatch(files.contents(n)) || solo(n)))
          n: files.contents(n)
    };
  }

  /// Los de [casos] cuya función recibe de verdad un solo argumento, si se había
  /// supuesto. Un ejemplo mal entendido daría por malo un código bueno.
  static List<Caso> seguros(CodeWorkspace files, List<Caso> casos) => [
        for (final c in casos)
          if (!c.supuesto || _unArgumento(_codigo(files, [c]).values, c.llama.split('(').first)) c
      ];

  static bool _unArgumento(Iterable<String> codigo, String nombre) {
    final n = RegExp.escape(nombre);
    final firmas = [
      for (final t in codigo)
        ...RegExp('(?:\\b(?:function|def|fn|func|fun)\\s+$n|\\b$n\\s*=\\s*(?:async\\s*)?(?:function\\s*)?)'
                '\\s*\\(([^()]*)\\)').allMatches(t).map((m) => m[1]!.trim())
    ];
    return firmas.length == 1 && firmas.single.isNotEmpty && !firmas.single.contains(',');
  }

  /// Prueba [texto] y lo deja en el proyecto como una prueba más.
  static Future<ResultadoEjemplo> probar(LocalRepo repo, String texto) async {
    final casos = leer(texto);
    if (casos.isEmpty) {
      return const ResultadoEjemplo(false,
          detalle: 'Escríbelo como una llamada y su resultado, uno por línea: total(3) da 12');
    }
    return ejecutar(repo, casos, guardar: true);
  }

  /// Ejecuta [casos] con el código de ahora y con el de antes. Sin [guardar], el
  /// proyecto no cambia.
  static Future<ResultadoEjemplo> ejecutar(LocalRepo repo, List<Caso> casos, {bool guardar = false}) async {
    final files = repo.files;
    final definen = _codigo(files, casos);
    if (definen.isEmpty) {
      return ResultadoEjemplo(false, detalle: 'No encuentro dónde se define ${casos.first.llama}.');
    }
    final ext = definen.keys.first.split('.').last;
    final codigo = {for (final e in definen.entries) if (e.key.endsWith('.$ext')) e.key: e.value};
    final esm = (ext == 'js' || ext == 'mjs') && codigo.values.any((t) => RegExp(r'^export\s', multiLine: true).hasMatch(t));
    final conPaquete = ext == 'dart' && (repo.suite.contains('flutter') || repo.suite.contains('dart test'));
    var prueba = Casos.archivo(
        conPaquete ? 'flutter' : esm ? 'ts' : ext == 'mjs' ? 'js' : ext, casos, codigo);
    if (prueba == null) {
      return ResultadoEjemplo(false, detalle: 'Con .$ext todavía no sé convertir un ejemplo en prueba.');
    }
    if (esm) prueba = prueba.replaceAll(': any', '');
    if (conPaquete && !repo.suite.contains('flutter')) {
      prueba = prueba.replaceFirst('package:flutter_test/flutter_test.dart', 'package:test/test.dart');
    }
    final ruta = _ruta(files, ext, codigo.keys.first, conPaquete, esm);
    final sin = {for (final n in files.names) if (!_apoyo.hasMatch(n)) n: files.contents(n)};
    final r = await repo.probarCon({...sin, ruta: prueba});
    // Con el código de antes: lo que ya pasaba no demuestra el cambio.
    final antes = await repo.probarCon({
      for (final n in sin.keys)
        if (!files.created.contains(n)) n: repo.original(n),
      for (final n in files.deleted) n: repo.original(n),
      ruta: prueba,
    });
    if (guardar) {
      files.create(ruta, prueba);
      files.dePersona.add(ruta);
    }
    return ResultadoEjemplo(true,
        pasa: r.passed, antesFallaba: !antes.passed, detalle: r.output, ruta: ruta, prueba: prueba);
  }

  static String _ruta(CodeWorkspace files, String ext, String codigo, bool conPaquete, bool esm) {
    final carpeta = ext == 'go'
        ? codigo.contains('/') ? '${codigo.substring(0, codigo.lastIndexOf('/'))}/' : ''
        : files.names.any((n) => n.startsWith('tests/')) ? 'tests/' : 'test/';
    String con(String n) => switch (ext) {
          'py' => '${carpeta}test_ejemplo$n.py',
          'js' || 'ts' || 'mjs' => '${carpeta}ejemplo$n.test.$ext',
          'dart' when !conPaquete => '${carpeta}run_ejemplo$n.dart',
          _ => '${carpeta}ejemplo${n}_test.$ext',
        };
    for (var i = 1;; i++) {
      final r = con(i == 1 ? '' : '$i');
      if (!files.names.contains(r)) return r;
    }
  }
}
