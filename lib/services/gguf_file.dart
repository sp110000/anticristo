import 'dart:io';
import 'dart:typed_data';
import 'package:path/path.dart' as p;

/// Validate native GGUF containers without loading the weights. The engine,
/// not a hard-coded family or quantization list, decides architecture support.
class GgufFile {
  final String path;
  final int bytes;
  final int parts;
  final int version;
  const GgufFile(this.path,this.bytes,this.parts,this.version);

  static Future<GgufFile> inspect(String path) async {
    final name = p.basename(path);
    final split = RegExp(r'^(.+)-(\d{5})-of-(\d{5})(\.gguf)$',caseSensitive:false)
        .firstMatch(name);
    final total = split == null ? 1 : int.parse(split[3]!);
    final selected = split == null ? 1 : int.parse(split[2]!);
    if (total < 1 || total > 1024 || selected < 1 || selected > total) {
      throw const FormatException('Numeración de partes GGUF inválida');
    }
    var size = 0;
    var version = 0;
    String first = path;
    for (var i=1; i<=total; i++) {
      final file = File(split == null ? path : p.join(p.dirname(path),
          '${split[1]}-${i.toString().padLeft(5,"0")}-of-${split[3]}${split[4]}'));
      if (i == 1) first = file.path;
      if (!await file.exists()) throw FormatException('Falta ${p.basename(file.path)}');
      final handle = await file.open();
      try {
        final header = ByteData.sublistView(await handle.read(24));
        if (header.lengthInBytes < 24 || header.getUint32(0,Endian.little) != 0x46554747) {
          throw FormatException('GGUF truncado o firma inválida en ${p.basename(file.path)}');
        }
        final current = header.getUint32(4,Endian.little);
        if (current < 2 || (i>1 && current != version)) {
          throw FormatException('Versión GGUF no compatible o inconsistente: $current');
        }
        version = current;
        final length = await handle.length();
        if (length <= 24) throw const FormatException('GGUF sin datos');
        size += length;
      } finally {
        await handle.close();
      }
    }
    return GgufFile(first,size,total,version);
  }
}
