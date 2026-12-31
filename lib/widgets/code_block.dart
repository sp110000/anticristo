// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/widgets/code_block.dart
//
// Bloques de código de las respuestas: lenguaje, botón «Copiar» y colores de
// sintaxis (`ColoresCodigo`, sin red). Se enchufa en
// `MarkdownBody` como constructor del elemento `pre`.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:markdown/markdown.dart' as md;

import '../app_colors.dart';
import '../screens/aplicar_cambios_screen.dart';
import '../services/code/colores_codigo.dart';
import '../services/code/ficheros_proyecto.dart';
import '../services/code/line_diff.dart';

/// [codigo] con los colores de su [lenguaje] (etiqueta o extensión).
List<TextSpan> resaltar(String codigo, String? lenguaje) => pintaCodigo(
    codigo, ColoresCodigo.de(codigo, ColoresCodigo.lenguaje(lenguaje)));

/// [texto] pintado con sus [tramos].
List<TextSpan> pintaCodigo(String texto, List<TramoCodigo> tramos) => [
      for (final t in tramos)
        TextSpan(
            text: texto.substring(t.ini, t.fin),
            style: t.clase == ClaseCodigo.texto
                ? null
                : TextStyle(color: AppColors.codigo(t.clase)))
    ];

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
