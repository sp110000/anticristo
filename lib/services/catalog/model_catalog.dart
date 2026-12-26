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

  /// Lo mismo, pero para programar con Intelligence Code; 0 = no se recomienda
  /// para eso. Un modelo que conversa bien puede programar mal, y al revés.
  final int codigo;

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
    this.codigo = 0,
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
        if (codigo > 0) 'codigo': codigo,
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
        codigo: (j['codigo'] as num?)?.toInt() ?? 0,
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
  /// la plataforma. Con [codigo], el mejor para programar.
  CatalogEntry? recommend(DeviceProfile device, {bool codigo = false}) {
    int nota(CatalogEntry e) => codigo ? e.codigo : e.quality;
    final candidates = entries
        .where((e) =>
            !e.excludedPlatforms.contains(device.platform) &&
            (!codigo || e.codigo > 0))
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
      ..sort((a, b) => nota(a).compareTo(nota(b)));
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
  static const bundled = ModelCatalog(version: 4, entries: [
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
      codigo: 92,
      excludedPlatforms: {'web', 'android', 'ios', 'macos'},
      url: 'https://huggingface.co/lmstudio-community/Qwen4-35B-A3B-GGUF/resolve/main/Qwen4-35B-A3B-Q4_K_M.gguf',
      sha256: 'f471cd0986419792f35f7f8459f710490375c91eec7960a3a72bbde8fd50b88b',
    ),
    // DeepSeek para equipos pequeños y medianos: son Qwen3.5 entrenados con
    // respuestas de DeepSeek (no existe un V4 original de este tamaño).
    // Verificados contra Hugging Face el 2026-12-25. Fuera de iOS (`fllama` no
    // conoce `qwen35`) y de la web (pesan más de 2 GB). La calidad queda justo
    // por debajo del recomendado de su tamaño: se ofrecen, no se imponen.
    CatalogEntry(
      id: 'deepseek-v4-pro-qwen3.5-4b-q4_k_m',
      displayName: 'DeepSeek V4 Pro · Qwen3.5 4B',
      sizeMb: 2655,
      minRamMb: 7168,
      template: ChatTemplate.qwen3,
      quality: 41,
      excludedPlatforms: {'web', 'ios'},
      url: 'https://huggingface.co/Jackrong/DeepSeek-V4-Pro-Qwen3.5-4B-MTP-GGUF/resolve/main/'
          'DeepSeek-V4-Pro-Qwen3.5-4B-MTP-Q4_K_M.gguf',
      sha256:
          '6249ca4e1ad979539b19756fcdd2e697782ff6c859594f2020d46ec18246e531',
    ),
    CatalogEntry(
      id: 'deepseek-v4.1-flash-1017-qwen-9b-q4_k_m',
      displayName: 'DeepSeek V4.1 Flash · Qwen3.5 9B',
      sizeMb: 5513,
      minRamMb: 12288,
      template: ChatTemplate.qwen3,
      quality: 64,
      excludedPlatforms: {'web', 'ios'},
      url: 'https://huggingface.co/Jackrong/DeepSeek-V4.1-Flash-1017-Distill-Qwen-9B-GGUF/resolve/main/'
          'DeepSeek-V4.1-Flash-1017-Distill-Qwen-9B-Q4_K_M.gguf',
      sha256:
          'e03e985b82f5954daa27d8c5aff5293f649e1af4c571497028a82b40a3ec914b',
    ),
    // Para programar. Verificados contra Hugging Face el 2026-12-25. El orden
    // entre 4B, Gemma y 9B sale de `tool/banco_code.py`; los de 27B y 35B no caben
    // en el equipo de medida: su nota es la de pruebas ajenas. Fuera de la web
    // (más de 2 GB) y de iOS (`fllama` no conoce `qwen35` ni `gemma4`).
    // Qwen2.5-Coder 3B no está: su licencia no permite uso comercial.
    CatalogEntry(
      id: 'qwen2.5-coder-1.5b-instruct-q4_k_m',
      displayName: 'Qwen2.5 Coder 1.5B',
      sizeMb: 1065,
      minRamMb: 3072,
      template: ChatTemplate.chatml,
      quality: 19,
      codigo: 20,
      url: 'https://huggingface.co/Qwen/Qwen2.5-Coder-1.5B-Instruct-GGUF/resolve/main/'
          'qwen2.5-coder-1.5b-instruct-q4_k_m.gguf',
      sha256:
          'cc324af070c2ecbfd324a30884d2f951a7ff756aba85cb811a6ec436933bb046',
    ),
    CatalogEntry(
      id: 'gemma-4-e2b-it-q4_k_m',
      displayName: 'Gemma 4 E2B',
      sizeMb: 2962,
      minRamMb: 7168,
      template: ChatTemplate.gemma4,
      quality: 39,
      codigo: 45,
      excludedPlatforms: {'web', 'ios'},
      url: 'https://huggingface.co/unsloth/gemma-4-E2B-it-GGUF/resolve/main/'
          'gemma-4-E2B-it-Q4_K_M.gguf',
      sha256:
          '740185b21d22ceb83a11c3aa62ad5842ef32c70f6096d756bbee85a1e4ec34b8',
    ),
    CatalogEntry(
      id: 'qwen3.5-4b-q4_k_m',
      displayName: 'Qwen3.5 4B',
      sizeMb: 2613,
      minRamMb: 7168,
      template: ChatTemplate.qwen3,
      quality: 41,
      codigo: 50,
      excludedPlatforms: {'web', 'ios'},
      url: 'https://huggingface.co/unsloth/Qwen3.5-4B-GGUF/resolve/main/'
          'Qwen3.5-4B-Q4_K_M.gguf',
      sha256:
          '00fe7986ff5f6b463e62455821146049db6f9313603938a70800d1fb69ef11a4',
    ),
    CatalogEntry(
      id: 'ornith-1.5-9b-q4_k_m',
      displayName: 'Ornith 1.5 9B',
      sizeMb: 5512,
      minRamMb: 12288,
      template: ChatTemplate.qwen3,
      quality: 63,
      codigo: 70,
      excludedPlatforms: {'web', 'ios'},
      url: 'https://huggingface.co/ornith-ai/Ornith-1.5-9B-GGUF/resolve/main/'
          'Ornith-1.5-9B-Q4_K_M.gguf',
      sha256:
          '70c112196e0b7023803c9762752e46d29e612a92c83f995bc3ba1ceb07e8fab6',
    ),
    CatalogEntry(
      id: 'qwen3.8-27b-ud-q4_k_m',
      displayName: 'Qwen3.8 27B · para GPU de 24 GB',
      sizeMb: 15796,
      minRamMb: 24576,
      template: ChatTemplate.qwen3,
      quality: 62,
      codigo: 60,
      excludedPlatforms: {'web', 'android', 'ios', 'macos'},
      url: 'https://huggingface.co/unsloth/Qwen3.8-27B-GGUF/resolve/main/'
          'Qwen3.8-27B-UD-Q4_K_M.gguf',
      sha256:
          '1bce504dfecd84153666928a41d8a66706f0158d3a317bc5196b72819d7dc529',
    ),
    CatalogEntry(
      id: 'ornith-1.5-35b-a3b-q4_k_m',
      displayName: 'Ornith 1.5 35B A3B',
      sizeMb: 20707,
      minRamMb: 30720,
      template: ChatTemplate.qwen3,
      quality: 61,
      codigo: 90,
      excludedPlatforms: {'web', 'android', 'ios', 'macos'},
      url: 'https://huggingface.co/ornith-ai/Ornith-1.5-35B-A3B-GGUF/resolve/main/'
          'Ornith-1.5-35B-Q4_K_M.gguf',
      sha256:
          '42739874cc2ccfdb8523b23fbe52e29b2a7555c8176737ca9ca0b5d59859d41f',
    ),
    // DeepSeek V4.1 Flash 1214 Uncensored, las seis versiones de AtomicChat.
    // Verificadas contra Hugging Face el 2026-12-25. La calidad va por debajo de
    // Qwen4 a propósito: se ofrecen, pero no se recomiendan solas. Su ficha solo
    // prueba la generación en IQ2_XXS, y con repeticiones.
    CatalogEntry(
      id: 'deepseek-v4.1-flash-1214-uncensored-q2_k-fast',
      displayName: 'DeepSeek V4.1 Flash 1214 Uncensored · Q2_K-Fast',
      sizeMb: 289635,
      minRamMb: 306176,
      template: ChatTemplate.deepseek4,
      quality: 79,
      excludedPlatforms: {'web', 'android', 'ios', 'macos'},
      url: 'https://huggingface.co/AtomicChat/DeepSeek-V4.1-Flash-1214-Uncensored-GSQ-RCO-GGUF/'
          'resolve/main/DeepSeek-V4.1-Flash-1214-GSQ-RCO-Q2_K-Fast-00001-of-00007.gguf',
      partes: [
        'ae90552d2c00f310c0488c5fb4dc6819c1773b27c51b0fe40c9bf9ccec58b41c',
        '88b0e2a33ccf45dc836aeeba101f00b66af255c675dcece7e72c59fad96d0c84',
        'b3540b5769fe93263ecaad4d231cfc66cc68bc777b9f333193ba228578530b93',
        '215d0a7dae6c7b23c65f34e57a9a931a40621eb466936c13bf5ad5df1a6b4c6f',
        '27741c24e91591ed201affdede433ed9183a9cd0f62c0afd8e7c99acce370f8f',
        '700221b44746a0ab7c95b4d3f8c8f7b0e5a1b40fe4bdfa434a40bbe39d25feb0',
        'fc1c5a98e17d045da8035c3be72424f8dce8d22fc9d205f1ace8f23170e67654',
      ],
    ),
    CatalogEntry(
      id: 'deepseek-v4.1-flash-1214-uncensored-iq2_xs',
      displayName: 'DeepSeek V4.1 Flash 1214 Uncensored · IQ2_XS',
      sizeMb: 278632,
      minRamMb: 295936,
      template: ChatTemplate.deepseek4,
      quality: 78,
      excludedPlatforms: {'web', 'android', 'ios', 'macos'},
      url: 'https://huggingface.co/AtomicChat/DeepSeek-V4.1-Flash-1214-Uncensored-GSQ-RCO-GGUF/'
          'resolve/main/DeepSeek-V4.1-Flash-1214-GSQ-RCO-IQ2_XS-00001-of-00007.gguf',
      partes: [
        '5ef51ba8a14107cb4d9f331f2cc2aa6135c35804747b59e8c71d39bf2e4182fa',
        '88b0e2a33ccf45dc836aeeba101f00b66af255c675dcece7e72c59fad96d0c84',
        'b3540b5769fe93263ecaad4d231cfc66cc68bc777b9f333193ba228578530b93',
        '5ed8039e0d981727731e417130c085fda9417e2a9b532cf5196f514b101af30d',
        '9bad3325918997991598b67483e225a7f2d2fedf3dde526aaad1505c7372b805',
        '2f6c5fcc35608e2f1589746d87f60aa27820a12433beeb08e46ad3f70ea709cc',
        '0ed2ca84572b5dfa27ae46d089b3c70d6ec94ac556963da5f58fd04ccc3df8d8',
      ],
    ),
    CatalogEntry(
      id: 'deepseek-v4.1-flash-1214-uncensored-iq2_xxs',
      displayName: 'DeepSeek V4.1 Flash 1214 Uncensored · IQ2_XXS',
      sizeMb: 237457,
      minRamMb: 253952,
      template: ChatTemplate.deepseek4,
      quality: 77,
      excludedPlatforms: {'web', 'android', 'ios', 'macos'},
      url: 'https://huggingface.co/AtomicChat/DeepSeek-V4.1-Flash-1214-Uncensored-GSQ-RCO-GGUF/'
          'resolve/main/DeepSeek-V4.1-Flash-1214-GSQ-RCO-IQ2_XXS-00001-of-00007.gguf',
      partes: [
        '6dc8ea53ac8d2a3db43aee954b80b13f6e43c3cc2ed6f33d0bdf8fad1c7f8fff',
        '88b0e2a33ccf45dc836aeeba101f00b66af255c675dcece7e72c59fad96d0c84',
        'b3540b5769fe93263ecaad4d231cfc66cc68bc777b9f333193ba228578530b93',
        '39ce17dfcb4b96aa4d7cc4d46fd5f8d42545f154943b234008bb1589006746c2',
        '4ea768091908ab3cd2109fb72da2a551401ad1560dd4bfce8b5ed41beaef1346',
        'c1d54cb8c09d764cd831525adc0e3511c79c3cc2f0e181a1ad2cb1849cfcd6fa',
        '36fc2ac30d44eee1025c250cd19218ffeaf12418dd17d5704fe05ff27bf70acd',
      ],
    ),
    CatalogEntry(
      id: 'deepseek-v4.1-flash-1214-uncensored-iq2_xs-engram-q2_k',
      displayName: 'DeepSeek V4.1 Flash 1214 Uncensored · IQ2_XS · Engram Q2_K',
      sizeMb: 234686,
      minRamMb: 251904,
      template: ChatTemplate.deepseek4,
      quality: 76,
      excludedPlatforms: {'web', 'android', 'ios', 'macos'},
      url: 'https://huggingface.co/AtomicChat/DeepSeek-V4.1-Flash-1214-Uncensored-GSQ-RCO-GGUF/'
          'resolve/main/DeepSeek-V4.1-Flash-1214-GSQ-RCO-IQ2_XS-Engram-Q2_K-00001-of-00007.gguf',
      partes: [
        '5ef51ba8a14107cb4d9f331f2cc2aa6135c35804747b59e8c71d39bf2e4182fa',
        '88b0e2a33ccf45dc836aeeba101f00b66af255c675dcece7e72c59fad96d0c84',
        '0599dc28a946c4a733a3cf137dd0fd8fbd6bc3dd90bde35131cf19261f65141f',
        '5ed8039e0d981727731e417130c085fda9417e2a9b532cf5196f514b101af30d',
        '9bad3325918997991598b67483e225a7f2d2fedf3dde526aaad1505c7372b805',
        '2f6c5fcc35608e2f1589746d87f60aa27820a12433beeb08e46ad3f70ea709cc',
        '0ed2ca84572b5dfa27ae46d089b3c70d6ec94ac556963da5f58fd04ccc3df8d8',
      ],
    ),
    CatalogEntry(
      id: 'deepseek-v4.1-flash-1214-uncensored-iq1_m',
      displayName: 'DeepSeek V4.1 Flash 1214 Uncensored · IQ1_M',
      sizeMb: 220751,
      minRamMb: 237568,
      template: ChatTemplate.deepseek4,
      quality: 75,
      excludedPlatforms: {'web', 'android', 'ios', 'macos'},
      url: 'https://huggingface.co/AtomicChat/DeepSeek-V4.1-Flash-1214-Uncensored-GSQ-RCO-GGUF/'
          'resolve/main/DeepSeek-V4.1-Flash-1214-GSQ-RCO-IQ1_M-00001-of-00007.gguf',
      partes: [
        '30c77997638e5dcff515f7653ea112e469901ee284594a60ca10a05bc6335e5c',
        '88b0e2a33ccf45dc836aeeba101f00b66af255c675dcece7e72c59fad96d0c84',
        'b3540b5769fe93263ecaad4d231cfc66cc68bc777b9f333193ba228578530b93',
        'faf348fcb2dda1b101a780c2278fb1297585b3439a881180a0870598a3204b06',
        'eb027d6e37d6fd3a5b3e519f4dc8e2de710e69e04b1017f5503a963df105f953',
        '0843c487f980fb6c8a5e8ddb983c652ad231a5ea4791d198a847292b065eaef1',
        '0f7983dccf0135fa46d888d04777cd3a1b4739da66f5de981eafa60370eecf5e',
      ],
    ),
    CatalogEntry(
      id: 'deepseek-v4.1-flash-1214-uncensored-iq2_xxs-engram-q3_k',
      displayName: 'DeepSeek V4.1 Flash 1214 Uncensored · IQ2_XXS · Engram Q3_K',
      sizeMb: 212554,
      minRamMb: 229376,
      template: ChatTemplate.deepseek4,
      quality: 74,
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
