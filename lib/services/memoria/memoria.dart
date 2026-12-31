// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/memoria/memoria.dart
//
// MEMORIA A LARGO PLAZO, local. Datos que el usuario pide recordar («Recuerda
// que trabajo en Flutter») y que entran en las instrucciones del modelo en
// TODAS las conversaciones. Se guardan en el dispositivo (nunca salen) y se
// ven y borran en Ajustes → Memoria.
//
// Las instrucciones solo cambian cuando cambian los recuerdos: el prefijo del
// prompt se mantiene y el motor reutiliza lo ya procesado.

import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../boveda/boveda.dart';
import '../catalog/catalog_persistence.dart';

class Recuerdo {
  final String texto;
  final DateTime creado;
  const Recuerdo(this.texto, this.creado);

  Map<String, String> toJson() =>
      {'texto': texto, 'creado': creado.toIso8601String()};
}

class Memoria extends ChangeNotifier {
  Memoria._();
  static final Memoria instance = Memoria._();

  static const _clave = 'memoria.json';

  /// Tope de lo que entra en las instrucciones (caracteres): los más recientes.
  static const int maxChars = 1200;

  List<Recuerdo> _lista = [];
  bool _cargada = false;

  /// Lo guardado está cifrado y el sistema no da la clave: no se pisa.
  bool _intocable = false;

  List<Recuerdo> get recuerdos => List.unmodifiable(_lista);

  Future<void> cargar() async {
    if (_cargada) return;
    _cargada = true;
    try {
      final b = Boveda.instance;
      await b.abre();
      final guardado = await readCatalogFile(_clave);
      _intocable = b.protege(guardado);
      final s = guardado == null ? null : b.abreTexto(guardado);
      if (s != null) {
        if (b.cifra && !Boveda.cifrado(guardado!)) await writeCatalogFile(_clave, b.cierra(s));
        _lista = [
          for (final m in (jsonDecode(s) as List).cast<Map>())
            Recuerdo('${m['texto']}',
                DateTime.tryParse('${m['creado']}') ?? DateTime.now()),
        ];
      }
    } catch (_) {
      _lista = [];
    }
    notifyListeners();
  }

  Future<void> agregar(String texto) async {
    final t = texto.trim();
    if (t.isEmpty) return;
    await cargar();
    if (_lista.any((r) => r.texto.toLowerCase() == t.toLowerCase())) return;
    _lista.add(Recuerdo(t, DateTime.now()));
    await _guardar();
  }

  Future<void> borrar(Recuerdo r) async {
    _lista.remove(r);
    await _guardar();
  }

  Future<void> _guardar() async {
    if (!_intocable) {
      await writeCatalogFile(_clave,
          Boveda.instance.cierra(jsonEncode([for (final r in _lista) r.toJson()])));
    }
    notifyListeners();
  }

  /// Bloque para las instrucciones del modelo (vacío si no hay recuerdos).
  String bloque() => bloqueDe(_lista.map((r) => r.texto).toList());

  @visibleForTesting
  static String bloqueDe(List<String> textos) {
    if (textos.isEmpty) return '';
    final elegidos = <String>[];
    var usados = 0;
    for (final t in textos.reversed) {
      if (usados + t.length > maxChars) break;
      elegidos.insert(0, t);
      usados += t.length;
    }
    if (elegidos.isEmpty) return '';
    return '\n\nLo que el usuario te pidió recordar (tenlo en cuenta cuando '
        'sea pertinente):\n${elegidos.map((t) => '- $t').join('\n')}';
  }

  static final RegExp _pide = RegExp(
      r'^\s*(?:por\s+favor,?\s+)?recuerda(?:\s+que|:)\s+(.+)$',
      caseSensitive: false,
      dotAll: true);

  /// Lo que hay que recordar en [mensaje] («Recuerda que …»), o `null`.
  static String? extraer(String mensaje) {
    final m = _pide.firstMatch(mensaje);
    if (m == null) return null;
    var t = m.group(1)!.trim();
    t = t.replaceFirst(RegExp(r'[.!]+$'), '');
    if (t.length < 3 || t.length > 400) return null;
    return t[0].toUpperCase() + t.substring(1);
  }
}
