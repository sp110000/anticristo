// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.

// El modelo cargado se reserva: el chat y Code no se cortan entre sí.
import 'package:flutter_test/flutter_test.dart';
import 'package:vierordt/services/model_manager.dart';
import 'package:vierordt/services/uso_modelo.dart';

void main() {
  test('una sola reserva; solo la libera su titular', () {
    final uso = UsoModelo();
    expect(uso.ocupar(UsuarioModelo.code), isTrue);
    expect(uso.ocupar(UsuarioModelo.chat), isFalse);
    // Dos pantallas de Code a la vez tampoco.
    expect(uso.ocupar(UsuarioModelo.code), isFalse);
    uso.liberar(UsuarioModelo.chat);
    expect(uso.titular, UsuarioModelo.code);
    uso.liberar(UsuarioModelo.code);
    expect(uso.ocupar(UsuarioModelo.chat), isTrue);
  });

  test('impedimento: a otros y a la API (sin reserva), no al titular', () {
    final uso = UsoModelo();
    expect(uso.impedimento(null), isNull);
    uso.ocupar(UsuarioModelo.code);
    expect(uso.impedimento(UsuarioModelo.code), isNull);
    expect(uso.impedimento(UsuarioModelo.chat), contains('Intelligence Code'));
    expect(uso.impedimento(null), contains('Intelligence Code'));
  });

  test('generateStream rechaza sin llegar al motor si lo tiene otro', () async {
    final manager = ModelManager.instance;
    manager.uso.ocupar(UsuarioModelo.code);
    addTearDown(() => manager.uso.liberar(UsuarioModelo.code));
    for (final quien in [null, UsuarioModelo.chat]) {
      await expectLater(
          manager.generateStream(contextId: 1, prompt: 'x', usuario: quien),
          emitsError(isA<StateError>().having(
              (e) => e.message, 'message', contains('Intelligence Code'))));
    }
  });
}
