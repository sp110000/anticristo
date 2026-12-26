// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/seguridad/hardening.dart
//
// Fase 3: revisión de configuración (Docker, CI, CORS, permisos). Son malas
// prácticas dependientes del contexto, así que se marcan «sinProbar»: señales a
// revisar, no vulnerabilidades demostradas. Offline, sin red.

import 'hallazgo.dart';

class _Chequeo {
  final String id;
  final String? cwe;
  final Severidad severidad;
  final bool Function(String ruta) aplica;
  final RegExp patron;
  final String descripcion;
  final String arreglo;
  const _Chequeo(this.id, this.cwe, this.severidad, this.aplica, this.patron,
      this.descripcion, this.arreglo);
}

class RevisorConfig {
  static bool _esDockerfile(String r) {
    final f = r.split('/').last.toLowerCase();
    return f == 'dockerfile' || f.endsWith('.dockerfile');
  }

  static bool _esWorkflow(String r) =>
      r.contains('.github/workflows/') && (r.endsWith('.yml') || r.endsWith('.yaml'));

  static final List<_Chequeo> _lineas = [
    _Chequeo(
        'docker-curl-pipe-sh',
        'CWE-494',
        Severidad.alta,
        _esDockerfile,
        RegExp(r'(curl|wget)\s[^\n|]*\|\s*(sudo\s+)?(sh|bash)'),
        'Descargar y ejecutar un script sin verificarlo (curl | sh) es código '
            'sin comprobar de integridad (CWE-494).',
        'Descarga a un archivo, verifica su suma/firma y ejecútalo luego.'),
    _Chequeo(
        'docker-add-url',
        'CWE-494',
        Severidad.media,
        _esDockerfile,
        RegExp(r'^\s*ADD\s+https?://'),
        'ADD con una URL trae contenido remoto sin verificar.',
        'Usa COPY con un archivo del repositorio, o descarga con verificación.'),
    _Chequeo(
        'docker-latest',
        'CWE-1104',
        Severidad.baja,
        _esDockerfile,
        RegExp(r'^\s*FROM\s+\S+:latest'),
        'La etiqueta :latest hace la imagen irreproducible.',
        'Fija una versión concreta (o un digest @sha256:...).'),
    _Chequeo(
        'ci-script-injection',
        'CWE-94',
        Severidad.alta,
        _esWorkflow,
        // Lo que escribe cualquiera (título, rama, mensaje); un número no.
        RegExp(r'\$\{\{[^}]*github\.(head_ref|event\.[\w.\[\]*]*(title|body|ref|message|name|email|label))\b'),
        'Interpolar datos del evento de GitHub dentro de un run: permite '
            'inyección de scripts en la CI (CWE-94).',
        'Pasa el valor por una variable de entorno (env:) y úsala entre comillas, '
            'en vez de interpolarlo en el script.'),
    _Chequeo(
        'ci-pull-request-target',
        'CWE-269',
        Severidad.media,
        _esWorkflow,
        RegExp(r'^\s*pull_request_target\s*:'),
        'pull_request_target corre con permisos del repositorio base; con '
            'checkout del código del PR es peligroso.',
        'Usa pull_request, o no hagas checkout del código no confiable del PR.'),
    _Chequeo(
        'cors-abierto',
        'CWE-942',
        Severidad.media,
        (_) => true,
        RegExp(r'''Access-Control-Allow-Origin["']?\s*[:,]\s*["']\*'''),
        'CORS con «*» deja que cualquier origen lea las respuestas (CWE-942).',
        'Devuelve una lista blanca de orígenes de confianza, no «*».'),
    _Chequeo(
        'permiso-777',
        'CWE-732',
        Severidad.media,
        (_) => true,
        RegExp(r'\bchmod\s+(-R\s+)?0?777\b'),
        'chmod 777 da permisos a todo el mundo (CWE-732).',
        'Da el mínimo necesario (p. ej. 750/640) y un dueño concreto.'),
  ];

  /// Revisa un conjunto de archivos de configuración.
  List<Hallazgo> revisar(Map<String, String> archivos) {
    final out = <Hallazgo>[];
    archivos.forEach((ruta, cont) {
      final lineas = cont.split('\n');
      int? guion; // sangría del `run:` en el que estamos
      for (var i = 0; i < lineas.length; i++) {
        final l = lineas[i];
        final t = l.trimLeft();
        final sangria = l.length - t.length;
        if (t.isNotEmpty && guion != null && sangria <= guion) guion = null;
        if (RegExp(r'^(- )?run\s*:').hasMatch(t)) guion = sangria;
        if (t.startsWith('#')) continue;
        for (final c in _lineas) {
          if (!c.aplica(ruta) || !c.patron.hasMatch(l)) continue;
          if (c.id == 'ci-script-injection' && guion == null) continue;
          out.add(Hallazgo(
            regla: c.id,
            cwe: c.cwe,
            severidad: c.severidad,
            estado: EstadoHallazgo.sinProbar,
            archivo: ruta,
            linea: i + 1,
            fragmento: t.length <= 100 ? t : '${t.substring(0, 97)}…',
            descripcion: c.descripcion,
            arreglo: c.arreglo,
          ));
        }
      }
      // Chequeo a nivel de archivo: Dockerfile que nunca baja de root.
      if (_esDockerfile(ruta) &&
          cont.contains(RegExp(r'^\s*FROM\s', multiLine: true)) &&
          !cont.contains(RegExp(r'^\s*USER\s', multiLine: true))) {
        out.add(Hallazgo(
          regla: 'docker-root',
          cwe: 'CWE-250',
          severidad: Severidad.media,
          estado: EstadoHallazgo.sinProbar,
          archivo: ruta,
          linea: 1,
          fragmento: 'sin instrucción USER',
          descripcion: 'El contenedor corre como root: no hay instrucción USER '
              '(CWE-250, privilegios innecesarios).',
          arreglo: 'Crea un usuario sin privilegios y añade «USER <usuario>» '
              'antes del arranque.',
        ));
      }
    });
    return out;
  }
}
