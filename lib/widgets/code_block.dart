// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/widgets/code_block.dart
//
// Bloques de código de las respuestas: lenguaje, botón «Copiar» y colores de
// sintaxis (paquete `highlight`, puro Dart y sin red). Se enchufa en
// `MarkdownBody` como constructor del elemento `pre`.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:highlight/highlight_core.dart' show Highlight, Node;
import 'package:highlight/languages/all.dart' show allLanguages;
import 'package:markdown/markdown.dart' as md;

import '../app_colors.dart';
import '../screens/aplicar_cambios_screen.dart';
import '../services/code/ficheros_proyecto.dart';
import '../services/code/line_diff.dart';

/// Todos los lenguajes del paquete: el editor abre cualquier archivo de texto.
final Highlight _resaltador = Highlight()..registerLanguages(_lenguajes);
final _lenguajes = allLanguages;

/// Extensión o alias → lenguaje, con los alias que declara cada uno.
final _porAlias = {
  for (final e in _lenguajes.entries)
    for (final a in e.value.aliases ?? const <String>[]) a.toLowerCase(): e.key,
};

/// Alias habituales en los bloques ```lenguaje.
const _alias = {
  'sh': 'bash',
  'shell': 'bash',
  'zsh': 'bash',
  'c': 'cpp',
  'c++': 'cpp',
  'h': 'cpp',
  'csharp': 'cs',
  'c#': 'cs',
  'js': 'javascript',
  'jsx': 'javascript',
  'ts': 'typescript',
  'tsx': 'typescript',
  'py': 'python',
  'kt': 'kotlin',
  'rs': 'rust',
  'html': 'xml',
  'yml': 'yaml',
  'ps1': 'powershell',
  'docker': 'dockerfile',
  'mjs': 'javascript',
  'cjs': 'javascript',
  'mts': 'typescript',
  'cts': 'typescript',
  'vue': 'xml',
  'svelte': 'xml',
  'astro': 'xml',
  'cc': 'cpp',
  'cxx': 'cpp',
  'hh': 'cpp',
  'hxx': 'cpp',
  'ino': 'cpp',
  'kts': 'kotlin',
  'ex': 'elixir',
  'exs': 'elixir',
  'jl': 'julia',
  'ml': 'ocaml',
  'mli': 'ocaml',
  'f90': 'fortran',
  'pas': 'delphi',
  'asm': 'x86asm',
  's': 'x86asm',
  'sv': 'verilog',
  'toml': 'ini',
};

/// Lenguaje registrado para la etiqueta [etiqueta] (o `null`).
String? lenguajeResaltado(String? etiqueta) {
  if (etiqueta == null || etiqueta.isEmpty) return null;
  final l = etiqueta.toLowerCase();
  final nombre = _alias[l] ?? (_lenguajes.containsKey(l) ? l : _porAlias[l] ?? l);
  return _lenguajes.containsKey(nombre) ? nombre : null;
}

/// Colores por clase de token (tema claro sobre fondo gris muy suave).
const _colores = <String, Color>{
  'keyword': Color(0xFFB4235B),
  'built_in': Color(0xFF7C3AED),
  'type': Color(0xFF7C3AED),
  'literal': Color(0xFF0E7490),
  'number': Color(0xFF0E7490),
  'string': Color(0xFF15803D),
  'subst': Color(0xFF15803D),
  'comment': Color(0xFF737373),
  'meta': Color(0xFF92400E),
  'title': Color(0xFFC2410C),
  'function': Color(0xFFC2410C),
  'attr': Color(0xFF1D4ED8),
  'attribute': Color(0xFF1D4ED8),
  'variable': Color(0xFF1D4ED8),
  'tag': Color(0xFFB4235B),
  'name': Color(0xFFB4235B),
  'symbol': Color(0xFF0E7490),
  'regexp': Color(0xFF15803D),
};

/// Spans con color para [codigo] en [lenguaje] (texto plano si no se conoce).
List<TextSpan> resaltar(String codigo, String? lenguaje) {
  final l = lenguajeResaltado(lenguaje);
  if (l == null) return [TextSpan(text: codigo)];
  try {
    final nodos = _resaltador.parse(codigo, language: l).nodes ?? const [];
    return _spans(nodos, null);
  } catch (_) {
    return [TextSpan(text: codigo)];
  }
}

/// En oscuro, el mismo tono más claro.
Color? _color(String? clase) {
  if (!_colores.containsKey(clase)) return null;
  if (!AppColors.oscuro) return const Color(0xff262626);
  return switch(clase) {
    'comment' => const Color(0xff999999),
    'keyword' || 'title' => const Color(0xffffffff),
    _ => const Color(0xffcccccc),
  };
}

List<TextSpan> _spans(List<Node> nodos, Color? heredado) {
  final out = <TextSpan>[];
  for (final n in nodos) {
    final color = _color(n.className) ?? heredado;
    if (n.value != null) {
      out.add(TextSpan(
        text: n.value,
        style: color == null ? null : TextStyle(color: color),
      ));
    } else if (n.children != null) {
      out.addAll(_spans(n.children!, color));
    }
  }
  return out;
}

/// Constructor de `pre` para `MarkdownBody`.
class CodeBlockBuilder extends MarkdownElementBuilder {
  @override
  Widget? visitElementAfter(md.Element element, TextStyle? preferredStyle) {
    var codigo = element.textContent;
    if (codigo.endsWith('\n')) codigo = codigo.substring(0, codigo.length - 1);
    String? lenguaje;
    final hijo = element.children?.whereType<md.Element>().firstOrNull;
    final clase = hijo?.attributes['class'];
    if (clase != null && clase.startsWith('language-')) {
      lenguaje = clase.substring('language-'.length);
    }
    return CodeBlock(codigo: codigo, lenguaje: lenguaje);
  }
}

/// Bloque de código con cabecera (lenguaje + Copiar) y desplazamiento
/// horizontal para líneas largas.
class CodeBlock extends StatelessWidget {
  const CodeBlock({super.key, required this.codigo, this.lenguaje});

  final String codigo;
  final String? lenguaje;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.surfaceGrey,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 2, 2, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    (lenguaje == null || lenguaje!.isEmpty)
                        ? 'código'
                        : lenguaje!,
                    style: TextStyle(
                        color: AppColors.textMuted, fontSize: 11.5),
                  ),
                ),
                // El modelo indica el fichero con `// archivo: ruta` en la
                // primera línea: en escritorio se puede ver el cambio y
                // aplicarlo (con aprobación).
                if (ficherosProyectoDisponibles &&
                    MarcaArchivo.ruta(codigo) != null)
                  TextButton.icon(
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.text,
                      visualDensity: VisualDensity.compact,
                      textStyle: const TextStyle(fontSize: 12),
                    ),
                    icon: const Icon(Icons.difference_outlined, size: 15),
                    label: const Text('Ver y aplicar'),
                    onPressed: () => AplicarCambiosScreen.abrir(
                      context,
                      MarcaArchivo.ruta(codigo)!,
                      MarcaArchivo.sinMarca(codigo),
                    ),
                  ),
                TextButton.icon(
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.text,
                    visualDensity: VisualDensity.compact,
                    textStyle: const TextStyle(fontSize: 12),
                  ),
                  icon: const Icon(Icons.copy_rounded, size: 15),
                  label: const Text('Copiar'),
                  onPressed: () {
                    Clipboard.setData(ClipboardData(text: codigo));
                    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                      const SnackBar(
                        content: Text('Código copiado'),
                        duration: Duration(seconds: 2),
                      ),
                    );
                  },
                ),
              ],
            ),
          ),
          Divider(height: 1, color: AppColors.line),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.all(12),
            child: SelectableText.rich(
              TextSpan(
                style: TextStyle(
                  fontFamily: 'JetBrainsMono',
                  fontSize: 12.5,
                  height: 1.45,
                  color: AppColors.text,
                ),
                children: resaltar(codigo, lenguaje),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
