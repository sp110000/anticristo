import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vierordt/widgets/movimiento.dart';
import 'package:vierordt/widgets/logo_intelligence.dart';

void main() {
  test('la mirada sigue el avance del cursor', () {
    expect(PoseCara.alEscribir(0, 1).x, lessThan(PoseCara.alEscribir(0, 30).x));
    expect(PoseCara.alEscribir(1, 36).x, PoseCara.alEscribir(1, 0).x);
  });

  testWidgets('las pestañas ocultas no arrancan animaciones', (t) async {
    for (final activa in [false, true, false, true]) {
      await t.pumpWidget(MaterialApp(home: TickerMode(
        enabled: activa,
        child: const Entrada(child: Text('Ajustes')),
      )));
      final ctx = t.element(find.byType(Entrada));
      expect(ritmo(ctx), activa ? const Duration(milliseconds: 190) : Duration.zero);
      await t.pumpAndSettle();
      expect(t.takeException(), isNull);
    }
  });

  for (final oscuro in [false, true]) {
    testWidgets('redactor y movimiento reducido, oscuro: $oscuro', (t) async {
      await t.pumpWidget(MaterialApp(
        theme: oscuro ? ThemeData.dark() : ThemeData.light(),
        home: const Scaffold(body: MediaQuery(
          data: MediaQueryData(disableAnimations: true),
          child: Center(child: SizedBox(width: 300, child: Entrada(
            child: MarcoEntrada(child: TextField()),
          ))),
        )),
      ));
      expect(ritmo(t.element(find.byType(MarcoEntrada))), Duration.zero);
      await t.enterText(find.byType(TextField), 'Hola');
      await t.pumpAndSettle();
      expect(find.text('Hola'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }
}
