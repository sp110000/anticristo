// Copyright (c) 2026 Santiago Polo Ballesteros. Ver LICENSE.
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../app_colors.dart';
import '../screens/mis_modelos_screen.dart';
import '../services/code/estudio.dart';
import '../services/code/mcp.dart';
import '../services/platform/descargas.dart';
import 'code/dialogo_mcp.dart';
import 'icono_lili.dart';

/// Lo que se puede empezar desde el inicio, en orden.
const ideasInicio = <String, ({IconData icono, String pista})>{
  'Documentos': (icono: Icons.notes, pista: ''),
  'Hojas de cálculo': (icono: Icons.table_chart_outlined, pista: ''),
  'Diapositivas': (icono: Icons.slideshow, pista: ''),
  '3D Make': (icono: Icons.view_in_ar, pista: ''),
  'Investigación profunda': (icono: Icons.biotech, pista: ''),
  'Crear app': (icono: Icons.build_outlined, pista: ''),
  'Documentación': (icono: Icons.description_outlined, pista: 'Redacta una guía con ejemplos de uso para '),
};

void descargaInicio(BuildContext context) {
  final app = descargaPara(defaultTargetPlatform);
  if (app != null) {
    abrirDescarga(app.$2);
    return;
  }
  showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
              title: const Text('Instalar LILI'),
              content: const Text(
                  'En el menú del navegador, elige Añadir al Dock o Añadir a pantalla de inicio.'),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Cerrar'))
              ]));
}

Future<void> complementosInicio(
        BuildContext context, VoidCallback biblioteca) =>
    showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (ctx) => SafeArea(
                child: ListView(shrinkWrap: true, children: [
              if (ClienteMcp.disponible)
                ListTile(
                    leading: const IconoLili(Icons.extension_outlined),
                    title: const Text('Servidores MCP'),
                    onTap: () {
                      Navigator.pop(ctx);
                      mostrarMcp(context, Estudio.app);
                    }),
              ListTile(
                  leading: const IconoLili(Icons.memory),
                  title: const Text('Mis modelos'),
                  onTap: () {
                    Navigator.pop(ctx);
                    Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                            builder: (_) => const MisModelosScreen()));
                  }),
              ListTile(
                  leading: const IconoLili(Icons.library_books_outlined),
                  title: const Text('Biblioteca de documentos'),
                  onTap: () {
                    Navigator.pop(ctx);
                    biblioteca();
                  }),
            ])));

Widget accionesEscritorio(BuildContext context) => Padding(
    padding: const EdgeInsets.only(right: 10),
    child: TextButton(
        style: TextButton.styleFrom(
            minimumSize: const Size(0, 26),
            visualDensity: VisualDensity.standard,
            padding: const EdgeInsets.symmetric(horizontal: 9),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            foregroundColor: AppColors.text,
            backgroundColor: AppColors.surface2,
            textStyle: const TextStyle(
                fontFamily: 'Inter',
                fontWeight: FontWeight.w400,
                fontSize: 12)),
        onPressed: () => descargaInicio(context),
        child: const Text('Descargar LILI para escritorio')));
