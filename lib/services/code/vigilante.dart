// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/vigilante.dart
//
// Un agente que trabaja solo necesita saber cuándo parar y a qué volver.

import 'cambios.dart';

/// Los papeles del equipo. Comparten un solo modelo, uno detrás de otro: cada
/// uno ve solo lo que necesita y responde con su propio formato, así que no hace
/// falta memoria para más de uno.
enum Papel {
  planificador('Planificador'),
  arquitecto('Arquitecto'),
  programador('Programador'),
  revisor('Revisor'),
  depurador('Depurador'),
  verificador('Verificador');

  final String nombre;
  const Papel(this.nombre);
}

/// Cuánto puede gastar una tarea. Sin límites, un modelo pequeño da vueltas
/// hasta vaciar la batería.
class Limites {
  final int llamadas;
  final Duration tiempo;
  const Limites({this.llamadas = 60, this.tiempo = const Duration(minutes: 45)});
}

/// Estado del proyecto al que se puede volver.
class PuntoControl {
  final String nombre;
  final Foto archivos;

  /// 0: escrito · 1: compila · 2: pasa las pruebas.
  final int nivel;
  const PuntoControl(this.nombre, this.archivos, this.nivel);
}

class Vigilante {
  final Limites limites;
  final DateTime Function() _ahora;
  late final DateTime _inicio = _ahora();
  Vigilante([this.limites = const Limites(), this._ahora = DateTime.now]);

  final gasto = <Papel, int>{};
  int llamadas = 0;

  /// Encargo con varias partes: cada una tiene sus propios límites, y todas
  /// juntas un tope, para que una que se atasca no deje a las demás sin turno.
  int _partes = 1, _llamadasAntes = 0;
  DateTime? _desde;
  void reparte(int partes) => _partes = partes.clamp(1, 3);

  /// Empieza otra parte. `false`: se ha gastado el tope de todo el encargo.
  bool otraParte() {
    _llamadasAntes += llamadas;
    if (_llamadasAntes >= limites.llamadas * _partes ||
        _ahora().difference(_inicio) >= limites.tiempo * _partes) {
      return false;
    }
    llamadas = 0;
    motivo = null;
    _desde = _ahora();
    _respuestas.clear();
    _estados.clear();
    puntos.clear();
    return true;
  }
  String? motivo;
  final _respuestas = <int, int>{};
  final _estados = <int, int>{};
  final puntos = <PuntoControl>[];

  bool get agotado => motivo != null || _mira();

  bool _mira() {
    if (llamadas >= limites.llamadas) {
      motivo = 'ha usado las ${limites.llamadas} respuestas que tiene por tarea';
    } else if (_ahora().difference(_desde ?? _inicio) >= limites.tiempo) {
      motivo = 'ha pasado el tiempo máximo (${limites.tiempo.inMinutes} minutos)';
    }
    return motivo != null;
  }

  /// Antes de cada llamada al modelo.
  void empieza(Papel p) {
    _inicio;
    llamadas++;
    gasto[p] = (gasto[p] ?? 0) + 1;
  }

  /// La misma respuesta larga una y otra vez no lleva a ningún sitio.
  void responde(String salida) {
    final t = salida.trim();
    if (t.length < 40) return;
    final n = _respuestas[t.hashCode] = (_respuestas[t.hashCode] ?? 0) + 1;
    if (n >= 10) motivo ??= 'el modelo repite la misma respuesta';
  }

  /// Volver a unos archivos que ya fallaron: A → B → A → B…
  void falla(Foto archivos) {
    final h = Object.hashAllUnordered(archivos.entries.map((e) => Object.hash(e.key, e.value)));
    final n = _estados[h] = (_estados[h] ?? 0) + 1;
    if (n >= 5) motivo ??= 'vuelve una y otra vez al mismo código que falla';
  }

  void guarda(String nombre, Foto archivos, int nivel) {
    if (puntos.isNotEmpty && puntos.last.nivel == nivel && mismaFoto(puntos.last.archivos, archivos)) return;
    puntos.add(PuntoControl(nombre, Foto.of(archivos), nivel));
    if (puntos.length > 12) puntos.remove(puntos.firstWhere((p) => p != mejor, orElse: () => puntos.first));
  }

  /// El último de los que llegaron más lejos.
  PuntoControl? get mejor {
    PuntoControl? m;
    for (final p in puntos) {
      if (m == null || p.nivel >= m.nivel) m = p;
    }
    return m;
  }

  String get resumen => Papel.values.where(gasto.containsKey).map((p) => '${p.nombre} ${gasto[p]}').join(' · ');
}

/// Un encargo con varias partes que la persona ya enumeró: se hace una detrás de
/// otra y lo que se consigue no se pierde si la siguiente falla.
abstract final class Partes {
  static final _item = RegExp(r'^\s*(?:[-*•]|\d{1,2}[.)])\s+(.{8,})$', multiLine: true);

  /// Al menos dos; vacío si el encargo es una sola cosa.
  static List<String> de(String encargo) {
    final l = [for (final m in _item.allMatches(encargo)) m[1]!.trim()];
    if (l.length < 2 || l.length > 12) return const [];
    final cabeza = encargo.substring(0, _item.firstMatch(encargo)!.start).trim();
    return [for (final x in l) cabeza.isEmpty ? x : '$x\n(Parte de: ${cabeza.length > 300 ? cabeza.substring(0, 300) : cabeza})'];
  }
}
