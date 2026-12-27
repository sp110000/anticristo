// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/seguridad/hallazgo.dart
//
// Un hallazgo de seguridad y su estado. El estado es lo que diferencia a
// Intelligence de los analizadores que ahogan en falsos positivos: una coincidencia
// estática NO es una vulnerabilidad confirmada. Solo se marca «confirmada» cuando
// hay una prueba que la demuestra (demostrador.dart). Mientras tanto es «sinProbar».

/// Gravedad orientativa de un hallazgo (escala CVSS simplificada).
enum Severidad { info, baja, media, alta, critica }

/// Qué sabemos del hallazgo, con el mismo criterio que usa Intelligence Code.
enum EstadoHallazgo {
  /// Demostrada con una prueba que la dispara (o formato inequívoco, p. ej. una
  /// clave privada en claro).
  confirmada,

  /// Indicios fuertes, pero sin prueba que la dispare: puede ser un falso positivo.
  duda,

  /// Detectada por patrón estático; aún no se ha intentado demostrar.
  sinProbar,
}

/// Un hallazgo localizado en un archivo.
class Hallazgo {
  /// Identificador de la regla que lo encontró (p. ej. `js-eval`).
  final String regla;

  /// Clasificación CWE cuando aplica (p. ej. `CWE-95`).
  final String? cwe;

  final Severidad severidad;
  final EstadoHallazgo estado;

  /// Ruta del archivo, relativa a la raíz del proyecto.
  final String archivo;

  /// Línea (desde 1) donde se detectó.
  final int linea;

  /// El fragmento exacto que disparó la regla (una línea, recortada).
  final String fragmento;

  /// Explicación en español de por qué es un riesgo.
  final String descripcion;

  /// Cómo arreglarlo (semilla de la «cura»; el arreglo verificado llega después).
  final String arreglo;

  const Hallazgo({
    required this.regla,
    required this.severidad,
    required this.estado,
    required this.archivo,
    required this.linea,
    required this.fragmento,
    required this.descripcion,
    required this.arreglo,
    this.cwe,
  });

  /// Encargo para Intelligence Code. Sin el fragmento, que podría ser una
  /// credencial, ni la explicación: Code toma cada frase por una exigencia.
  String get encargo => '@$archivo:$linea Corrige el fallo de seguridad ${cwe ?? regla} de esta '
      'línea sin cambiar lo que hace con datos normales. $arreglo';

  /// Copia cambiando solo el estado, tras intentar demostrarlo.
  Hallazgo con(EstadoHallazgo nuevo) => Hallazgo(
        regla: regla,
        severidad: severidad,
        estado: nuevo,
        archivo: archivo,
        linea: linea,
        fragmento: fragmento,
        descripcion: descripcion,
        arreglo: arreglo,
        cwe: cwe,
      );

  @override
  String toString() => '[$estado/${severidad.name}] $archivo:$linea '
      '${cwe ?? regla} · $fragmento';
}
