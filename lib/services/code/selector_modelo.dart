// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/selector_modelo.dart
//
// Qué modelo de los que ya tiene la persona conviene para una tarea. Nunca se
// cargan dos a la vez: si el pequeño no puede, se cierra y se abre el siguiente.
import 'app_datos.dart';
import 'obra.dart';
import 'vigilante.dart';

enum Dificultad {
  facil('fácil'), media('media'), alta('alta');

  final String nombre;
  const Dificultad(this.nombre);

  static final _duro = RegExp(
      r'\b(arquitectura|refactoriz\w+|migra\w*|concurren\w+|rendimiento|seguridad|algoritmo|compilador|parser|'
      r'sincroniz\w+|todo el proyecto|varios archivos|protocolo|autenticaci[oó]n|transacci[oó]n)', caseSensitive: false);

  /// Por lo que pide y por el tamaño del proyecto. [archivos] de código.
  static Dificultad de(String encargo, {int archivos = 0}) {
    // En una app de registros el modelo solo decide los datos.
    if (archivos == 0 && Obra.pideFlutter.hasMatch(encargo) && AppDatos.pide(encargo)) return facil;
    var p = 0;
    if (_duro.hasMatch(encargo)) p += 2;
    if (Partes.de(encargo).length > 2) p += 2;
    if (encargo.length > 500) p++;
    if (encargo.length > 1200) p++;
    if (archivos > 60) p++;
    if (archivos > 400) p++;
    if (Obra.pideFlutter.hasMatch(encargo)) p++;
    if (Obra.rutas(encargo).length > 2) p++;
    return p >= 3 ? alta : p >= 1 ? media : facil;
  }
}

class ModeloLocal {
  final String ruta;
  final int bytes;

  /// Memoria del contexto (KV) para el tamaño que se va a usar, en MB.
  final int contextoMb;
  const ModeloLocal(this.ruta, this.bytes, {this.contextoMb = 400});

  String get nombre => ruta.split(RegExp(r'[/\\]')).last;
  bool get deCodigo => RegExp(r'cod(er|e)|devstral|starcoder|granite', caseSensitive: false).hasMatch(nombre);

  /// Sirve para escribir texto, no para buscar ni para leer imágenes.
  bool get genera => !RegExp(r'(^|[-_])(e5|bge|embed\w*|mmproj|reranker|ocr)', caseSensitive: false).hasMatch(nombre);

  /// Miles de millones de parámetros: por el nombre o, si no lo dice, por lo que
  /// ocupa con la compresión habitual (Q4).
  double get tamano {
    final m = RegExp(r'(?<![\w.])[a-z]?(\d+(?:\.\d+)?)\s*b(?![a-z0-9])', caseSensitive: false).firstMatch(nombre);
    return m != null ? double.parse(m[1]!) : bytes / 0.62e9;
  }

  /// Pesos, contexto y lo que usa el motor para calcular.
  int get necesitaMb => bytes ~/ 1048576 + contextoMb + 350;
}

typedef Eleccion = ({ModeloLocal modelo, String porque});

abstract final class SelectorModelo {
  /// Del que se prueba primero al último. Vacío si no cabe ninguno.
  /// [libreMb]: memoria que se puede usar ahora sin echar a otras apps.
  static List<Eleccion> orden(List<ModeloLocal> modelos, Dificultad d, {required int libreMb, int nucleos = 4}) {
    final caben = modelos.where((m) => m.genera && m.necesitaMb <= libreMb * .9).toList()
      ..sort((a, b) => a.tamano != b.tamano ? a.tamano.compareTo(b.tamano) : (a.deCodigo ? 0 : 1) - (b.deCodigo ? 0 : 1));
    if (caben.isEmpty) return const [];
    // Por debajo de 1,2B no se ha visto que ninguno programe; se usa si no hay más.
    var sirven = caben.where((m) => m.tamano >= 1.2).toList();
    if (sirven.isEmpty) sirven = caben;
    final codigo = sirven.where((m) => m.deCodigo).toList();
    // Uno de código gana a otro general hasta del doble de tamaño.
    if (codigo.isNotEmpty) {
      sirven = sirven.where((m) => m.deCodigo || m.tamano > codigo.last.tamano * 2).toList();
    }
    // Sin GPU y con pocos núcleos, uno grande tarda más de lo que nadie espera.
    final tope = nucleos <= 2 ? 3.5 : nucleos <= 4 ? 9.5 : 40.0;
    final rapidos = sirven.where((m) => m.tamano <= tope).toList();
    if (rapidos.isNotEmpty) sirven = rapidos;
    final deseado = switch (d) { Dificultad.facil => 1.2, Dificultad.media => 2.8, Dificultad.alta => 100.0 };
    var i = sirven.indexWhere((m) => m.tamano >= deseado);
    if (i < 0) i = sirven.length - 1;
    return [
      for (final (n, m) in sirven.skip(i).indexed)
        (modelo: m, porque: n == 0
            ? 'dificultad ${d.nombre}, necesita ${m.necesitaMb} MB y hay $libreMb MB libres'
            : 'el anterior no lo resolvió')
    ];
  }
}
