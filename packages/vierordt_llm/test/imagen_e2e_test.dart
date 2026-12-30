// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Con modelo real: VIERORDT_LLM_LIB (con libvierordt_imagen.so al lado) y
// VIERORDT_IMAGEN_DIR con los tres ficheros. Deja las imágenes en esa carpeta.
@Timeout(Duration(minutes: 40))
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:vierordt_llm/imagen.dart';

void main() {
  final dir = Platform.environment['VIERORDT_IMAGEN_DIR'];
  final skip = dir == null ? 'define VIERORDT_IMAGEN_DIR' : null;
  final lado = int.parse(Platform.environment['VIERORDT_IMAGEN_LADO'] ?? '256');
  late MotorImagen m;
  setUpAll(() async {
    if (dir == null) return;
    expect(MotorImagen.disponible, isTrue);
    m = await MotorImagen.cargar(
        difusion: '$dir/flux2-klein-q4_0.gguf', texto: '$dir/qwen3-4b-q4_k_m.gguf', vae: '$dir/vae-klein.safetensors');
  });
  tearDownAll(() async {
    if (dir != null) await m.cerrar();
  });

  void guarda(String n, ImagenRgb i) => File('$dir/$n.ppm').writeAsBytesSync(
      [...'P6\n${i.ancho} ${i.alto}\n255\n'.codeUnits, ...i.datos]);
  List<double> media(ImagenRgb i) => [
        for (var c = 0; c < 3; c++)
          [for (var k = c; k < i.datos.length; k += 3) i.datos[k]].reduce((a, b) => a + b) / (i.datos.length / 3)
      ];

  ImagenRgb? hecha;
  test('crea lo que se pide, en español, y dice por dónde va', () async {
    final pasos = <int>{};
    final t = Stopwatch()..start();
    hecha = await m.crear('Un coche rojo sobre un fondo rojo liso, todo rojo',
        ancho: lado, alto: lado, semilla: 7, avance: (h, t) => pasos.add(h));
    // ignore: avoid_print
    print('crear ${lado}x$lado: ${t.elapsed.inSeconds} s');
    expect((hecha!.ancho, hecha!.alto), (lado, lado));
    final [r, g, b] = media(hecha!);
    expect(r, greaterThan(g + 40));
    expect(r, greaterThan(b + 40));
    expect(pasos.length, greaterThan(2));
    guarda('crear', hecha!);
  }, skip: skip);

  test('retoca una imagen que se le da', () async {
    final t = Stopwatch()..start();
    final i = await m.crear('Cambia el color del coche y del fondo a azul',
        ancho: lado, alto: lado, semilla: 7, referencia: hecha);
    // ignore: avoid_print
    print('retocar ${lado}x$lado: ${t.elapsed.inSeconds} s');
    final [r, _, b] = media(i!);
    expect(b, greaterThan(r));
    guarda('retocar', i);
  }, skip: skip);

  test('se puede parar y seguir usando', () async {
    final f = m.crear('un gato', ancho: lado, alto: lado);
    await Future<void>.delayed(const Duration(seconds: 3));
    m.parar();
    expect(await f, isNull);
  }, skip: skip);

  test('un fichero que no es un modelo se dice', () async {
    final f = File('${Directory.systemTemp.path}/no-es-modelo.gguf')..writeAsBytesSync(Uint8List(64));
    addTearDown(f.deleteSync);
    Future<void> usa() async {
      final x = await MotorImagen.cargar(difusion: f.path, texto: f.path, vae: f.path);
      try {
        await x.crear('a', ancho: 256, alto: 256);
      } finally {
        await x.cerrar();
      }
    }

    await expectLater(usa(), throwsA(isA<Exception>()));
  }, skip: skip);
}
