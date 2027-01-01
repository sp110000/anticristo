// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
import 'package:lili/services/code/salida_pruebas.dart';
import 'package:test/test.dart';

void main() {
  const error = '/usr/lib/python3/site-packages/_pytest/python.py:508: in importtestmodule\n'
      '    mod = import_path(\n'
      'E     File "/work/src/n.py", line 566\nE       space = ""\nE   IndentationError: unexpected indent\n';
  test('de pytest llega el error, y una sola vez', () {
    final s = SalidaPruebas.breve(
        'exit=2\n=== ERRORS ===\n${'_' * 20} ERROR collecting tests/a.py ${'_' * 20}\n$error'
        '${'_' * 20} ERROR collecting tests/b.py ${'_' * 20}\n$error=== short ===\n', 500);
    expect(s, allOf(contains('tests/a.py'), contains('IndentationError'), isNot(contains('import_path'))));
    expect('IndentationError'.allMatches(s), hasLength(1));
  });
  test('la línea que falla y lo que esperaba', () {
    final s = SalidaPruebas.breve('=== FAILURES ===\n${'_' * 9} test_x ${'_' * 9}\n\n    def test_x():\n'
        '>       assert f(1) == 2\nE       assert 3 == 2\n\ntests/a.py:5: AssertionError\n', 500);
    expect(s, 'test_x\n>       assert f(1) == 2\nE     assert 3 == 2');
  });
  test('lo demás, como estaba', () => expect(SalidaPruebas.breve('not ok 1 - a', 500), 'not ok 1 - a'));
}
