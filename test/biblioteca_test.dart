import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:test/test.dart';
import 'package:vierordt/services/biblioteca/arquitecturas.dart';
import 'package:vierordt/services/biblioteca/ficha_modelo.dart';
import 'package:vierordt/services/chat_template.dart';

Uint8List gguf(Map<String, Object> meta) {
  final b = BytesBuilder();
  void u32(int v) => b.add((ByteData(4)..setUint32(0, v, Endian.little)).buffer.asUint8List());
  void u64(int v) { u32(v); u32(0); }
  void str(String s) { final x = utf8.encode(s); u64(x.length); b.add(x); }
  b.add(utf8.encode('GGUF'));
  u32(3); u64(0); u64(meta.length);
  meta.forEach((k, v) {
    str(k);
    if (v is int) { u32(4); u32(v); } else { u32(8); str('$v'); }
  });
  return b.takeBytes();
}

void main() {
  test('la lista de arquitecturas es la del llama.cpp que compilamos', () {
    final f = File('packages/vierordt_llm/src/llama.cpp/src/llama-arch.cpp');
    if (!f.existsSync()) return markTestSkipped('submódulo sin descargar');
    final t = f.readAsStringSync();
    final tabla = t.substring(t.indexOf('LLM_ARCH_NAMES'));
    final nombres = {
      for (final m in RegExp(r'\{\s*LLM_ARCH_\w+,\s*"([^"]+)"')
          .allMatches(tabla.substring(0, tabla.indexOf('};')))) m[1]!
    }..remove('(unknown)');
    expect(arquitecturasDelMotor, nombres);
  });

  test('ficha de una cabecera y ficha de un modelo fuera del catálogo', () {
    final f = FichaModelo.leer(gguf({
      'general.architecture': 'qwen2',
      'general.name': 'Prueba',
      'general.file_type': 15,
      'qwen2.context_length': 32768,
      'qwen2.block_count': 28,
      'qwen2.embedding_length': 1536,
      'qwen2.attention.head_count': 12,
      'qwen2.attention.head_count_kv': 2,
      'tokenizer.chat_template': '<|im_start|>',
    }), locator: '/x/a.gguf', nombre: 'a.gguf', bytes: 1000000000);
    expect(f.arquitectura, 'qwen2');
    expect(f.cuantizacion, 'Q4_K_M');
    expect(f.contextoMaximo, 32768);
    expect(f.plantilla, ChatTemplate.chatml);
    expect(f.plantillaSegura, isTrue);
    expect(f.nivel, NivelModelo.reconocido);
    // 28 capas × 2 (K y V) × 256 × 2 bytes = 28 KB por token.
    expect(f.kvPorToken, 28672);
    expect(f.memoriaMb(8192), greaterThan(f.memoriaMb(2048)));
  });

  test('un archivo que no es GGUF se rechaza', () {
    expect(() => leerMetadatosGguf(Uint8List.fromList(List.filled(64, 7))),
        throwsFormatException);
  });
}
