// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.

import 'dart:convert';
import 'dart:io';

import 'package:test/test.dart';
import 'package:vierordt/services/catalog/model_catalog.dart';
import 'package:vierordt/services/chat_template.dart';
import 'package:vierordt/services/platform/device_info_io.dart'
    show parseMemTotalMb;

void main() {
  const cat = ModelCatalog.bundled;

  String? rec(String platform, int? ram) =>
      cat.recommend(DeviceProfile(platform: platform, totalRamMb: ram))?.id;

  test('elige el de mayor calidad que cabe en la RAM', () {
    expect(rec('android', 3000), 'qwen2.5-0.5b-instruct-q4_k_m');
    expect(rec('android', 3072), 'llama-3.2-1b-instruct-q4_k_m');
    expect(rec('android', 6000), 'qwen2.5-1.5b-instruct-q4_k_m');
    expect(rec('android', 6144), 'qwen2.5-3b-instruct-q4_k_m');
    expect(rec('windows', 16000), 'qwen2.5-7b-instruct-q4_k_m');
  });

  test('RAM desconocida asume gama media (4 GB)', () {
    expect(rec('ios', null), 'qwen2.5-1.5b-instruct-q4_k_m');
  });

  test('con poca RAM devuelve el más pequeño en vez de ninguno', () {
    expect(rec('android', 1024), 'qwen2.5-0.5b-instruct-q4_k_m');
  });

  test('en web excluye los de más de ~2 GB y recomienda uno de ~1 GB', () {
    // Sin GPU, un 3B en WebAssembly tarda minutos con un PDF.
    expect(rec('web', 16000), 'qwen2.5-1.5b-instruct-q4_k_m');
    expect(cat.forPlatform('web').every((e) => e.sizeMb < 2000), isTrue);
  });

  test('el catálogo cubre varias familias, todas con checksum', () {
    // The bundled downloads and manual import formats must account for every
    // supported template. Dropping any existing family still fails this test.
    final bundled = cat.entries.map((e) => e.template).toSet();
    const imported = {ChatTemplate.deepseek, ChatTemplate.zephyr,
      ChatTemplate.falcon, ChatTemplate.plain,
      ChatTemplate.propia};
    expect(bundled.intersection(imported), isEmpty);
    expect(bundled.union(imported), ChatTemplate.values.toSet());
    for (final e in cat.entries) {
      expect(e.isValid, isTrue, reason: e.id);
      expect(resolveTemplate(name: e.displayName), e.template, reason: e.id);
    }
  });

  test('DeepSeek pequeño y mediano: se ofrecen sin cambiar la recomendación', () {
    for (final id in [
      'deepseek-v4-pro-qwen3.5-4b-q4_k_m',
      'deepseek-v4.1-flash-1017-qwen-9b-q4_k_m',
    ]) {
      final e = cat.entries.singleWhere((e) => e.id == id);
      expect(e.isValid, isTrue);
      // El nombre del archivo tampoco lo confunde con un DeepSeek V4 original.
      expect(resolveTemplate(name: e.fileName), ChatTemplate.qwen3);
      expect(cat.forPlatform('android'), contains(e));
      expect(cat.forPlatform('windows'), contains(e));
      expect(cat.forPlatform('ios'), isNot(contains(e)));
      expect(cat.forPlatform('web'), isNot(contains(e)));
    }
    expect(rec('android', 7400), 'qwen2.5-3b-instruct-q4_k_m');
    expect(rec('windows', 16000), 'qwen2.5-7b-instruct-q4_k_m');
  });

  test('DeepSeek V4.1: las seis versiones, solo escritorio y sin recomendarse', () {
    final todos =
        cat.entries.where((e) => e.id.startsWith('deepseek-v4.1-flash-1214')).toList();
    expect(todos, hasLength(6));
    expect({for (final e in todos) e.url}, hasLength(6));
    for (final e in todos) {
      expect(e.partes, hasLength(7));
      expect(e.fileName, endsWith('-00001-of-00007.gguf'));
      expect(e.minRamMb, greaterThan(e.sizeMb));
      for (final p in ['web', 'android', 'ios', 'macos']) {
        expect(cat.forPlatform(p), isNot(contains(e)));
      }
      // Sin `sha256`, las versiones que no bajan partes descartan la entrada.
      expect(e.toJson(), isNot(contains('sha256')));
    }
    expect(rec('linux', 512000), 'qwen4-35b-a3b-q4_k_m');
    // Una huella de menos no se acepta.
    final j = jsonDecode(jsonEncode(todos.first.toJson())) as Map<String, dynamic>;
    (j['partes'] as List).removeLast();
    expect(CatalogEntry.fromJson(j).isValid, isFalse);
  });

  test('fromJson y versión para actualización remota', () {
    final remote = ModelCatalog.fromJson({
      'version': cat.version + 1,
      'models': [
        {
          'id': 'nuevo',
          'displayName': 'Nuevo',
          'sizeMb': 900,
          'minRamMb': 2048,
          'url': 'https://example.invalid/m.gguf',
          'sha256':
              'bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb',
          'excludedPlatforms': ['web'],
        }
      ],
    });
    expect(remote.newerThan(cat), isTrue);
    expect(remote.entries.single.template, ChatTemplate.chatml);
    expect(remote.recommend(const DeviceProfile(platform: 'web')), isNull);
  });

  test('para programar recomienda el mejor que cabe, y solo de los que sirven', () {
    String? id(String p, int ram) =>
        cat.recommend(DeviceProfile(platform: p, totalRamMb: ram), codigo: true)?.id;
    expect(id('android', 3700), 'qwen2.5-coder-1.5b-instruct-q4_k_m');
    expect(id('android', 7600), 'qwen3.5-4b-q4_k_m');
    expect(id('windows', 15900), 'ornith-1.5-9b-q4_k_m');
    expect(id('linux', 31800), 'ornith-1.5-35b-a3b-q4_k_m');
    expect(id('linux', 64000), 'qwen4-35b-a3b-q4_k_m');
    expect(id('web', 16000), 'qwen2.5-coder-1.5b-instruct-q4_k_m');
    // La recomendación para conversar no cambia.
    expect(cat.recommend(const DeviceProfile(platform: 'windows', totalRamMb: 15900))?.id,
        'qwen2.5-7b-instruct-q4_k_m');
  });

  test('parseMemTotalMb lee /proc/meminfo', () {
    expect(parseMemTotalMb('MemTotal:        3874816 kB\nMemFree: 1 kB'), 3784);
    expect(parseMemTotalMb('basura'), isNull);
  });

  group('manifiesto JSON', () {
    test('catalog/models.json coincide con el catálogo empaquetado', () {
      final file = jsonDecode(File('catalog/models.json').readAsStringSync());
      expect(file, jsonDecode(jsonEncode(cat.toJson())),
          reason:
              'Regenera catalog/models.json tras cambiar ModelCatalog.bundled '
              '(y sube "version").');
    });

    test('ida y vuelta toJson/fromJson conserva todo', () {
      final again = ModelCatalog.fromJson(
          jsonDecode(jsonEncode(cat.toJson())) as Map<String, dynamic>);
      expect(jsonEncode(again.toJson()), jsonEncode(cat.toJson()));
    });

    test('descarta entradas inválidas sin romper el resto', () {
      Map<String, dynamic> m(String id,
              {String url = 'https://x/m.gguf',
              String? sha =
                  'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
              String template = 'chatml'}) =>
          {
            'id': id,
            'displayName': id,
            'sizeMb': 100,
            'minRamMb': 1024,
            'url': url,
            'sha256': sha,
            'template': template,
          };
      final c = ModelCatalog.fromJson({
        'version': 9,
        'models': [
          m('ok'),
          m('http', url: 'http://x/m.gguf'),
          m('sin-sha', sha: null),
          m('familia-futura', template: 'deepseek-v9'),
          'basura',
        ],
      });
      expect(c.entries.map((e) => e.id), ['ok']);
      expect(c.byId('ok'), isNotNull);
      expect(c.byId('http'), isNull);
    });
  });
}
