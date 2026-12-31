import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:lili/services/database/database.dart';
import 'package:lili/widgets/mapa_actividad.dart';
import 'package:lili/widgets/mosaico_lili.dart';
import 'package:lili/widgets/panel.dart';

void main() {
  setUpAll(initializeDateFormatting);

  group('mosaico', () {
    int cuenta(PiezaMosaico p, double t) => [
          for (var y = 0; y < altoCara; y++)
            for (var x = 0; x < anchoCara; x++) piezaMosaico(x, y, t)
        ].where((x) => x == p).length;

    test('tiene marco, dos ojos, cejas y sonrisa', () {
      expect(cuenta(PiezaMosaico.ojo, 0), 12);
      expect(cuenta(PiezaMosaico.ceja, 0), 4);
      expect(cuenta(PiezaMosaico.boca, 0), 5);
      expect(piezaMosaico(0, 0, 0), PiezaMosaico.fuera); // esquinas redondas
    });

    test('parpadea y mira a los dos lados sin perder nada', () {
      expect(cuenta(PiezaMosaico.ojo, 1.58), 4);
      expect(piezaMosaico(6, 5, 0), PiezaMosaico.fondo);
      expect(piezaMosaico(6, 5, 3), PiezaMosaico.ojo);
      expect(piezaMosaico(3, 5, 6), PiezaMosaico.ojo);
      for (final t in [0.0, 3.0, 6.0]) {
        expect(cuenta(PiezaMosaico.marco, t), cuenta(PiezaMosaico.marco, 0));
        expect(cuenta(PiezaMosaico.ojo, t), 12);
      }
    });

    testWidgets('cabe en un teléfono y en una ventana ancha', (t) async {
      for (final ancho in [280.0, 760.0]) {
        await t.pumpWidget(MaterialApp(
            home: Center(child: SizedBox(width: ancho, child: const Column(children: [MosaicoLili()])))));
        final paso = PintorMosaico.pasoPara(ancho);
        expect(paso * anchoCara, lessThan(ancho));
        expect(t.takeException(), isNull);
      }
    });
  });

  group('mapa', () {
    final hoy = DateTime(2027, 1, 1);
    test('empieza en lunes y la última semana es la de hoy', () {
      final d = primerDia(hoy, 53);
      expect(d.weekday, DateTime.monday);
      expect(primerDia(hoy, 1), DateTime(2026, 12, 28));
      expect(hoy.difference(d).inDays, inInclusiveRange(364, 370));
    });

    testWidgets('dice el total y, al tocar un día, las de ese día', (t) async {
      await t.pumpWidget(MaterialApp(
          home: Scaffold(
              body: SizedBox(
                  width: 689, child: MapaActividad(hoy: hoy, dias: {hoy: 3, DateTime(2026, 12, 31): 1})))));
      expect(find.text('4 preguntas en las últimas 53 semanas'), findsOneWidget);
      await t.tapAt(const Offset(52.5 * 13, 4.5 * 13)); // viernes de la última
      await t.pump();
      expect(find.text('1 de enero · 3 preguntas'), findsOneWidget);
      await t.tapAt(const Offset(52.5 * 13, 6.5 * 13)); // mañana y pasado no existen
      await t.pump();
      expect(find.textContaining('4 preguntas'), findsOneWidget);
    });
  });

  test('solo cuentan las preguntas de la persona y desde la fecha pedida', () async {
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);
    final d = db.conversationsDao;
    await d.insertConversation(ConversationEntry(
        id: 'c', title: 't', createdAt: DateTime(2026), updatedAt: DateTime(2026), messageCount: 0));
    for (final (i, (rol, dia)) in [('user', 1), ('user', 10), ('assistant', 10)].indexed) {
      await d.insertMessage(MessageEntry(
          id: '$i', conversationId: 'c', role: rol, content: '', timestamp: DateTime(2026, 5, dia)));
    }
    expect(await d.momentosDePreguntas(DateTime(2026, 5, 5)), [DateTime(2026, 5, 10)]);
  });

  testWidgets('el selector avisa de la pestaña que se toca', (t) async {
    int? cual;
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: SelectorPanel(opciones: const ['A', 'B'], elegida: 0, alElegir: (i) => cual = i))));
    expect(t.getRect(find.text('B')).right, lessThan(150)); // no se estira
    await t.tap(find.text('B'));
    expect(cual, 1);
  });

  testWidgets('el selector cabe con letra grande en una pantalla estrecha', (t) async {
    await t.pumpWidget(MaterialApp(
        home: Scaffold(
            body: MediaQuery(
                data: const MediaQueryData(textScaler: TextScaler.linear(2)),
                child: SizedBox(
                    width: 240, child: SelectorPanel(opciones: const ['Mi LILI', 'Ajustes'], elegida: 0, alElegir: (_) {}))))));
    expect(t.takeException(), isNull);
  });
}
