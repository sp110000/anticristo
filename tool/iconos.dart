// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Dibuja los iconos de todas las plataformas con el mismo código que el logo de
// la app. Uso: flutter test tool/iconos.dart
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vierordt/widgets/logo_intelligence.dart';

/// Logo centrado en un cuadrado de [lado], ocupando [parte] del ancho.
Future<Uint8List> dibujar(int lado, double parte, {Color? fondo}) async {
  final g = ui.PictureRecorder();
  final c = Canvas(g);
  if (fondo != null) {
    c.drawRect(Rect.fromLTWH(0, 0, lado * 1.0, lado * 1.0), Paint()..color = fondo);
  }
  final an = lado * parte, al = an * PintorCara.proporcion;
  c.translate((lado - an) / 2, (lado - al) / 2);
  if (parte > 0) PintorCara(ValueNotifier(PoseCara.de(EstadoCara.espera, 0))).paint(c, Size(an, al));
  final img = await g.endRecording().toImage(lado, lado);
  return (await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
}

void main() => testWidgets('iconos', (t) => t.runAsync(() async {
      Future<void> guardar(String ruta, int lado, double parte, [Color? fondo]) async {
        final f = File(ruta)..parent.createSync(recursive: true);
        f.writeAsBytesSync(await dibujar(lado, parte, fondo: fondo));
      }

      const fondoOscuro = Color(0xFF111111);
      // Web
      await guardar('web/favicon.png', 48, 0.9, fondoOscuro);
      for (final n in [192, 512]) {
        await guardar('web/icons/Icon-$n.png', n, 0.86, fondoOscuro);
        await guardar('web/icons/Icon-maskable-$n.png', n, 0.7, fondoOscuro);
      }
      await guardar('assets/brand/intelligence-icono-1024.png', 1024, 0.8, fondoOscuro);
      await guardar('assets/brand/intelligence-logo-1024.png', 1024, 1);
      // Fondo opaco para que se distinga el contorno blanco al arrancar.
      for (final ruta in [
        'ios/Runner/Assets.xcassets/LaunchBackground.imageset/background.png',
        'android/app/src/main/res/drawable/background.png',
        'android/app/src/main/res/drawable-v21/background.png',
      ]) {
        await guardar(ruta, 1, 0, fondoOscuro);
      }
      for (final escala in [1, 2, 3]) {
        final sufijo = escala == 1 ? '' : '@${escala}x';
        await guardar('ios/Runner/Assets.xcassets/LaunchImage.imageset/LaunchImage$sufijo.png',
            128 * escala, 1);
      }
      // Android
      const densidades = {'mdpi': 1.0, 'hdpi': 1.5, 'xhdpi': 2.0, 'xxhdpi': 3.0, 'xxxhdpi': 4.0};
      const res = 'android/app/src/main/res';
      for (final d in densidades.entries) {
        await guardar('$res/mipmap-${d.key}/ic_launcher.png', (48 * d.value).round(), 0.86, fondoOscuro);
        // Icono adaptable: 108 dp, con el dibujo dentro de los 66 seguros.
        await guardar('$res/drawable-${d.key}/ic_launcher_foreground.png', (108 * d.value).round(), 0.56);
        await guardar('$res/drawable-${d.key}/splash.png', (128 * d.value).round(), 1);
      }
      // iOS y macOS: opacos; el sistema recorta las esquinas.
      for (final dir in ['ios/Runner/Assets.xcassets/AppIcon.appiconset',
          'macos/Runner/Assets.xcassets/AppIcon.appiconset']) {
        final j = jsonDecode(File('$dir/Contents.json').readAsStringSync()) as Map;
        for (final i in (j['images'] as List).cast<Map>()) {
          final f = i['filename'] as String?;
          if (f == null) continue;
          final pt = double.parse((i['size'] as String).split('x').first);
          final x = int.parse((i['scale'] as String).replaceAll('x', ''));
          await guardar('$dir/$f', (pt * x).round(), 0.8, fondoOscuro);
        }
      }
      // Windows: un .ico con un PNG por tamaño.
      const lados = [16, 24, 32, 48, 64, 128, 256];
      final pngs = [for (final l in lados) await dibujar(l, 0.9, fondo: fondoOscuro)];
      final cab = ByteData(6 + 16 * lados.length)
        ..setUint16(2, 1, Endian.little)
        ..setUint16(4, lados.length, Endian.little);
      var pos = cab.lengthInBytes;
      for (var i = 0; i < lados.length; i++) {
        final o = 6 + 16 * i;
        cab
          ..setUint8(o, lados[i] % 256)
          ..setUint8(o + 1, lados[i] % 256)
          ..setUint16(o + 4, 1, Endian.little)
          ..setUint16(o + 6, 32, Endian.little)
          ..setUint32(o + 8, pngs[i].length, Endian.little)
          ..setUint32(o + 12, pos, Endian.little);
        pos += pngs[i].length;
      }
      File('windows/runner/resources/app_icon.ico').writeAsBytesSync(
          [...cab.buffer.asUint8List(), for (final p in pngs) ...p]);
    }));
