// ¿Encuentra Code los archivos de un encargo? Usa los commits del repositorio: el
// título hace de encargo y los archivos de lib/ que cambió, de respuesta.
//
//   dart run tool/mide_busqueda.dart          (todo lo que ve Code)
//   dart run tool/mide_busqueda.dart lib      (solo lib, test y bin)
//
// Necesita la historia (`git fetch --unshallow`). Los archivos son los de ahora,
// no los de cada commit: sirve para comparar dos versiones, no como cifra absoluta.
import 'dart:io';

import 'package:vierordt/services/code/code_agent.dart';
import 'package:vierordt/services/code/filtro_fuentes.dart';
import 'package:vierordt/services/code/project_team.dart';

Future<void> main(List<String> args) async {
  final w = CodeWorkspace(limit: maxArchivosEscritorio);
  final filtro = FiltroFuentes()..ignorar('', File('.gitignore').readAsStringSync());
  for (final f in Directory.current.listSync(recursive: true, followLinks: false).whereType<File>()) {
    final n = f.path.substring(Directory.current.path.length + 1);
    if (n.startsWith('third_party/') || n.contains('/src/llama.cpp/') || !filtro.fichero(n)) continue;
    if (args.contains('lib') && !RegExp(r'^(lib|test|bin)/').hasMatch(n)) continue;
    try {
      w.add(n, f.readAsStringSync());
    } on FormatException {
      continue; // grande o binario
    } on FileSystemException {
      continue;
    }
  }
  final log = (await Process.run('git', ['log', '--no-merges', '--format=%x01%s', '--name-only'])).stdout as String;
  final casos = <(String, Set<String>)>[];
  for (final c in log.split('\x01').skip(1)) {
    final l = c.trim().split('\n');
    final f = {
      for (final x in l.skip(1))
        if (x.startsWith('lib/') && x.endsWith('.dart') && x != 'lib/app_version.dart' && w.names.contains(x)) x
    };
    if (f.isNotEmpty && f.length <= 4 && l.first.length > 15) casos.add((l.first, f));
  }
  final indice = ProjectIndex();
  final reloj = Stopwatch()..start();
  await indice.rank(w, 'primera', stopped: () => false);
  final primera = reloj.elapsedMilliseconds;
  var acierto = 0, cobertura = 0.0, mrr = 0.0;
  for (final (encargo, buenos) in casos) {
    final r = await indice.rank(w, encargo, stopped: () => false);
    final n = r.where(buenos.contains).length;
    if (n > 0) acierto++;
    cobertura += n / buenos.length;
    final i = r.indexWhere(buenos.contains);
    if (i >= 0) mrr += 1 / (i + 1);
  }
  String p(num x) => (x / casos.length).toStringAsFixed(3);
  stdout.writeln('${casos.length} encargos · ${w.names.length} archivos · primera vez $primera ms\n'
      'alguno entre los 8 primeros ${p(acierto)} · cuántos de ellos ${p(cobertura)} · puesto (MRR) ${p(mrr)}');
}
