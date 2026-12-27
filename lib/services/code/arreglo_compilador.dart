// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/arreglo_compilador.dart
//
// Errores cuyo arreglo dice el propio compilador: falta un import, sobra otro o
// falta una cabecera. Los aplica el código: un modelo pequeño los lee y no los
// corrige, y cada intento suyo cuesta mucho más que esto.

abstract final class ArregloCompilador {
  static const _go = {
    'strings', 'fmt', 'errors', 'strconv', 'sort', 'math', 'os', 'time', 'unicode', 'bytes', 'bufio',
    'sync', 'regexp', 'slices', 'maps', 'io', 'testing', 'context', 'log', 'reflect',
  };

  static const _cabeceras = {
    'printf': 'stdio.h', 'fprintf': 'stdio.h', 'snprintf': 'stdio.h', 'puts': 'stdio.h', 'FILE': 'stdio.h',
    'malloc': 'stdlib.h', 'calloc': 'stdlib.h', 'realloc': 'stdlib.h', 'free': 'stdlib.h', 'exit': 'stdlib.h',
    'abs': 'stdlib.h', 'qsort': 'stdlib.h', 'atoi': 'stdlib.h', 'NULL': 'stddef.h', 'size_t': 'stddef.h',
    'strlen': 'string.h', 'strcmp': 'string.h', 'strcpy': 'string.h', 'memcpy': 'string.h', 'memset': 'string.h',
    'strncpy': 'string.h', 'strcat': 'string.h', 'strchr': 'string.h', 'strstr': 'string.h', 'strdup': 'string.h',
    'tolower': 'ctype.h', 'toupper': 'ctype.h', 'isspace': 'ctype.h', 'isalpha': 'ctype.h', 'isdigit': 'ctype.h',
    'isalnum': 'ctype.h', 'ispunct': 'ctype.h', 'bool': 'stdbool.h', 'true': 'stdbool.h', 'false': 'stdbool.h',
    'assert': 'assert.h', 'sqrt': 'math.h', 'pow': 'math.h', 'INT_MAX': 'limits.h', 'INT_MIN': 'limits.h',
    'uint8_t': 'stdint.h', 'int32_t': 'stdint.h', 'uint32_t': 'stdint.h', 'int64_t': 'stdint.h', 'uint64_t': 'stdint.h',
  };
  static const _cpp = {
    'string', 'vector', 'map', 'unordered_map', 'set', 'unordered_set', 'optional', 'array', 'deque', 'queue',
    'stack', 'tuple', 'memory', 'functional', 'iostream', 'algorithm', 'numeric', 'sstream', 'stdexcept',
  };

  /// [texto] de [ruta] con lo que pide [error] ya puesto, o `null` si no hay
  /// nada que se arregle así.
  static String? aplicar(String ruta, String texto, String error) {
    final r = switch (ruta.split('.').last) {
      'rs' => _rust(texto, error),
      'go' => _golang(texto, error),
      'c' || 'h' => _c(texto, error),
      'cpp' || 'cc' || 'hpp' => _cmas(texto, error),
      _ => null,
    };
    return r == null || r == texto ? null : r;
  }

  static String? _rust(String t, String error) {
    // «help: consider importing …» seguido de «1 + use ruta;».
    // Con varias opciones, la de std::collections o la primera de cada nombre.
    final usos = <String, String>{};
    for (final m in RegExp(r'^\s*\d*\s*\|?\s*\+\s+(use [\w:]+::(\w+));\s*$', multiLine: true).allMatches(error)) {
      final previo = usos[m[2]!];
      if (previo == null || !previo.contains('std::') && m[1]!.contains('std::')) usos[m[2]!] = m[1]!;
    }
    final faltan = [for (final u in usos.values) if (!t.contains('$u;')) '$u;'];
    return faltan.isEmpty ? null : '${faltan.join('\n')}\n$t';
  }

  static String? _golang(String t, String error) {
    var r = t;
    for (final m in RegExp(r'"([\w/.]+)" imported and not used').allMatches(error)) {
      r = r.replaceAll(RegExp('^[ \\t]*(import\\s+)?"${RegExp.escape(m[1]!)}"[ \\t]*\\n', multiLine: true), '');
    }
    r = r.replaceAll(RegExp(r'^import \(\s*\)\n', multiLine: true), '');
    final faltan = {
      for (final m in RegExp(r'undefined: (\w+)').allMatches(error))
        if (_go.contains(m[1]) && !r.contains('"${m[1]}"')) m[1]!
    };
    if (faltan.isNotEmpty) {
      r = r.replaceFirstMapped(RegExp(r'^package \w+[^\n]*\n', multiLine: true),
          (m) => '${m[0]}\n${faltan.map((f) => 'import "$f"\n').join()}');
    }
    return r;
  }

  static String? _incluir(String t, Iterable<String> cabeceras) {
    final faltan = {for (final c in cabeceras) if (!t.contains('<$c>')) '#include <$c>\n'};
    if (faltan.isEmpty) return null;
    // Detrás de la guarda, si la hay.
    final g = RegExp(r'^\s*(#pragma once|#ifndef \w+\s*\n#define \w+)[^\n]*\n').firstMatch(t);
    return g == null ? faltan.join() + t : t.replaceRange(g.end, g.end, faltan.join());
  }

  static final _nombreC = RegExp(
      r"(?:implicit declaration of function|unknown type name|undeclared \(first use[^)]*\)|incompatible implicit declaration of built-in function)?\s*[‘']([A-Za-z_]\w*)[’']");

  static String? _c(String t, String error) => _incluir(t, [
        for (final l in error.split('\n'))
          if (RegExp(r'implicit declaration|unknown type name|undeclared').hasMatch(l))
            if (_nombreC.firstMatch(l) case final m?)
              if (_cabeceras[m[1]] case final c?) c
      ]);

  static String? _cmas(String t, String error) => _incluir(t, [
        // «‘std::map’ is defined in header ‘<map>’».
        for (final m in RegExp(r'(?:defined in header|include)\s*[‘’"' "'" r']?<(\w+)>').allMatches(error)) m[1]!,
        for (final m in RegExp(r"[‘'](\w+)[’'] (?:is not a member of|in namespace) [‘']?(?:namespace )?[‘']?std").allMatches(error))
          if (_cpp.contains(m[1])) m[1]!,
      ]);
}
