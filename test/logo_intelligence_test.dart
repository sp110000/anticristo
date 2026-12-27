// El logo animado: sus cinco gestos, cuándo cambia y el tema claro/oscuro.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vierordt/app_colors.dart';
import 'package:vierordt/widgets/cara_viva.dart';
import 'package:vierordt/widgets/logo_intelligence.dart';

void main() {
  test('el saludo es transitorio y conserva la pose original al terminar', () {
    final base = PoseCara.de(EstadoCara.espera, 0);
    expect(PoseCara.saludar(base, 0), same(base));
    expect(PoseCara.saludar(base, 0.4).sonrisa, 1);
    expect(PoseCara.saludar(base, 0.4).guino, greaterThan(.8));
    expect(PoseCara.saludar(base, 1.2).guino, 0);
    expect(PoseCara.de(EstadoCara.espera, 1).cejaIzq, lessThan(-8));
    expect(PoseCara.saludar(base, 1.2), same(base));
    expect(PoseCara.de(EstadoCara.espera, 0.3).y, isNot(base.y));
  });

  Iterable<PoseCara> durante(EstadoCara e, double seg) =>
      [for (var t = 0.0; t < seg; t += 0.042) PoseCara.de(e, t)];

  test('en espera parpadea y mueve la mirada', () {
    final p = durante(EstadoCara.espera, 7);
    expect(p.any((x) => x.ojos < 30), isTrue);
    expect(p.any((x) => x.x > 10) && p.any((x) => x.x < -10), isTrue);
  });

  test('cada estado tiene lo suyo y no lo de otro', () {
    final escucha = PoseCara.de(EstadoCara.escuchando, 1);
    expect(escucha.giro, isNot(0));
    expect((escucha.ondas, escucha.puntos), (1, 0));
    final piensa = PoseCara.de(EstadoCara.pensando, 1);
    expect(piensa.y, lessThan(0));
    expect((piensa.ondas, piensa.puntos), (0, 1));
    final habla = durante(EstadoCara.respondiendo, 2).toList();
    expect({for (final p in habla) p.bocaAlto}.length, greaterThan(5));
    expect({for (final p in habla) p.cejaIzq}.length, greaterThan(5));
    expect(PoseCara.de(EstadoCara.contenta, 0).sonrisa, 1);
  });

  testWidgets('al terminar sonríe y vuelve a esperar; si falló, no sonríe',
      (t) async {
    final e = ValueNotifier(EstadoCara.espera);
    var bien = true;
    await t.pumpWidget(MaterialApp(
        home: CaraViva(
            cambios: e, estado: () => e.value, salioBien: () => bien)));
    EstadoCara cara() =>
        t.widget<LogoIntelligence>(find.byType(LogoIntelligence)).estado;

    e.value = EstadoCara.pensando;
    await t.pump();
    expect(cara(), EstadoCara.pensando);
    e.value = EstadoCara.espera;
    await t.pump();
    expect(cara(), EstadoCara.contenta);
    await t.pump(const Duration(seconds: 3));
    expect(cara(), EstadoCara.espera);

    bien = false;
    e.value = EstadoCara.respondiendo;
    await t.pump();
    e.value = EstadoCara.espera;
    await t.pump();
    expect(cara(), EstadoCara.espera);
  });

  test('el texto se lee en los dos temas (contraste ≥ 4,5)', () {
    double contraste(Color a, Color b) {
      final l = [a.computeLuminance(), b.computeLuminance()]..sort();
      return (l[1] + 0.05) / (l[0] + 0.05);
    }

    addTearDown(() => AppColors.oscuro = false);
    for (final oscuro in [false, true]) {
      AppColors.oscuro = oscuro;
      for (final c in [
        AppColors.text, AppColors.muted, AppColors.teal, AppColors.danger, //
        AppColors.warning, AppColors.success, AppColors.placeholder
      ]) {
        expect(contraste(c, AppColors.bg), greaterThanOrEqualTo(4.5),
            reason: '$c, oscuro: $oscuro');
      }
    }
  });
}
