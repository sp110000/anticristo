// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/seguridad/secretos.dart
//
// Detección de secretos en claro. Dos niveles honestos de certeza:
//   · formato inequívoco (clave AWS, token de GitHub, bloque de clave privada)
//     → confirmada (en un archivo de prueba, duda: suele ser inventada);
//   · cadena larga de alta entropía asignada a algo que parece clave
//     → duda (puede ser un identificador o un hash cualquiera).

import 'dart:math';

import '../code/repository.dart' show Proteccion;
import 'hallazgo.dart';

class _Patron {
  final String id;
  final RegExp re;
  final String que;
  const _Patron(this.id, this.re, this.que);
}

class Secretos {
  Secretos._();

  static final List<_Patron> _exactos = [
    _Patron('aws-access-key', RegExp(r'\bAKIA[0-9A-Z]{16}\b'),
        'clave de acceso de AWS'),
    _Patron('github-token', RegExp(r'\bgh[pousr]_[A-Za-z0-9]{36,}\b'),
        'token de GitHub'),
    _Patron('slack-token', RegExp(r'\bxox[baprs]-[A-Za-z0-9-]{10,}\b'),
        'token de Slack'),
    _Patron('clave-privada',
        RegExp(r'-----BEGIN (RSA |EC |OPENSSH |DSA |PGP )?PRIVATE KEY-----'),
        'clave privada'),
    _Patron('google-api-key', RegExp(r'\bAIza[0-9A-Za-z_\-]{35}\b'),
        'clave de API de Google'),
    _Patron('clave-sk', RegExp(r'\bsk-[A-Za-z0-9_-]{32,}'),
        'clave de API secreta (sk-…)'),
  ];

  /// Asignación de algo con pinta de secreto a una cadena entre comillas.
  static final RegExp _asignacion = RegExp(
      r'''(pass(word)?|secret|api[_-]?key|token|auth)(?!ize|or\b|ent)\w*["']?\s*[:=]\s*["']([^"']{12,})["']''',
      caseSensitive: false);

  /// Entropía de Shannon por carácter (bits). Una clave aleatoria larga pasa de 3,5.
  static double entropia(String s) {
    if (s.isEmpty) return 0;
    final cuenta = <int, int>{};
    for (final u in s.codeUnits) {
      cuenta[u] = (cuenta[u] ?? 0) + 1;
    }
    var h = 0.0;
    for (final c in cuenta.values) {
      final p = c / s.length;
      h -= p * (log(p) / log(2));
    }
    return h;
  }

  /// Hallazgos de secreto en una línea (desde 1).
  static Iterable<Hallazgo> enLinea(String archivo, int linea, String texto) sync* {
    final t = texto.trimLeft();
    if (t.startsWith('//') || t.startsWith('#') || t.startsWith('*')) return;

    final prueba = Proteccion.esPrueba(archivo);
    for (final p in _exactos) {
      final m = p.re.firstMatch(texto);
      if (m != null) {
        yield Hallazgo(
          regla: p.id,
          cwe: 'CWE-798',
          severidad: Severidad.critica,
          // En una prueba suele ser inventada.
          estado: prueba ? EstadoHallazgo.duda : EstadoHallazgo.confirmada,
          archivo: archivo,
          linea: linea,
          fragmento: _recorta(m.group(0)!),
          descripcion: 'Hay una credencial escrita en el código: ${p.que} (CWE-798).'
              '${prueba ? ' Está en una prueba: si es inventada, ignórala.' : ''}',
          arreglo: 'Saca el secreto del código: cárgalo de una variable de entorno '
              'o de un gestor de secretos, y rótalo porque ya quedó expuesto.',
        );
        return;
      }
    }

    final a = _asignacion.firstMatch(texto);
    if (a != null) {
      final valor = a.group(3)!;
      // Una frase, una ruta o una plantilla no son una clave.
      if (entropia(valor) >= 3.5 && !_marcador(valor) &&
          !RegExp(r'\s|\$\{|\{\{|\w\(|^<.*>$').hasMatch(valor)) {
        yield Hallazgo(
          regla: 'secreto-entropia',
          cwe: 'CWE-798',
          severidad: Severidad.alta,
          estado: EstadoHallazgo.duda,
          archivo: archivo,
          linea: linea,
          fragmento: _recorta(a.group(0)!),
          descripcion: 'Parece una credencial escrita en el código (alta entropía). '
              'Puede ser un falso positivo.',
          arreglo: 'Si es un secreto, muévelo a una variable de entorno o gestor de '
              'secretos y rótalo. Si no lo es, ignóralo.',
        );
      }
    }
  }

  /// Valores obviamente de ejemplo que no son secretos reales.
  static bool _marcador(String v) {
    final b = v.toLowerCase();
    return b.contains('example') ||
        b.contains('your') ||
        b.contains('changeme') ||
        b.contains('xxxx') ||
        b.contains('placeholder') ||
        RegExp(r'^[a-f0-9]{1,2}(\.\.\.|…)').hasMatch(b);
  }

  static String _recorta(String s) => s.length <= 80 ? s : '${s.substring(0, 77)}…';
}
