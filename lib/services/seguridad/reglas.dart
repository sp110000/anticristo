// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/seguridad/reglas.dart
//
// Catálogo inicial de reglas deterministas, por CWE. Es el punto de partida;
// crece con medida (ver el banco de seguridad). Cada regla trae su arreglo.

import 'hallazgo.dart';
import 'regla_seguridad.dart';

class Reglas {
  Reglas._();

  /// Comentario de línea para no marcar código comentado.
  static bool _noComentada(String l) {
    final t = l.trimLeft();
    return !t.startsWith('//') && !t.startsWith('#') && !t.startsWith('*');
  }

  static final List<ReglaSeguridad> todas = [
    // ── JavaScript / TypeScript ───────────────────────────────────────────
    ReglaSeguridad(
      id: 'js-eval',
      cwe: 'CWE-95',
      severidad: Severidad.alta,
      extensiones: {'js', 'ts', 'mjs', 'cjs', 'jsx', 'tsx'},
      patron: RegExp(r'\beval\s*\('),
      cuando: _noComentada,
      descripcion: 'eval() ejecuta como código cualquier cadena; si parte del '
          'dato viene del usuario, es ejecución arbitraria.',
      arreglo: 'Evita eval(). Para datos usa JSON.parse(); para lógica, un mapa '
          'de funciones conocidas en vez de evaluar texto.',
    ),
    ReglaSeguridad(
      id: 'js-exec-concat',
      cwe: 'CWE-78',
      severidad: Severidad.critica,
      extensiones: {'js', 'ts', 'mjs', 'cjs'},
      patron: RegExp(r'\b(exec|execSync)\s*\(\s*[`"' "'" r'].*\$\{|'
          r'\b(exec|execSync)\s*\([^)]*\+'),
      cuando: _noComentada,
      descripcion: 'Construir un comando de shell concatenando variables permite '
          'inyección de comandos (CWE-78).',
      arreglo: 'Usa execFile()/spawn() con el ejecutable y un array de argumentos; '
          'no pases la orden por una shell ni concatenes datos del usuario.',
    ),
    ReglaSeguridad(
      id: 'js-innerhtml',
      cwe: 'CWE-79',
      severidad: Severidad.media,
      extensiones: {'js', 'ts', 'jsx', 'tsx'},
      patron: RegExp(r'\.innerHTML\s*=\s*[^;]*\+|\.innerHTML\s*=\s*`[^`]*\$\{'),
      cuando: _noComentada,
      descripcion: 'Asignar HTML con datos variables a innerHTML abre XSS (CWE-79).',
      arreglo: 'Usa textContent para texto, o sanea el HTML con una lista blanca '
          '(p. ej. DOMPurify) antes de insertarlo.',
    ),

    // ── Python ────────────────────────────────────────────────────────────
    ReglaSeguridad(
      id: 'py-eval-exec',
      cwe: 'CWE-95',
      severidad: Severidad.alta,
      extensiones: {'py'},
      patron: RegExp(r'\b(eval|exec)\s*\('),
      cuando: _noComentada,
      descripcion: 'eval()/exec() ejecutan texto como código Python.',
      arreglo: 'Para datos usa ast.literal_eval() o json.loads(); para lógica, un '
          'diccionario de funciones permitidas.',
    ),
    ReglaSeguridad(
      id: 'py-shell-true',
      cwe: 'CWE-78',
      severidad: Severidad.critica,
      extensiones: {'py'},
      patron: RegExp(r'shell\s*=\s*True'),
      cuando: _noComentada,
      descripcion: 'subprocess con shell=True y datos variables permite inyección '
          'de comandos (CWE-78).',
      arreglo: 'Quita shell=True y pasa los argumentos como lista: '
          'subprocess.run([prog, arg1, arg2]).',
    ),
    ReglaSeguridad(
      id: 'py-yaml-load',
      cwe: 'CWE-20',
      severidad: Severidad.alta,
      extensiones: {'py'},
      patron: RegExp(r'yaml\.load\s*\('),
      cuando: (l) => _noComentada(l) && !l.contains('SafeLoader') &&
          !l.contains('Loader=yaml.Safe'),
      descripcion: 'yaml.load() sin SafeLoader puede construir objetos arbitrarios '
          'desde el YAML.',
      arreglo: 'Usa yaml.safe_load(), o yaml.load(x, Loader=yaml.SafeLoader).',
    ),
    ReglaSeguridad(
      id: 'py-pickle',
      cwe: 'CWE-502',
      severidad: Severidad.alta,
      extensiones: {'py'},
      patron: RegExp(r'\bpickle\.loads?\s*\('),
      cuando: _noComentada,
      descripcion: 'pickle sobre datos no confiables ejecuta código al deserializar '
          '(CWE-502).',
      arreglo: 'No deserialices datos ajenos con pickle; usa JSON u otro formato '
          'sin ejecución, y valida el esquema.',
    ),

    // ── SQL (varios lenguajes) ──────────────────────────────────────────────
    ReglaSeguridad(
      id: 'sql-concat',
      cwe: 'CWE-89',
      severidad: Severidad.critica,
      extensiones: {'js', 'ts', 'py', 'php', 'java', 'go', 'rb', 'dart'},
      patron: RegExp(
          r'''(select|insert|update|delete)\s.*(["'`]\s*\+|\+\s*["'`]|\$\{|%\s*\()''',
          caseSensitive: false),
      cuando: _noComentada,
      descripcion: 'Montar SQL concatenando variables abre inyección SQL (CWE-89).',
      arreglo: 'Usa consultas parametrizadas / prepared statements; nunca metas '
          'datos del usuario en el texto de la consulta.',
    ),

    // ── Secretos y criptografía ─────────────────────────────────────────────
    ReglaSeguridad(
      id: 'crypto-debil',
      cwe: 'CWE-327',
      severidad: Severidad.media,
      extensiones: {},
      patron: RegExp(r'\b(md5|sha1)\b', caseSensitive: false),
      cuando: _noComentada,
      descripcion: 'MD5/SHA-1 están rotos para firmas y contraseñas (CWE-327).',
      arreglo: 'Para contraseñas usa bcrypt/argon2/scrypt; para integridad, SHA-256 '
          'o superior.',
    ),
  ];
}
