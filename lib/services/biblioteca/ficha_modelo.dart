// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/biblioteca/ficha_modelo.dart
//
// Lo que se sabe de un GGUF de la biblioteca: lo que dice su cabecera y hasta
// dónde ha llegado DE VERDAD en este dispositivo. Reconocer un archivo no es
// cargarlo, cargarlo no es generar, y generar no es resolver una tarea.

import 'dart:math' as math;
import 'dart:typed_data';

import '../chat_template.dart';
import 'arquitecturas.dart';

enum NivelModelo {
  reconocido('Reconocido', 'La cabecera GGUF es válida'),
  cargado('Carga', 'El motor lo ha cargado en este dispositivo'),
  genera('Genera texto', 'Ha generado texto en este dispositivo'),
  resuelve('Resuelve tareas',
      'Ha completado una tarea de Code con herramientas y pruebas');

  const NivelModelo(this.titulo, this.detalle);
  final String titulo, detalle;
}

class FichaModelo {
  /// Ruta (nativo) o localizador OPFS/URL (web).
  final String locator;
  final String nombre;
  final int bytes;
  final String? arquitectura;
  final String? cuantizacion;
  final String? parametros;
  final int? contextoMaximo;
  final int? capas;

  /// Bytes de caché KV por token de contexto (16 bits por valor).
  final int? kvPorToken;
  final String? jinja;
  final ChatTemplate plantilla;

  /// La plantilla viene de una familia conocida y no de un valor supuesto.
  final bool plantillaSegura;

  NivelModelo nivel;

  /// Motor con el que se alcanzó [nivel] (al cambiar de motor se comprueba de
  /// nuevo).
  String? motor;
  String? ultimoError;

  /// Medidas reales de la última carga y generación.
  int? cargaMs;
  double? tokensPorSegundo;
  int? ramMb;

  FichaModelo({
    required this.locator,
    required this.nombre,
    required this.bytes,
    this.arquitectura,
    this.cuantizacion,
    this.parametros,
    this.contextoMaximo,
    this.capas,
    this.kvPorToken,
    this.jinja,
    this.plantilla = ChatTemplate.chatml,
    this.plantillaSegura = false,
    this.nivel = NivelModelo.reconocido,
    this.motor,
    this.ultimoError,
    this.cargaMs,
    this.tokensPorSegundo,
    this.ramMb,
  });

  /// Memoria estimada para [contexto] tokens: pesos + caché KV + 350 MB de
  /// trabajo. Es una estimación; [ramMb] es lo medido.
  int memoriaMb(int contexto) {
    final ctx = contextoMaximo == null ? contexto : math.min(contexto, contextoMaximo!);
    return (bytes + (kvPorToken ?? 262144) * ctx) ~/ (1024 * 1024) + 350;
  }

  /// `null` si el motor no conoce la arquitectura o no es de texto.
  String? get avisoArquitectura {
    final a = arquitectura;
    if (a == null) return 'No se pudo leer la arquitectura.';
    if (arquitecturasSinTexto.contains(a)) return 'Es un modelo auxiliar ($a): no genera texto.';
    if (!arquitecturasDelMotor.contains(a)) {
      return 'La arquitectura «$a» no figura en el motor incluido: es probable que no cargue.';
    }
    return null;
  }

  Map<String, dynamic> toJson() => {
        'locator': locator,
        'nombre': nombre,
        'bytes': bytes,
        'arquitectura': arquitectura,
        'cuantizacion': cuantizacion,
        'parametros': parametros,
        'contextoMaximo': contextoMaximo,
        'capas': capas,
        'kvPorToken': kvPorToken,
        'jinja': jinja,
        'plantilla': plantilla.name,
        'plantillaSegura': plantillaSegura,
        'nivel': nivel.name,
        'motor': motor,
        'cargaMs': cargaMs,
        'tokensPorSegundo': tokensPorSegundo,
        'ramMb': ramMb,
      };

  factory FichaModelo.fromJson(Map<String, dynamic> j) => FichaModelo(
        locator: j['locator'] as String,
        nombre: j['nombre'] as String,
        bytes: (j['bytes'] as num).toInt(),
        arquitectura: j['arquitectura'] as String?,
        cuantizacion: j['cuantizacion'] as String?,
        parametros: j['parametros'] as String?,
        contextoMaximo: (j['contextoMaximo'] as num?)?.toInt(),
        capas: (j['capas'] as num?)?.toInt(),
        kvPorToken: (j['kvPorToken'] as num?)?.toInt(),
        jinja: j['jinja'] as String?,
        plantilla: ChatTemplate.values.asNameMap()[j['plantilla']] ?? ChatTemplate.chatml,
        plantillaSegura: j['plantillaSegura'] == true,
        nivel: NivelModelo.values.asNameMap()[j['nivel']] ?? NivelModelo.reconocido,
        motor: j['motor'] as String?,
        cargaMs: (j['cargaMs'] as num?)?.toInt(),
        tokensPorSegundo: (j['tokensPorSegundo'] as num?)?.toDouble(),
        ramMb: (j['ramMb'] as num?)?.toInt(),
      );

  /// Ficha a partir de los primeros bytes del archivo. Lanza [FormatException]
  /// si no es un GGUF. Una cabecera cortada en el vocabulario no importa: los
  /// datos de arquitectura van antes.
  factory FichaModelo.leer(Uint8List cabecera,
      {required String locator, required String nombre, required int bytes}) {
    final m = leerMetadatosGguf(cabecera);
    final arq = m['general.architecture'] as String?;
    int? entero(String clave) {
      final v = m['$arq.$clave'];
      if (v is num) return v.toInt();
      // Hay modelos con un valor por capa: el mayor es el prudente.
      if (v is List && v.isNotEmpty) return v.whereType<num>().fold<int>(0, (a, b) => math.max(a, b.toInt()));
      return null;
    }

    final capas = entero('block_count');
    final cabezas = entero('attention.head_count');
    final kv = entero('attention.head_count_kv') ?? cabezas;
    final emb = entero('embedding_length');
    final clave = entero('attention.key_length') ??
        (emb != null && cabezas != null && cabezas > 0 ? emb ~/ cabezas : null);
    final jinja = m['tokenizer.chat_template'] as String?;
    final plantilla = resolveTemplate(jinja: jinja, name: nombre);
    final segura = plantilla == ChatTemplate.propia ||
        (detectFromJinja(jinja) ?? detectFromName(nombre)) != null;
    return FichaModelo(
      locator: locator,
      nombre: nombre,
      bytes: bytes,
      arquitectura: arq,
      cuantizacion: _cuantizacion(m['general.file_type'], nombre),
      parametros: m['general.size_label'] as String?,
      contextoMaximo: entero('context_length'),
      capas: capas,
      kvPorToken: capas != null && kv != null && clave != null
          ? capas * kv * clave * 2 * 2
          : null,
      jinja: jinja,
      plantilla: plantilla,
      plantillaSegura: segura,
    );
  }

  static String? _cuantizacion(Object? tipo, String nombre) {
    final n = RegExp(
            r'(?:^|[-_.])((?:IQ|Q|TQ)\d(?:_[0-9A-Z]+)*|F16|BF16|F32)(?=[-_.]|$)',
            caseSensitive: false)
        .firstMatch(nombre.replaceAll(RegExp(r'\.gguf$', caseSensitive: false), ''));
    const tipos = {
      0: 'F32', 1: 'F16', 2: 'Q4_0', 3: 'Q4_1', 7: 'Q8_0', 8: 'Q5_0',
      9: 'Q5_1', 10: 'Q2_K', 11: 'Q3_K_S', 12: 'Q3_K_M', 13: 'Q3_K_L',
      14: 'Q4_K_S', 15: 'Q4_K_M', 16: 'Q5_K_S', 17: 'Q5_K_M', 18: 'Q6_K',
      19: 'IQ2_XXS', 20: 'IQ2_XS', 21: 'Q2_K_S', 22: 'IQ3_XS', 23: 'IQ3_XXS',
      24: 'IQ1_S', 25: 'IQ4_NL', 26: 'IQ3_S', 27: 'IQ3_M', 28: 'IQ2_S',
      29: 'IQ2_M', 30: 'IQ4_XS', 31: 'IQ1_M', 32: 'BF16', 36: 'TQ1_0',
      37: 'TQ2_0',
    };
    return tipos[tipo] ?? n?[1]?.toUpperCase();
  }
}

/// Metadatos escalares (y listas numéricas cortas) de la cabecera de un GGUF.
Map<String, Object?> leerMetadatosGguf(Uint8List cabecera) {
  final d = ByteData.sublistView(cabecera);
  if (cabecera.length < 24 || d.getUint32(0, Endian.little) != 0x46554747) {
    throw const FormatException('No es un archivo GGUF');
  }
  if (d.getUint32(4, Endian.little) < 2) {
    throw const FormatException('Versión GGUF no compatible');
  }
  final out = <String, Object?>{};
  final r = LectorGguf(cabecera)..saltar(16);
  try {
    final n = r.u64();
    for (var i = 0; i < n; i++) {
      final clave = r.str();
      out[clave] = r.valor(r.u32());
    }
  } on RangeError {
    // Cabecera cortada: vale lo leído hasta aquí.
  }
  return out;
}
