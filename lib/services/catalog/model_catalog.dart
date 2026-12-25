// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/catalog/model_catalog.dart
//
// Catálogo de modelos GGUF recomendados y selección automática según el
// dispositivo. Lógica pura (sin Flutter ni E/S), probada en
// `test/model_catalog_test.dart`.
//
// Diseño para "mantenerla vigente actualizando": el catálogo es DATOS, no
// código. Hoy viaja empaquetado ([ModelCatalog.bundled]); `fromJson` y
// `newerThan` dejan lista la actualización desde un manifiesto JSON sin
// publicar una versión nueva de la app.

import '../chat_template.dart';
import '../partes_gguf.dart';

/// Un modelo del catálogo.
class CatalogEntry {
  final String id;
  final String displayName;

  /// Tamaño del fichero GGUF en MB (aprox.).
  final int sizeMb;

  /// RAM total mínima del dispositivo (MB) para recomendarlo.
  final int minRamMb;

  final String url;

  /// SHA-256 esperado (hex). `null` = sin verificación de integridad.
  final String? sha256;

  /// Modelo repartido en varios archivos: SHA-256 de cada parte, en orden.
  /// [url] es la primera (`…-00001-of-0000N.gguf`) y [sha256] queda vacío, así
  /// las versiones que no saben bajar partes descartan la entrada.
  final List<String> partes;

  final ChatTemplate template;

  /// Calidad relativa (mayor = mejor). Decide entre los modelos que caben en el
  /// dispositivo; no tiene por qué coincidir con el tamaño.
  final int quality;

  /// Plataformas excluidas (p. ej. `web` para modelos que superan lo que un
  /// navegador gestiona con holgura).
  final Set<String> excludedPlatforms;

  const CatalogEntry({
    required this.id,
    required this.displayName,
    required this.sizeMb,
    required this.minRamMb,
    required this.url,
    this.sha256,
    this.partes = const [],
    required this.template,
    required this.quality,
    this.excludedPlatforms = const {},
  });

  /// Requisitos mínimos para ofrecer la descarga: HTTPS y checksum.
  bool get isValid =>
      id.isNotEmpty &&
      url.startsWith('https://') &&
      (partes.isEmpty
          ? sha256 != null && _sha.hasMatch(sha256!)
          : partes.every(_sha.hasMatch) &&
              partesGguf(url).length == partes.length) &&
      sizeMb > 0;

  static final _sha = RegExp(r'^[0-9a-f]{64}$');

  /// Nombre del archivo (o de la primera parte) en la carpeta de modelos.
  String get fileName => partes.isEmpty
      ? '$id.gguf'
      : '$id-00001-of-${'${partes.length}'.padLeft(5, '0')}.gguf';

  Map<String, dynamic> toJson() => {
        'id': id,
        'displayName': displayName,
        'sizeMb': sizeMb,
        'minRamMb': minRamMb,
        'url': url,
        if (partes.isEmpty) 'sha256': sha256 else 'partes': partes,
        'template': template.name,
        'quality': quality,
        if (excludedPlatforms.isNotEmpty)
          'excludedPlatforms': excludedPlatforms.toList()..sort(),
      };

  factory CatalogEntry.fromJson(Map<String, dynamic> j) => CatalogEntry(
        id: j['id'] as String,
        displayName: j['displayName'] as String,
        sizeMb: (j['sizeMb'] as num).toInt(),
        minRamMb: (j['minRamMb'] as num).toInt(),
        url: j['url'] as String,
        sha256: j['sha256'] as String?,
        partes: ((j['partes'] as List?) ?? const []).cast<String>(),
        template:
            ChatTemplate.values.byName(j['template'] as String? ?? 'chatml'),
        quality: (j['quality'] as num?)?.toInt() ?? 0,
        excludedPlatforms: {
          ...((j['excludedPlatforms'] as List?) ?? const []).cast<String>()
        },
      );
}

/// Perfil del dispositivo usado para recomendar.
class DeviceProfile {
  /// `android`, `ios`, `web`, `macos`, `windows`, `linux`.
  final String platform;

  /// RAM total en MB; `null` si la plataforma no permite leerla.
  final int? totalRamMb;

  const DeviceProfile({required this.platform, this.totalRamMb});

  /// RAM supuesta cuando no se puede medir: conservadora (gama media móvil).
  static const int assumedRamMb = 4096;

  int get effectiveRamMb => totalRamMb ?? assumedRamMb;
}

class ModelCatalog {
  /// Versión del catálogo; un manifiesto remoto solo sustituye al local si es
  /// más nuevo.
  final int version;
  final List<CatalogEntry> entries;

  const ModelCatalog({required this.version, required this.entries});

  /// Lee un manifiesto. Es **tolerante por entrada**: una entrada inválida o de
  /// una familia que esta versión de la app no conoce se descarta en vez de
  /// invalidar todo el catálogo (un manifiesto nuevo no debe romper apps
  /// antiguas). Solo se aceptan descargas HTTPS con SHA-256.
  factory ModelCatalog.fromJson(Map<String, dynamic> j) {
    final entries = <CatalogEntry>[];
    for (final e in (j['models'] as List? ?? const [])) {
      try {
        final entry = CatalogEntry.fromJson(e as Map<String, dynamic>);
        if (entry.isValid) entries.add(entry);
      } catch (_) {
        // Entrada mal formada o plantilla desconocida: se ignora.
      }
    }
    return ModelCatalog(
        version: (j['version'] as num).toInt(), entries: entries);
  }

  Map<String, dynamic> toJson() => {
        'version': version,
        'models': [for (final e in entries) e.toJson()],
      };

  CatalogEntry? byId(String id) {
    for (final e in entries) {
      if (e.id == id) return e;
    }
    return null;
  }

  bool newerThan(ModelCatalog other) => version > other.version;

  /// Recomienda el modelo de **mayor calidad** que el dispositivo soporta con
  /// holgura (`minRamMb`). Si ninguno cabe, devuelve el más pequeño compatible
  /// (mejor un modelo modesto que ninguno). `null` solo si no hay entradas para
  /// la plataforma.
  CatalogEntry? recommend(DeviceProfile device) {
    final candidates = entries
        .where((e) => !e.excludedPlatforms.contains(device.platform))
        .toList();
    if (candidates.isEmpty) return null;
    final ram = device.effectiveRamMb;
    // En web la inferencia es WebAssembly en CPU (sin GPU): aunque haya RAM, un
    // modelo de 3B tarda minutos en leer un PDF. Se recomienda como mucho uno
    // de ~1 GB; los mayores siguen disponibles en la lista.
    final maxMb = device.platform == 'web' ? _webRecommendMaxMb : 1 << 30;
    final fitting = candidates
        .where((e) => e.minRamMb <= ram && e.sizeMb <= maxMb)
        .toList()
      ..sort((a, b) => a.quality.compareTo(b.quality));
    if (fitting.isNotEmpty) return fitting.last;
    candidates.sort((a, b) => a.sizeMb.compareTo(b.sizeMb));
    return candidates.first;
  }

  /// Modelos compatibles con la plataforma, de mejor a peor (para la UI).
  List<CatalogEntry> forPlatform(String platform) =>
      entries.where((e) => !e.excludedPlatforms.contains(platform)).toList()
        ..sort((a, b) => b.quality.compareTo(a.quality));

  static const _web = {'web'};

  /// Tamaño máximo (MB) del modelo que se **recomienda** en web.
  static const _webRecommendMaxMb = 1200;

  /// Catálogo empaquetado con la app (funciona sin red).
  ///
  /// Varias familias (Qwen, Llama, Gemma, Phi, Mistral), Q4_K_M. URLs, tamaños
  /// y SHA-256 verificados contra Hugging Face (cabeceras `x-linked-size` /
  /// `x-linked-etag`) el 2026-11-29. `minRamMb` deja margen para el KV cache,
  /// el sistema y la propia app. En web se excluyen los modelos de más de
  /// ~2 GB: en WASM son frágiles por memoria.
  ///
  /// Gemma 3 no está: el llama.cpp que trae `fllama` 0.0.1 no conoce la
  /// arquitectura `gemma3` (wllama sí). Añadirlo cuando se actualice el motor
  /// nativo.
  static const bundled = ModelCatalog(version: 3, entries: [
    CatalogEntry(
      id: 'qwen2.5-0.5b-instruct-q4_k_m',
      displayName: 'Qwen2.5 0.5B Instruct',
      sizeMb: 468,
      minRamMb: 2048,
      template: ChatTemplate.chatml,
      quality: 10,
      url:
          'https://huggingface.co/Qwen/Qwen2.5-0.5B-Instruct-GGUF/resolve/main/'
          'qwen2.5-0.5b-instruct-q4_k_m.gguf',
      sha256:
          '74a4da8c9fdbcd15bd1f6d01d621410d31c6fc00986f5eb687824e7b93d7a9db',
    ),
    CatalogEntry(
      id: 'llama-3.2-1b-instruct-q4_k_m',
      displayName: 'Llama 3.2 1B Instruct',
      sizeMb: 770,
      minRamMb: 3072,
      template: ChatTemplate.llama3,
      quality: 20,
      url: 'https://huggingface.co/bartowski/Llama-3.2-1B-Instruct-GGUF/'
          'resolve/main/Llama-3.2-1B-Instruct-Q4_K_M.gguf',
      sha256:
          '6f85a640a97cf2bf5b8e764087b1e83da0fdb51d7c9fab7d0fece9385611df83',
    ),
    CatalogEntry(
      id: 'qwen2.5-1.5b-instruct-q4_k_m',
      displayName: 'Qwen2.5 1.5B Instruct',
      sizeMb: 1065,
      minRamMb: 4096,
      template: ChatTemplate.chatml,
      quality: 30,
      url:
          'https://huggingface.co/Qwen/Qwen2.5-1.5B-Instruct-GGUF/resolve/main/'
          'qwen2.5-1.5b-instruct-q4_k_m.gguf',
      sha256:
          '6a1a2eb6d15622bf3c96857206351ba97e1af16c30d7a74ee38970e434e9407e',
    ),
    CatalogEntry(
      id: 'gemma-2-2b-it-q4_k_m',
      displayName: 'Gemma 2 2B Instruct',
      sizeMb: 1629,
      minRamMb: 6144,
      template: ChatTemplate.gemma,
      quality: 35,
      url: 'https://huggingface.co/bartowski/gemma-2-2b-it-GGUF/resolve/main/'
          'gemma-2-2b-it-Q4_K_M.gguf',
      sha256:
          'e0aee85060f168f0f2d8473d7ea41ce2f3230c1bc1374847505ea599288a7787',
    ),
    CatalogEntry(
      id: 'llama-3.2-3b-instruct-q4_k_m',
      displayName: 'Llama 3.2 3B Instruct',
      sizeMb: 1925,
      minRamMb: 6144,
      template: ChatTemplate.llama3,
      quality: 40,
      url: 'https://huggingface.co/bartowski/Llama-3.2-3B-Instruct-GGUF/'
          'resolve/main/Llama-3.2-3B-Instruct-Q4_K_M.gguf',
      sha256:
          '6c1a2b41161032677be168d354123594c0e6e67d2b9227c84f296ad037c728ff',
    ),
    CatalogEntry(
      id: 'qwen2.5-3b-instruct-q4_k_m',
      displayName: 'Qwen2.5 3B Instruct',
      sizeMb: 2007,
      minRamMb: 6144,
      template: ChatTemplate.chatml,
      quality: 42,
      excludedPlatforms: _web,
      url: 'https://huggingface.co/Qwen/Qwen2.5-3B-Instruct-GGUF/resolve/main/'
          'qwen2.5-3b-instruct-q4_k_m.gguf',
      sha256:
          '626b4a6678b86442240e33df819e00132d3ba7dddfe1cdc4fbb18e0a9615c62d',
    ),
    CatalogEntry(
      id: 'phi-3.5-mini-instruct-q4_k_m',
      displayName: 'Phi-3.5 Mini Instruct',
      sizeMb: 2282,
      minRamMb: 8192,
      template: ChatTemplate.phi3,
      quality: 45,
      excludedPlatforms: _web,
      url: 'https://huggingface.co/bartowski/Phi-3.5-mini-instruct-GGUF/'
          'resolve/main/Phi-3.5-mini-instruct-Q4_K_M.gguf',
      sha256:
          'e4165e3a71af97f1b4820da61079826d8752a2088e313af0c7d346796c38eff5',
    ),
    CatalogEntry(
      id: 'mistral-7b-instruct-v0.3-q4_k_m',
      displayName: 'Mistral 7B Instruct v0.3',
      sizeMb: 4170,
      minRamMb: 12288,
      template: ChatTemplate.mistral,
      quality: 55,
      excludedPlatforms: _web,
      url: 'https://huggingface.co/bartowski/Mistral-7B-Instruct-v0.3-GGUF/'
          'resolve/main/Mistral-7B-Instruct-v0.3-Q4_K_M.gguf',
      sha256:
          '1270d22c0fbb3d092fb725d4d96c457b7b687a5f5a715abe1e818da303e562b6',
    ),
    CatalogEntry(
      id: 'llama-3.1-8b-instruct-q4_k_m',
      displayName: 'Llama 3.1 8B Instruct',
      sizeMb: 4692,
      minRamMb: 12288,
      template: ChatTemplate.llama3,
      quality: 62,
      excludedPlatforms: _web,
      url: 'https://huggingface.co/bartowski/Meta-Llama-3.1-8B-Instruct-GGUF/'
          'resolve/main/Meta-Llama-3.1-8B-Instruct-Q4_K_M.gguf',
      sha256:
          '7b064f5842bf9532c91456deda288a1b672397a54fa729aa665952863033557c',
    ),
    CatalogEntry(
      id: 'qwen2.5-7b-instruct-q4_k_m',
      displayName: 'Qwen2.5 7B Instruct',
      sizeMb: 4466,
      minRamMb: 12288,
      template: ChatTemplate.chatml,
      quality: 65,
      excludedPlatforms: _web,
      url: 'https://huggingface.co/bartowski/Qwen2.5-7B-Instruct-GGUF/'
          'resolve/main/Qwen2.5-7B-Instruct-Q4_K_M.gguf',
      sha256:
          '65b8fcd92af6b4fefa935c625d1ac27ea29dcb6ee14589c55a8f115ceaaa1423',
    ),
    CatalogEntry(
      id: 'qwen4-35b-a3b-q4_k_m',
      displayName: 'Qwen4 35B A3B · Q4_K_M',
      sizeMb: 36100,
      minRamMb: 49152,
      template: ChatTemplate.qwen4,
      quality: 80,
      excludedPlatforms: {'web', 'android', 'ios', 'macos'},
      url: 'https://huggingface.co/lmstudio-community/Qwen4-35B-A3B-GGUF/resolve/main/Qwen4-35B-A3B-Q4_K_M.gguf',
      sha256: 'f471cd0986419792f35f7f8459f710490375c91eec7960a3a72bbde8fd50b88b',
    ),
    // Verificado contra Hugging Face el 2026-12-25. La calidad va por debajo de
    // Qwen4 a propósito: se ofrece, pero no se recomienda solo. Su ficha solo
    // prueba la generación en otra cuantización, y con repeticiones.
    CatalogEntry(
      id: 'deepseek-v4.1-flash-1214-uncensored-iq2_xxs-q3_k',
      displayName: 'DeepSeek V4.1 Flash 1214 Uncensored · IQ2_XXS',
      sizeMb: 212553,
      minRamMb: 229376,
      template: ChatTemplate.deepseek4,
      quality: 79,
      excludedPlatforms: {'web', 'android', 'ios', 'macos'},
      url: 'https://huggingface.co/AtomicChat/DeepSeek-V4.1-Flash-1214-Uncensored-GSQ-RCO-GGUF/'
          'resolve/main/DeepSeek-V4.1-Flash-1214-GSQ-RCO-IQ2_XXS-Engram-Q3_K-00001-of-00007.gguf',
      partes: [
        '6dc8ea53ac8d2a3db43aee954b80b13f6e43c3cc2ed6f33d0bdf8fad1c7f8fff',
        '88b0e2a33ccf45dc836aeeba101f00b66af255c675dcece7e72c59fad96d0c84',
        'c54e1f6e0b73d74535f59659674de9b6b142611fa8e1d28189b5c1d925c96f6b',
        '39ce17dfcb4b96aa4d7cc4d46fd5f8d42545f154943b234008bb1589006746c2',
        '4ea768091908ab3cd2109fb72da2a551401ad1560dd4bfce8b5ed41beaef1346',
        'c1d54cb8c09d764cd831525adc0e3511c79c3cc2f0e181a1ad2cb1849cfcd6fa',
        '36fc2ac30d44eee1025c250cd19218ffeaf12418dd17d5704fe05ff27bf70acd',
      ],
    ),
  ]);
}
