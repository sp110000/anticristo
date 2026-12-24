// Pruebas de contraste: separar y reparar lo que escribe un modelo pequeño.
import 'package:test/test.dart';
import 'package:vierordt/services/code/contraste.dart';

void main() {
  const js = "const test = require('node:test');\n"
      "const assert = require('node:assert/strict');\n"
      "const { a } = require('../src/x');\n"
      "test('a', () => assert.equal(a(), 1));\n";

  test('JavaScript: repone los require y descarta el caso cortado', () {
    const r = "```js\nconst { a, b } = require('../src/x');\n"
        "test('b', () => assert.equal(b(), 2));\n"
        "test('cortada', () => assert.equal(b(";
    final c = Contraste.casos(r, 'test/contraste.test.js', js);
    expect(c, hasLength(1));
    expect(c.single, startsWith("const test = require('node:test');"));
    expect(c.single, contains('{ a, b }'));
    expect(c.single, isNot(contains('{ a }')));
    expect(c.single, contains("test('b'"));
  });

  test('Python: un archivo por método, sin el arranque final', () {
    const suite = 'import unittest\nfrom m import f\n\n\nclass T(unittest.TestCase):\n'
        '    def test_a(self):\n        self.assertEqual(f(), 1)\n';
    const r = '```python\nimport unittest\nfrom m import g\n\n\nclass C(unittest.TestCase):\n'
        '    def test_b(self):\n        self.assertEqual(g(), 1)\n\n'
        '    def test_c(self):\n        self.assertEqual(g(), 2)\n\n'
        "if __name__ == '__main__':\n    unittest.main()\n```";
    final c = Contraste.casos(r, 'tests/test_contraste.py', suite);
    expect(c, hasLength(2));
    expect(c, everyElement(contains('class C')));
    expect(c.last, isNot(contains('__main__')));
    expect(c.first, isNot(contains('test_c')));
  });

  test('Ruby, Go y Dart cierran bien cada caso', () {
    const rb = "require 'minitest/autorun'\nclass T < Minitest::Test\n"
        '  def test_a\n    assert true\n  end\nend\n';
    final r = Contraste.casos('```ruby\n$rb```', 'test/contraste_test.rb', rb);
    expect(r.single, rb);
    const go = 'package x\n\nimport "testing"\n\nfunc TestA(t *testing.T) {\n}\n';
    expect(Contraste.casos('```go\n$go```', 'contraste_test.go', go).single,
        contains('func TestContrasteA('));
    const d = "import 'package:test/test.dart';\nvoid main() {\n"
        "  test('a', () {\n    expect(1, 1);\n  });\n}\n";
    expect(Contraste.casos('```dart\n$d```', 'test/contraste_test.dart', d).single, d);
  });

  test('un caso mal escrito no cuenta como fallo del código', () {
    expect(Contraste.malEscrito('ReferenceError: b is not defined'), isTrue);
    expect(Contraste.malEscrito('AssertionError: expected 2, got 3'), isFalse);
    expect(Contraste.casos('No sé.', 'a.test.js', js), isEmpty);
    expect(Contraste.admite('test/a.rs', '#[test]'), isFalse);
  });
}
