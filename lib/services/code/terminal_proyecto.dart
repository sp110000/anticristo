import 'memory_repo.dart';
import 'repository.dart';
import 'semantica.dart';

/// Órdenes internas. Ninguna cadena de la interfaz se pasa a un shell.
abstract final class TerminalProyecto {
  static const ayuda = '''Terminal de proyecto · copia de trabajo
ls [carpeta]       listar archivos
read ruta[:línea]  leer desde una línea
search texto       buscar texto literal
refs símbolo       definiciones y usos
definition ruta:línea:columna   definición en Dart, Python o TypeScript
references ruta:línea:columna   usos en el proyecto (hasta 40)
map ruta           símbolos y dependencias
impact ruta        ver cadenas de importaciones inversas
review             revisar el alcance del parche
doctor             ver las capacidades disponibles
queue add tarea | queue | queue run | queue drop
snapshot nombre | snapshots | restore nombre | forget nombre
metrics            consumo de la última tarea
status             resumen de la copia
diff [ruta]        parche sin guardar
test               ejecutar las pruebas disponibles
check              analizar archivos modificados
build              compilar Flutter web en una copia compatible
git status | git diff | git log | git branches | git worktree list
git worktree add nombre   crear copia de HEAD en disco (Linux)
clear              limpiar la consola y el historial
help               ver esta ayuda''';

  static String limitar(String texto) => texto.length <= 16000
      ? texto
      : '${texto.substring(0, 8000)}\n… salida abreviada …\n${texto.substring(texto.length - 8000)}';

  static Future<String> consultar(LocalRepo repo, String orden) async {
    final f = repo.files;
    final i = orden.indexOf(' ');
    final verbo = i < 0 ? orden : orden.substring(0, i);
    final arg = i < 0 ? '' : orden.substring(i + 1).trim();
    switch (verbo) {
      case 'help':
      case 'ayuda':
        return ayuda;
      case 'ls':
        final rutas = f.names.where((n) => n.startsWith(arg)).toList()..sort();
        return rutas.isEmpty ? 'Sin archivos' : rutas.join('\n');
      case 'read':
      case 'impact':
      case 'map':
        var ruta = arg;
        var linea = 1;
        final sufijo = RegExp(r':([0-9]+)$').firstMatch(arg);
        if (verbo == 'read' && sufijo != null && !f.names.contains(arg)) {
          ruta = arg.substring(0, sufijo.start);
          linea = int.tryParse(sufijo[1]!) ?? 0;
        }
        if (!f.names.contains(ruta)) return 'Archivo no disponible. Usa ls.';
        return f.execute({'tool': verbo, 'file': ruta, 'line': linea}, (_, a, b) async => false);
      case 'definition':
      case 'references':
        final punto = Semantica.posicion(arg);
        if (punto == null) return 'Uso: $verbo lib/archivo.dart:línea:columna (desde 1)';
        if (repo case ProyectoSemantico motor when motor.admiteLsp) {
          final resultados = await motor.localizar(punto, referencias: verbo == 'references');
          if (resultados.isEmpty) return 'Sin resultados del analizador dentro de la copia.';
          return [
            '${Semantica.motor(punto.ruta)} · $arg',
            for (final u in resultados)
              '${Semantica.mostrar(u)}  ${f.contents(u.ruta).split("\n")[u.linea - 1].trim()}',
          ].join('\n');
        }
        return 'Requiere una carpeta con analizador local en Linux aislado. Usa refs símbolo.';
      case 'refs':
      case 'search':
        if (arg.isEmpty) return 'Uso: $verbo texto';
        return f.execute({'tool': verbo, 'query': arg}, (_, a, b) async => false);
      case 'doctor':
        return [
          'Copia · ${f.names.length} archivos',
          'Pruebas · ${repo.canTest ? repo.suite : "sin ejecutor compatible"}',
          'Git · ${repo.git == null ? "no disponible" : "carpeta local"}',
          'Edición local · replace, batch, ancla por símbolo',
          if (repo case ProyectoSemantico motor when motor.admiteLsp)
            'Navegación · definition y references según los analizadores instalados',
          'Terminal · órdenes internas sin shell',
        ].join('\n');
      case 'review':
        if (f.modified.isEmpty) return 'Sin cambios';
        final g = f.graph;
        return [
          'Alcance estimado · ${f.modified.length} archivos · ${repo.suite}',
          for (final path in f.modified.take(12)) ...[
            '\n$path · ${f.contents(path).length - repo.original(path).length} caracteres netos',
            g.informe(path),
          ],
          if (f.modified.length > 12) 'Solo se muestran los primeros 12 archivos.',
        ].join('\n');
      case 'status':
        return [
          '${f.names.length} archivos · ${repo.suite}',
          if (f.modified.isEmpty) 'Sin cambios',
          for (final n in f.modified) '${f.created.contains(n) ? "Nuevo" : "Modificado"} · $n',
        ].join('\n');
      case 'diff':
        if (arg.isNotEmpty && !f.names.contains(arg)) return 'Archivo no disponible';
        if (arg.isNotEmpty && !f.modified.contains(arg)) return 'Sin cambios';
        final parche = repo.parche(arg.isEmpty ? null : [arg]);
        return parche.isEmpty ? 'Sin cambios' : parche;
      case 'git':
        if (!const {'status', 'diff', 'log', 'branches', 'worktree list'}.contains(arg)) return 'Usa git status, git diff, git log, git branches o git worktree list.';
        final git = repo.git;
        if (git == null) return 'Git requiere una carpeta local con repositorio.';
        final salida = await git.inspect(arg);
        return 'Disco · git $arg\n${salida.isEmpty ? "Sin resultados" : salida}';
      case 'check':
      case 'build':
        if (arg.isNotEmpty) break;
        if (verbo == 'check' && f.modified.isEmpty) return 'Sin cambios que analizar';
        final resultado = verbo == 'check' ? await repo.comprobar() : await repo.compilar();
        if (resultado == null) {
          return verbo == 'check' ? 'Sin diagnóstico concluyente para estos cambios.'
              : 'Compilación no disponible. Se necesita una carpeta Flutter web con SDK y aislamiento.';
        }
        return '${resultado.passed ? "OK" : "FALLO"} · $verbo\n${resultado.output}';
    }
    return 'Orden no disponible. Escribe help para ver las herramientas.';
  }
}
