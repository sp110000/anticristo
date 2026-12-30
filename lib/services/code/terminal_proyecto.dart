import 'memory_repo.dart';
import 'repository.dart';

/// Órdenes internas. Ninguna cadena de la interfaz se pasa a un shell.
abstract final class TerminalProyecto {
  static const ayuda = '''Terminal de proyecto · copia de trabajo
ls [carpeta]       listar archivos
read ruta[:línea]  leer desde una línea
search texto       buscar texto literal
refs símbolo       definiciones y usos
map ruta           símbolos y dependencias
status             resumen de la copia
diff [ruta]        parche sin guardar
test               ejecutar las pruebas disponibles
check              analizar archivos modificados
build              compilar Flutter web en una copia compatible
git status | git diff | git log   consultar el disco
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
      case 'refs':
      case 'search':
        if (arg.isEmpty) return 'Uso: $verbo texto';
        return f.execute({'tool': verbo, 'query': arg}, (_, a, b) async => false);
      case 'status':
        return [
          '${f.names.length} archivos · ${repo.suite}',
          if (!f.conCambios) 'Sin cambios',
          for (final c in repo.cambios) '${c.tipo.nombre[0].toUpperCase()}${c.tipo.nombre.substring(1)} · ${c.ruta}',
        ].join('\n');
      case 'diff':
        if (arg.isNotEmpty && !f.names.contains(arg) && !f.deleted.contains(arg)) return 'Archivo no disponible';
        if (arg.isNotEmpty && !f.modified.contains(arg) && !f.deleted.contains(arg)) return 'Sin cambios';
        final parche = repo.parche(arg.isEmpty ? null : [arg]);
        return parche.isEmpty ? 'Sin cambios' : parche;
      case 'git':
        if (!const {'status', 'diff', 'log'}.contains(arg)) return 'Usa git status, git diff o git log.';
        final git = repo.git;
        if (git == null) return 'Git requiere una carpeta local con repositorio.';
        final salida = await git.inspect(arg);
        return 'Disco · git $arg\n${salida.isEmpty ? "Sin resultados" : salida}';
      case 'check':
      case 'build':
        if (arg.isNotEmpty) break;
        if (verbo == 'check' && !f.conCambios) return 'Sin cambios que analizar';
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
