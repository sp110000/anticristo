// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// bin/cuerpo.dart · planear, revisar y ensayar misiones. Solo contra simuladores.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:anticristo_cuerpo/anticristo_cuerpo.dart';

const _ayuda = '''
cuerpo revisa  <ficha.json> <misión.json>      ¿se puede hacer? Enseña los pasos y la huella
cuerpo planea  <ficha.json> "<encargo>"        se lo pide a un modelo de este equipo
    --api http://127.0.0.1:8080/v1             (la clave, en ANTICRISTO_TOKEN)
    --guarda <misión.json>
cuerpo ejecuta <ficha.json> <misión.json> --aprobada <huella>
    --conecta 127.0.0.1:5760                   simulador de ArduPilot
    --ros ws://127.0.0.1:9090                  o de ROS 2, por rosbridge
    --semiancho <metros>                       medio ancho del robot
    --ritmo <n>                                si el simulador va n veces más deprisa
    --caja <archivo>                           dónde se guarda lo que pase
    Ctrl-C es el paro.
cuerpo caja    <archivo>                       ¿está entera la caja negra?

Esta versión no maneja máquinas de verdad: docs/27-cuerpo.md''';

Future<void> main(List<String> args) async {
  final sueltos = <String>[], o = <String, String>{};
  for (var i = 0; i < args.length; i++) {
    if (args[i].startsWith('--') && i + 1 < args.length) {
      o[args[i].substring(2)] = args[++i];
    } else {
      sueltos.add(args[i]);
    }
  }
  Never sal(String m, [int n = 2]) {
    stderr.writeln(m);
    exit(n);
  }

  if (sueltos.length < 2) sal(_ayuda);
  try {
    if (sueltos[0] == 'caja') {
      final r = CajaNegra.comprueba(File(sueltos[1]).readAsStringSync());
      if (r.mala != null) sal('Alterada a partir de la línea ${r.mala}.', 1);
      stdout.writeln('Entera: ${r.lineas} líneas${r.aMedias ? ', y una última a medias' : ''}.');
      return;
    }
    if (sueltos.length < 3) sal(_ayuda);
    final f = Ficha.deTexto(File(sueltos[1]).readAsStringSync());
    switch (sueltos[0]) {
      case 'revisa':
        stdout.writeln(_lee(sueltos[2], f, sal).resumen);
      case 'planea':
        final p = await Planificador(
                f,
                modeloLocal(Uri.parse(o['api'] ?? 'http://127.0.0.1:8080/v1'),
                    clave: Platform.environment['ANTICRISTO_TOKEN']))
            .planea(sueltos[2]);
        if (p.noPuedo != null) sal('No se puede: ${p.noPuedo}', 3);
        final m = p.mision;
        if (m == null) sal('No sale un plan válido en ${p.intentos} intentos:\n${p.errores.join('\n')}', 1);
        stdout.writeln('${m.resumen}\n(${p.intentos} ${p.intentos == 1 ? 'intento' : 'intentos'})');
        for (final a in p.avisos) {
          stdout.writeln('OJO: $a');
        }
        if (o['guarda'] case final g?) {
          File(g).writeAsStringSync(
              '${const JsonEncoder.withIndent('  ').convert({'motivo': m.motivo, 'pasos': [for (final x in m.pasos) x.json]})}\n');
        }
      case 'ejecuta':
        final m = _lee(sueltos[2], f, sal);
        final aprobada = o['aprobada'] ?? sal('Falta --aprobada: léela con «cuerpo revisa» y pásala si estás de acuerdo.');
        final ritmo = int.tryParse(o['ritmo'] ?? '1') ?? 1;
        final donde = (o['conecta'] ?? '127.0.0.1:5760').split(':');
        final Vehiculo v = o['ros'] != null
            ? await Ros.conecta(f, Uri.parse(o['ros']!), semiancho: double.tryParse(o['semiancho'] ?? '') ?? 0.2)
            : await Ardupilot.conecta(f, donde.first, int.parse(donde.last), ritmo: ritmo);
        final caja = CajaNegra(o['caja'] ?? 'caja-${DateTime.now().millisecondsSinceEpoch}.log');
        v.avisos.listen((s) {
          caja.anota('aviso', {'texto': s});
          stdout.writeln('    < $s');
        });
        final e = Ejecutor(v, caja, pausa: (d) => Future.delayed(d ~/ ritmo));
        e.dice.listen((s) => stdout.writeln('${(v.ahora / 1000).toStringAsFixed(1)} s  $s'));
        final c = ProcessSignal.sigint.watch().listen((_) => e.para());
        final r = await e.ejecuta(m, aprobada: aprobada);
        await c.cancel();
        caja.cierra();
        await v.cierra();
        stdout.writeln('$r\n${caja.ruta}');
        exit(r.fin == Final.completada ? 0 : 1);
      default:
        sal(_ayuda);
    }
  } on FichaInvalida catch (e) {
    sal('Ficha: ${e.motivo}', 1);
  } on FalloVehiculo catch (e) {
    sal(e.motivo, 1);
  } on FileSystemException catch (e) {
    sal('${e.path}: ${e.message}', 1);
  } on IOException catch (e) {
    sal('$e', 1);
  }
}

Mision _lee(String ruta, Ficha f, Never Function(String, [int]) sal) {
  final (m, e) = Mision.lee(File(ruta).readAsStringSync(), f);
  return m ?? sal('No se puede:\n${e.join('\n')}', 1);
}
