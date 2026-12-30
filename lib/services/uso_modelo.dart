// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/uso_modelo.dart

/// Quién puede reservar el modelo cargado durante una tarea completa.
enum UsuarioModelo {
  chat('El chat'),
  code('Intelligence Code'),

  /// La API local o el enlace con otro equipo, mientras responden: sin reserva, escribir
  /// en el chat cortaba su respuesta y el programa la daba por completa.
  otro('Otro programa o equipo'),

  /// Crear o retocar una imagen: el modelo del chat se suelta mientras dura.
  imagenes('El creador de imágenes');

  const UsuarioModelo(this.nombre);
  final String nombre;
}

/// Reserva del modelo cargado.
///
/// Solo hay un contexto y `GenerationCoordinator` **aborta** la generación en
/// curso cuando llega otra. Eso es correcto dentro del chat, pero hacía que
/// escribir en el chat cortase al agente de Code a mitad de un paso (y al
/// revés). La reserva dura toda la tarea, también entre dos generaciones.
class UsoModelo {
  UsuarioModelo? _titular;
  UsuarioModelo? get titular => _titular;

  /// Se llama al empezar y al terminar cada reserva. En Android mantiene viva
  /// la tarea con la app en segundo plano (`TrabajoEnCurso`).
  void Function(UsuarioModelo? titular)? alCambiar;

  /// `false` si ya está reservado, aunque sea por el mismo usuario: puede haber
  /// dos pantallas de Code abiertas (la pestaña y la del chat).
  bool ocupar(UsuarioModelo quien) {
    if (_titular != null) return false;
    _titular = quien;
    alCambiar?.call(quien);
    return true;
  }

  /// Sin efecto si el titular es otro.
  void liberar(UsuarioModelo quien) {
    if (_titular != quien) return;
    _titular = null;
    alCambiar?.call(null);
  }

  /// Aviso para [quien] si el modelo lo tiene otro; `null` si puede generar.
  /// `null` como [quien] es alguien sin reserva (la API local).
  String? impedimento(UsuarioModelo? quien) {
    final t = _titular;
    if (t == null || t == quien) return null;
    return '${t.nombre} está usando el modelo. Espera a que termine o detenlo.';
  }
}
