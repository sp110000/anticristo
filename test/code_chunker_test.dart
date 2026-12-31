// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.

import 'package:test/test.dart';
import 'package:lili/services/code/code_chunker.dart';

void main() {
  test('lenguaje por extensión y nombres especiales', () {
    expect(CodeChunker.languageOf('lib/main.dart'), 'dart');
    expect(CodeChunker.languageOf('src/app.TS'), 'typescript');
    expect(CodeChunker.languageOf('Dockerfile'), 'dockerfile');
    expect(CodeChunker.languageOf('foto.png'), isNull);
    expect(CodeChunker.languageOf('lib/database.g.dart'), isNull);
    expect(CodeChunker.languageOf('web/x.min.js'), isNull);
  });

  test('carpetas ignoradas', () {
    expect(CodeChunker.isIgnoredPath('node_modules/a/b.js'), isTrue);
    expect(CodeChunker.isIgnoredPath('proyecto/.git/config'), isTrue);
    expect(CodeChunker.isIgnoredPath('proyecto/build/x.dart'), isTrue);
    expect(CodeChunker.isIgnoredPath('proyecto/lib/x.dart'), isFalse);
  });

  test('un fichero pequeño es un solo fragmento con cabecera y líneas', () {
    final c = CodeChunker.chunk('a/b.py', 'def f():\n    return 1\n\n');
    expect(c, hasLength(1));
    expect(c.single.startLine, 1);
    expect(c.single.endLine, 2);
    expect(c.single.content, startsWith('Archivo: a/b.py (líneas 1–2)'));
    expect(c.single.content, contains('```python'));
  });

  test('corta entre definiciones y nunca pasa del máximo', () {
    final funciones = List.generate(
        40,
        (i) => 'def funcion_$i(x):\n'
            '    """Documentación de la función $i."""\n'
            '    y = x * $i\n'
            '    return y + ${i * 2}\n');
    final src = funciones.join('\n');
    final chunks = CodeChunker.chunk('m.py', src);
    expect(chunks.length, greaterThan(1));
    for (final c in chunks) {
      expect(c.code.length, lessThanOrEqualTo(CodeChunker.maxChars));
      // Cada fragmento empieza en una definición (corte en límite natural).
      expect(c.code.trimLeft(), startsWith('def funcion_'));
    }
    // Las líneas son contiguas y cubren el fichero.
    for (var i = 1; i < chunks.length; i++) {
      expect(chunks[i].startLine, greaterThan(chunks[i - 1].endLine));
    }
    expect(chunks.last.endLine, src.trimRight().split('\n').length);
  });

  test('una línea enorme (minificado) se recorta', () {
    final c = CodeChunker.chunk('a.js', 'x'.padRight(5000, 'y'));
    expect(c.single.code.length, CodeChunker.maxChars);
  });

  test('binario detectado', () {
    expect(CodeChunker.looksBinary('abc\u0000def'), isTrue);
    expect(CodeChunker.looksBinary('void main() {}'), isFalse);
  });
}
