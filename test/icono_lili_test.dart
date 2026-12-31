import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vierordt/widgets/icono_lili.dart';

void main() {
  for (final reducir in [false, true]) {
    testWidgets('Icono de Code al tocarlo, movimiento reducido $reducir',
        (tester) async {
      await tester.pumpWidget(MediaQuery(
          data: MediaQueryData(disableAnimations: reducir),
          child: const Directionality(
              textDirection: TextDirection.ltr,
              child: Center(
                  child: IconoLili(Icons.code,
                      size: 20,
                      color: Colors.black,
                      semanticLabel: 'Código')))));
      final icono = find.bySemanticsLabel('Código');
      expect(tester.getSize(icono), const Size.square(20));
      await tester.tap(icono);
      await tester.pump();
      expect(tester.binding.hasScheduledFrame, !reducir);
      await tester.pumpAndSettle();
    });
  }

  testWidgets('la lupa de un buscador conserva su tamaño', (t) async {
    await t.pumpWidget(const MaterialApp(
        home: Scaffold(
            body: TextField(
                decoration: InputDecoration(
                    prefixIcon: IconoLili(Icons.search, size: 18),
                    prefixIconConstraints: BoxConstraints(minWidth: 34, minHeight: 34))))));
    final trazo = find.descendant(of: find.byType(IconoLili), matching: find.byType(SizedBox));
    expect(t.getSize(trazo.first), const Size.square(18));
  });
}
