import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vierordt/services/catalog/model_catalog.dart';
import 'package:vierordt/services/model_manager.dart';
import 'package:vierordt/services/platform/descargas.dart';
import 'package:vierordt/widgets/primeros_pasos.dart';

void main() {
  tearDown(() => ModelManager.instance.recommendedModel = null);

  for (final (nombre, ancho, alto, letra) in [
    ('teléfono pequeño con letra grande', 320.0, 568.0, 1.6),
    ('tableta', 820.0, 1180.0, 1.0),
    ('escritorio', 1920.0, 1080.0, 1.0),
  ]) {
    testWidgets('los tres caminos funcionan en $nombre', (t) async {
      t.view.devicePixelRatio = 1;
      t.view.physicalSize = Size(ancho, alto);
      t.platformDispatcher.textScaleFactorTestValue = letra;
      addTearDown(t.view.reset);
      addTearDown(t.platformDispatcher.clearAllTestValues);
      ModelManager.instance.recommendedModel = ModelCatalog.bundled.entries.first;
      final pulsados = <String>[];
      await t.pumpWidget(MaterialApp(
          home: Scaffold(
              body: PrimerosPasos(
                  web: true,
                  alProgramar: () => pulsados.add('p'),
                  alPreguntar: () => pulsados.add('q'),
                  alInvestigar: () => pulsados.add('i'),
                  alDibujar: () => pulsados.add('d')))));
      await t.pumpAndSettle();
      final acceso = find.byKey(const ValueKey('primer-mensaje'));
      await t.ensureVisible(acceso);
      await t.tap(acceso);
      await t.pump();
      expect(t.testTextInput.isVisible, isTrue);
      expect(pulsados, isEmpty);
      t.testTextInput.enterText('Mi pregunta');
      await t.pump();
      await t.testTextInput.receiveAction(TextInputAction.send);
      await t.pump();
      expect(pulsados.removeLast(), 'q');
      for (final x in ['Programar', 'Preguntar', 'Investigar', 'Dibujar']) {
        final modo = find.byTooltip('Cambiar modo');
        await t.ensureVisible(modo);
        await t.tap(modo);
        await t.pumpAndSettle();
        await t.tap(find.text(x).last);
        await t.pumpAndSettle();
        expect(find.text('Mi pregunta'), findsOneWidget);
        final enviar = find.byTooltip('Enviar mensaje');
        await t.ensureVisible(enviar);
        await t.tap(enviar);
        await t.pumpAndSettle();
      }
      expect(pulsados, ['p', 'q', 'i', 'd']);
      expect(find.text('Descargar IA (468 MB)'), findsNothing);
      final selector = find.byKey(const ValueKey('selector-modelo'));
      await t.ensureVisible(selector);
      await t.tap(selector);
      await t.pumpAndSettle();
      expect(find.text('Descargar IA (468 MB)'), findsOneWidget);
      expect(find.text('Descargar para Android'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  test('cada sistema recibe su descarga; iOS y macOS usan el navegador', () {
    expect(descargaPara(TargetPlatform.windows)!.$2, endsWith('vierordt-windows-x64.zip'));
    expect(descargaPara(TargetPlatform.linux)!.$2, endsWith('vierordt-linux-x64.tar.gz'));
    expect(descargaPara(TargetPlatform.iOS), isNull);
    expect(descargaPara(TargetPlatform.macOS), isNull);
  });
}
