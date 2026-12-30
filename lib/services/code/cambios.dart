// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/cambios.dart
//
// Qué ha cambiado en la copia de trabajo. Es la única lista: el parche, guardar,
// deshacer, la sesión, el commit y la revisión salen de aquí.

/// Estado de los archivos tocados: ruta → contenido, o `null` si se ha borrado.
/// Lo que no aparece está como en el proyecto original.
typedef Foto = Map<String, String?>;

enum TipoCambio {
  nuevo('nuevo'),
  modificado('modificado'),
  borrado('borrado');

  final String nombre;
  const TipoCambio(this.nombre);
}

class Cambio {
  final String ruta;

  /// Contenido en el proyecto; `null` si el archivo es nuevo.
  final String? antes;

  /// Contenido en la copia; `null` si se borra.
  final String? despues;
  const Cambio(this.ruta, this.antes, this.despues);

  TipoCambio get tipo => antes == null
      ? TipoCambio.nuevo
      : despues == null
          ? TipoCambio.borrado
          : TipoCambio.modificado;

  /// «ruta», o «ruta (borrado)»: lo normal es modificar y no hace falta decirlo.
  String get etiqueta => tipo == TipoCambio.modificado ? ruta : '$ruta (${tipo.nombre})';
}

bool mismaFoto(Foto a, Foto b) =>
    a.length == b.length && a.entries.every((e) => b.containsKey(e.key) && b[e.key] == e.value);
