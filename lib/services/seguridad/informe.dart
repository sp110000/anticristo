// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/seguridad/informe.dart
//
// La revisión de seguridad en texto, para la terminal (`intelligence-code
// seguridad`). La app enseña lo mismo en seguridad_screen.dart.

import '../code/repository.dart';
import 'auditoria.dart';
import 'cve.dart';
import 'demostrador.dart';
import 'hallazgo.dart';

class InformeTexto {
  static const _estado = {
    EstadoHallazgo.confirmada: 'CONFIRMADO',
    EstadoHallazgo.sinProbar: 'POR COMPROBAR',
    EstadoHallazgo.duda: 'PUEDE SER FALSA ALARMA',
  };
  static const _gravedad = {
    Severidad.critica: 'crítica',
    Severidad.alta: 'alta',
    Severidad.media: 'media',
    Severidad.baja: 'baja',
    Severidad.info: 'informativa',
  };

  /// La línea entera: el trozo que casa (`eval(`) no dice nada por sí solo.
  static String _linea(String texto, Hallazgo h) {
    final l = texto.split('\n').elementAtOrNull(h.linea - 1)?.trim() ?? '';
    return l.contains(h.fragmento) && l.length <= 200 ? l : h.fragmento;
  }

  /// El informe y cuántos fallos hay confirmados.
  static Future<(String, int)> de(LocalRepo repo, CvePack? cve,
      {void Function(int hechos, int total)? avance}) async {
    final textos = {
      ...await repo.paraRevisar(),
      for (final n in repo.files.names) n: repo.files.contents(n),
    };
    final hs = AuditoriaSeguridad(cve: cve).revisar(textos).hallazgos;
    final r = [...await Demostrador(repo).demostrar(hs, avance: avance)]..sort((a, b) {
        final e = a.$1.estado.index.compareTo(b.$1.estado.index);
        return e != 0 ? e : b.$1.severidad.index.compareTo(a.$1.severidad.index);
      });
    final confirmados = r.where((x) => x.$1.estado == EstadoHallazgo.confirmada).length;
    final b = StringBuffer();
    // confirmada, duda, sinProbar: lo dudoso, al final.
    for (final e in [EstadoHallazgo.confirmada, EstadoHallazgo.sinProbar, EstadoHallazgo.duda]) {
      for (final (h, d) in r.where((x) => x.$1.estado == e)) {
        b
          ..writeln('${_estado[e]} · gravedad ${_gravedad[h.severidad]} · ${h.archivo}:${h.linea}')
          ..writeln('  ${h.descripcion}');
        // Una credencial no se enseña: los informes se comparten.
        if (h.cwe != 'CWE-798') b.writeln('  Código: ${_linea(textos[h.archivo] ?? '', h)}');
        if (d != null) b.writeln('  ${d.explicacion}');
        b
          ..writeln('  Arreglo: ${h.arreglo}')
          ..writeln();
      }
    }
    b.writeln('Archivos revisados: ${textos.length} · Fallos confirmados: $confirmados · '
        'Por mirar: ${r.length - confirmados}');
    b.writeln(cve == null
        ? 'Las dependencias no se han revisado: falta ${CvePack.recurso}.'
        : 'Dependencias: avisos publicados hasta el ${cve.fecha.day}/${cve.fecha.month}/${cve.fecha.year}.');
    b.write('Que no salga nada no demuestra que el proyecto sea seguro.');
    return ('$b', confirmados);
  }
}
