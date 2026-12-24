// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Lee las imágenes de los documentos con el modelo de visión y devuelve
// Markdown: texto seguido, tablas y los datos de los gráficos.

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:logging/logging.dart';

import '../documentos/claves.dart';
import '../documentos/procesador_documentos.dart';
import 'motor_vision.dart';
import 'vision_model.dart';

class LectorVision implements LectorImagenes {
  LectorVision(this._motor);

  static final _log = Logger('LectorVision');

  final MotorVision _motor;
  Timer? _reposo;

  /// Lo que se espera sin leer nada antes de liberar la memoria.
  static const reposo = Duration(seconds: 45);

  // ── El de la app ──────────────────────────────────────────────────────────

  static final MotorVision? motor = crearMotorVision();

  /// Avisa al instalarlo, para que la pantalla se repinte.
  static final activo = ValueNotifier(false);

  /// Al arrancar: si está instalado, pasa a leer las imágenes.
  static Future<void> iniciar() async {
    try {
      if (await motor?.instalado() ?? false) _usar();
    } catch (e) {
      _log.warning('No se pudo comprobar el modelo de imágenes: $e');
    }
  }

  static Future<void> instalar(
      {void Function(double progreso)? onProgress}) async {
    await motor!.instalar(onProgress: onProgress);
    _usar();
  }

  static void _usar() {
    final l = LectorVision(motor!);
    ProcesadorDocumentos.lectorImagenes = () => l;
    activo.value = true;
  }

  // ── Lectura ───────────────────────────────────────────────────────────────

  @override
  bool get disponible => true;

  @override
  Future<String> leer(Uint8List imagen, {bool pagina = false}) async {
    _reposo?.cancel();
    try {
      final texto = sinBucle(await _motor.leer(imagen, TareaVision.texto));
      final lineas = [
        for (final l in texto.split('\n'))
          if (l.trim().isNotEmpty) l.trim()
      ];
      // Casi todo celdas sueltas: es una tabla y hay que saber qué va con qué.
      final cortas = lineas.where((l) => l.length <= 25).length;
      if (lineas.length >= 8 && cortas >= lineas.length * 0.6) {
        final t = tablaDeOtsl(await _motor.leer(imagen, TareaVision.tabla));
        if (t != null && _coincide(t, texto)) return t;
      }
      // Una figura con números: los datos del gráfico, cada uno con su nombre.
      if (!pagina &&
          lineas.length <= 40 &&
          lineas.where((l) => RegExp(r'^[\d.,%\s€$-]+$').hasMatch(l)).length >=
              2) {
        final g =
            tablaDeGrafico(await _motor.leer(imagen, TareaVision.grafico));
        // Sin la cabecera: el modelo la pone de su cosecha.
        if (g != null && _coincide(g.split('\n').skip(2).join('\n'), texto)) {
          return '$texto\n\n$g';
        }
      }
      return texto;
    } finally {
      _reposo = Timer(reposo, () => unawaited(_motor.soltar()));
    }
  }

  /// El modelo puede inventar celdas: solo se acepta una tabla si al menos
  /// nueve de cada diez de sus palabras y cifras están en el texto leído.
  static bool _coincide(String tabla, String texto) {
    Set<String> partes(String s) => {
          for (final m in RegExp(r'[\p{L}\p{M}\d]+', unicode: true)
              .allMatches(plegar(s)))
            m[0]!
        };
    final hay = partes(texto), t = partes(tabla);
    return t.isNotEmpty && t.where(hay.contains).length >= t.length * 0.9;
  }
}

/// Corta el final cuando el modelo se queda repitiendo lo mismo.
String sinBucle(String t) {
  final l = t.split('\n');
  for (var i = 0; i + 5 < l.length; i++) {
    if (l[i].trim().length > 3 && l.skip(i).take(6).every((x) => x == l[i])) {
      return l.take(i + 1).join('\n');
    }
  }
  return t.trim();
}

/// Tabla en OTSL (`<fcel>a<fcel>b<nl>…`) → Markdown. Las celdas unidas repiten
/// su texto: así cada fila se entiende sola. `null` si no hay tabla.
String? tablaDeOtsl(String otsl) {
  final filas = <List<String>>[];
  for (final linea in otsl.split('<nl>')) {
    final fila = <String>[];
    for (final m
        in RegExp(r'<(fcel|ecel|lcel|ucel|xcel|ched|rhed|srow)>([^<]*)')
            .allMatches(linea)) {
      final texto = m[2]!.trim();
      final arriba = filas.isNotEmpty && fila.length < filas.last.length
          ? filas.last[fila.length]
          : '';
      fila.add(switch (m[1]) {
        'lcel' => fila.isEmpty ? '' : fila.last,
        'ucel' || 'xcel' => arriba,
        _ => texto,
      });
    }
    if (fila.any((c) => c.isNotEmpty)) filas.add(fila);
  }
  if (filas.length < 2) return null;
  // Una primera fila con un solo texto a todo lo ancho es el título.
  final titulo = filas.first.length > 1 && filas.first.toSet().length == 1
      ? filas.removeAt(0).first
      : null;
  final t = _markdown(filas);
  return t == null || titulo == null ? t : '$titulo\n\n$t';
}

/// Datos de un gráfico (`Mes | Visitas` por línea) → Markdown.
String? tablaDeGrafico(String t) => _markdown([
      for (final l in t.split('\n'))
        if (l.contains('|')) [for (final c in l.split('|')) c.trim()]
    ]);

String? _markdown(List<List<String>> filas) {
  if (filas.length < 2) return null;
  final n = filas.fold(0, (m, f) => f.length > m ? f.length : m);
  if (n < 2) return null;
  String fila(List<String> f) => '| ${[
        for (var i = 0; i < n; i++)
          i < f.length ? f[i].replaceAll('|', '/') : ''
      ].join(' | ')} |';
  return [
    fila(filas.first),
    '|${' --- |' * n}',
    for (final f in filas.skip(1)) fila(f)
  ].join('\n');
}
