// Copyright (c) 2026 Santiago Polo Ballesteros. Ver LICENSE.

/// Posiciones de la interfaz y la terminal, basadas en uno. El LSP usa
/// desplazamientos UTF-16 basados en cero.
typedef UbicacionCode = ({String ruta, int linea, int columna});

abstract interface class ProyectoSemantico {
  bool get admiteLsp;
  Future<List<UbicacionCode>> localizar(UbicacionCode origen, {bool referencias = false});
}

abstract final class Semantica {
  static bool compatible(String ruta) => RegExp(r'\.(dart|py|tsx?)$').hasMatch(ruta);
  static String motor(String ruta) => ruta.endsWith('.dart') ? 'Dart LSP'
      : ruta.endsWith('.py') ? 'Python · Jedi' : 'TypeScript';

  static UbicacionCode? posicion(String texto) {
    final m = RegExp(r'^(.+\.(?:dart|py|tsx?)):([1-9]\d{0,6}):([1-9]\d{0,6})$').firstMatch(texto);
    if (m == null) return null;
    return (ruta: m[1]!, linea: int.parse(m[2]!), columna: int.parse(m[3]!));
  }

  static String mostrar(UbicacionCode u) => '${u.ruta}:${u.linea}:${u.columna}';

  static bool valida(UbicacionCode u, String texto) {
    if (u.linea < 1 || u.columna < 1) return false;
    final lineas = texto.split('\n');
    if (u.linea > lineas.length) return false;
    final linea = lineas[u.linea - 1];
    if (u.columna > linea.length) return false;
    final codigo = linea.codeUnitAt(u.columna - 1);
    return codigo != 13 && !(codigo >= 0xdc00 && codigo <= 0xdfff);
  }
}
