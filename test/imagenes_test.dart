// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// Pantalla y píxeles de «Imágenes». El motor real se prueba en
// packages/vierordt_llm/test/imagen_e2e_test.dart.

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vierordt/screens/imagenes_screen.dart';
import 'package:vierordt/services/imagenes/creador_imagenes_io.dart';
import 'package:vierordt/services/imagenes/modelo_imagen.dart';
import 'package:vierordt/services/imagenes/pixeles.dart';

class _Falso implements CreadorImagenes {
  bool puesto = false, parado = false;
  final pedidos = <(String, int, int, bool)>[];
  Completer<Pixeles?> fin = Completer();
  @override
  Future<bool> instalado() async => puesto;
  @override
  Future<bool> instalar({void Function(double parte)? alAvanzar, required bool Function() cancelado}) async =>
      puesto = true;
  @override
  Future<void> desinstalar() async => puesto = false;
  @override
  Future<Pixeles?> crear(String encargo,
      {required int ancho, required int alto, required int semilla,
      Pixeles? referencia, void Function(double? parte)? alAvanzar}) {
    pedidos.add((encargo, ancho, alto, referencia != null));
    alAvanzar?.call(0.5);
    return fin.future;
  }

  @override
  void parar() {
    parado = true;
    fin.complete(null);
  }
}

Pixeles _liso(int w, int h) => (
      rgb: Uint8List.fromList([for (var i = 0; i < w * h; i++) ...[200, 30, 10]]),
      ancho: w,
      alto: h
    );

void main() {
  test('la foto conserva su forma, en múltiplos de 16', () {
    expect(ajustar(1000, 1000, TamanoImagen.cuadrada), (512, 512));
    for (final (w, h) in [(4000, 3000), (3000, 4000), (1, 9000), (9000, 1)]) {
      final (a, b) = ajustar(w, h, TamanoImagen.cuadrada);
      expect((a % 16, b % 16), (0, 0));
      expect(a * b, closeTo(512 * 512, 512 * 512 * .1));
      expect(a / b, closeTo((w / h).clamp(.25, 4), .3));
    }
  });

  testWidgets('de píxeles a PNG y vuelta sin perder el color', (t) async {
    await t.runAsync(() async {
      final png = await aPng(_liso(64, 32));
      final p = await leerFoto(png, TamanoImagen.pequena);
      expect(p.ancho, greaterThan(p.alto));
      expect(p.rgb.take(3), [200, 30, 10]);
      expect(p.rgb.length, p.ancho * p.alto * 3);
    });
  });

  testWidgets('descarga, crea, enseña la imagen y deja retocarla', (t) async {
    t.view.physicalSize = const Size(2400, 6000);
    addTearDown(t.view.reset);
    final c = _Falso();
    await t.pumpWidget(MaterialApp(home: ImagenesScreen(creador: c)));
    await t.pump();
    await t.tap(find.textContaining('Descargar ('));
    await t.pumpAndSettle();
    final crear = find.widgetWithText(FilledButton, 'Crear imagen');
    expect(t.widget<FilledButton>(crear).onPressed, isNull);
    await t.enterText(find.byType(TextField), 'un faro');
    await t.pump();
    await t.tap(find.text('Apaisada'));
    await t.pump();
    await t.tap(crear);
    await t.pump();
    expect(find.text('Dibujando… 50 %'), findsOneWidget);
    expect(c.pedidos.single, ('un faro', 640, 384, false));
    c.fin.complete(_liso(64, 32));
    // La conversión a PNG es de verdad: hay que dejarle tiempo entre repintados.
    for (var i = 0; i < 40 && find.textContaining('Creada con IA').evaluate().isEmpty; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 25)));
      await t.pump();
    }
    await t.pumpAndSettle();
    expect(find.textContaining('Creada con IA'), findsOneWidget);
    await t.ensureVisible(find.text('Seguir retocando esta'));
    await t.tap(find.text('Seguir retocando esta'));
    await t.pump();
    expect(find.text('Qué quieres cambiar en la foto'), findsOneWidget);
  });

  testWidgets('parar no es un error', (t) async {
    final c = _Falso()..puesto = true;
    await t.pumpWidget(MaterialApp(home: ImagenesScreen(creador: c)));
    await t.pump();
    await t.enterText(find.byType(TextField), 'un faro');
    await t.pump();
    await t.tap(find.text('Crear imagen'));
    await t.pump();
    await t.tap(find.text('Parar'));
    await t.pumpAndSettle();
    expect(c.parado, isTrue);
    expect(find.textContaining('No se pudo'), findsNothing);
    expect(find.text('Crear imagen'), findsOneWidget);
  });

  test('a medio descargar no cuenta como instalado, y borrar limpia todo', () async {
    final d = Directory.systemTemp.createTempSync('imagenes');
    addTearDown(() => d.deleteSync(recursive: true));
    final c = CreadorImagenesIo(carpeta: d);
    File('${d.path}/${ModeloImagen.texto.nombre}').writeAsStringSync('x');
    File('${d.path}/${ModeloImagen.difusion.nombre}.part').writeAsStringSync('x');
    expect(await c.instalado(), isFalse);
    await c.desinstalar();
    expect(d.listSync(), isEmpty);
  });
}
