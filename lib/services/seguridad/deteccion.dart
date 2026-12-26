// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/seguridad/deteccion.dart
//
// Defensa: reglas Sigma para ver en los registros del servidor si alguien intenta
// aprovechar un fallo. Una regla no vale hasta que DISPARA con eventos de ataque y
// CALLA con eventos normales: las de aquí lo demuestran en deteccion_test.dart.

import 'hallazgo.dart';

enum Operador { igual, contiene, regex }

/// Una condición sobre un campo del evento.
class Condicion {
  final String campo;
  final Operador operador;
  final String valor;
  const Condicion(this.campo, this.operador, this.valor);

  bool casa(Map<String, String> evento) {
    final v = evento[campo];
    if (v == null) return false;
    switch (operador) {
      case Operador.igual:
        return v == valor;
      case Operador.contiene:
        return v.toLowerCase().contains(valor.toLowerCase());
      case Operador.regex:
        return RegExp(valor, caseSensitive: false).hasMatch(v);
    }
  }
}

/// Una regla de detección: todas las condiciones en Y (AND).
class ReglaDeteccion {
  final String titulo;
  final Severidad nivel;
  final List<Condicion> condiciones;
  const ReglaDeteccion(this.titulo, this.nivel, this.condiciones);

  bool evalua(Map<String, String> evento) =>
      condiciones.isNotEmpty && condiciones.every((c) => c.casa(evento));

  /// La regla en formato Sigma, que se convierte a Splunk, Elastic, etc.
  String get sigma => [
        'title: $titulo',
        'status: experimental',
        'logsource:',
        '  category: webserver',
        'detection:',
        '  selection:',
        for (final c in condiciones)
          "    ${c.campo}${switch (c.operador) {
            Operador.igual => '',
            Operador.contiene => '|contains',
            Operador.regex => '|re',
          }}: '${c.operador == Operador.regex ? '(?i)' : ''}${c.valor.replaceAll("'", "''")}'",
        '  condition: selection',
        'falsepositives:',
        '  - Búsquedas legítimas con esos mismos símbolos',
        'level: ${const {
          Severidad.info: 'informational',
          Severidad.baja: 'low',
          Severidad.media: 'medium',
          Severidad.alta: 'high',
          Severidad.critica: 'critical',
        }[nivel]}',
        '',
      ].join('\n');

  /// Intentos de aprovechar cada clase de fallo, en la consulta de la URL ya
  /// descodificada.
  static const porCwe = {
    'CWE-78': ReglaDeteccion('Intento de inyección de comandos en la URL', Severidad.alta, [
      Condicion('cs-uri-query', Operador.regex,
          r'(?:[;|&\n`]|\$\()\s*(?:/\w+/)*(?:cat|curl|wget|nc|bash|sh|zsh|id|whoami|uname|ping|python\d?|perl|rm|ls|touch|powershell|cmd)\b(?!=)')
    ]),
    'CWE-89': ReglaDeteccion('Intento de inyección SQL en la URL', Severidad.alta, [
      Condicion('cs-uri-query', Operador.regex,
          r'''union\s+(?:all\s+)?select\b|['"]\s*\)*\s*(?:or|and)\s+['"\w(]+\s*(?:=|like\b|<|>)|['"]\s*;\s*(?:drop|insert|update|delete|alter)\b|\b(?:sleep|benchmark|pg_sleep)\s*\(''')
    ]),
    'CWE-79': ReglaDeteccion('Intento de XSS en la URL', Severidad.media, [
      Condicion('cs-uri-query', Operador.regex,
          r'<\s*script\b|<[^>]+\bon\w+\s*=|javascript\s*:')
    ]),
    'CWE-95': ReglaDeteccion('Intento de ejecutar código en la URL', Severidad.alta, [
      Condicion('cs-uri-query', Operador.regex,
          r'__import__\s*\(|\b(?:os|subprocess)\.(?:system|popen|run)\s*\(|\brequire\s*\(\s*.child_process|\bprocess\.(?:env|exit|mainModule)|\bconstructor\.constructor\b')
    ]),
  };
}

/// Resultado de verificar una regla contra muestras.
class VerificacionDeteccion {
  final bool ok;
  final List<String> fallos;
  const VerificacionDeteccion(this.ok, this.fallos);
}

class Detector {
  /// Una regla solo es buena si dispara con TODOS los ataques y con NINGÚN
  /// benigno. Devuelve qué falló para poder corregirla.
  static VerificacionDeteccion verificar(
    ReglaDeteccion regla, {
    required List<Map<String, String>> ataques,
    required List<Map<String, String>> benignos,
  }) {
    final fallos = <String>[];
    if (regla.condiciones.isEmpty) {
      fallos.add('La regla no tiene condiciones: dispararía con todo o con nada.');
    }
    for (var i = 0; i < ataques.length; i++) {
      if (!regla.evalua(ataques[i])) {
        fallos.add('No dispara con el ataque #${i + 1} (falso negativo).');
      }
    }
    for (var i = 0; i < benignos.length; i++) {
      if (regla.evalua(benignos[i])) {
        fallos.add('Dispara con el evento benigno #${i + 1} (falso positivo).');
      }
    }
    return VerificacionDeteccion(fallos.isEmpty, fallos);
  }
}
