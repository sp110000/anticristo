// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/widgets/code/dialogo_mcp.dart
//
// Servidores MCP que añade la persona y el permiso de cada llamada.

import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../../app_colors.dart';
import '../../services/code/estudio.dart';
import '../../services/code/mcp.dart';

Future<bool> permisoMcp(BuildContext context, HerramientaMcp h, Map<String, dynamic> a) async =>
    await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: Text('El agente quiere usar «${h.nombre}»'),
        content: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
            Text('Servidor: ${h.servidor}'),
            const SizedBox(height: 8),
            SelectableText(const JsonEncoder.withIndent('  ').convert(a),
                style: const TextStyle(fontFamily: 'JetBrainsMono', fontSize: 12)),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('No permitir')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Permitir esta vez')),
        ],
      ),
    ) ??
    false;

Future<void> mostrarMcp(BuildContext context, Estudio e) => showDialog<void>(
    context: context, builder: (_) => ListenableBuilder(listenable: e, builder: (_, __) => _Servidores(e)));

class _Servidores extends StatelessWidget {
  final Estudio e;
  const _Servidores(this.e);

  @override
  Widget build(BuildContext context) => AlertDialog(
    icon: const Icon(Icons.extension_outlined),
    title: const Text('Herramientas externas (MCP)'),
        content: SizedBox(
          width: 520,
          child: SingleChildScrollView(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(
                  'Programas de este equipo que el agente puede usar. Corren sin internet, ven una '
                  'copia del proyecto que no pueden cambiar y te piden permiso en cada llamada.',
                  style: TextStyle(color: AppColors.textMuted, height: 1.4)),
              for (final s in e.servidores)
                SwitchListTile(
          shape: Border(bottom: BorderSide(color: AppColors.line)),
                  title: Text(s.nombre),
                  subtitle: Text('${s.orden}\n${s.carpeta}'),
                  value: s.activo,
                  onChanged: (v) => e.guardarServidores([
                    for (final x in e.servidores)
                      identical(x, s) ? ServidorMcp(s.nombre, s.orden, s.carpeta, activo: v) : x
                  ]),
                  secondary: IconButton(
                      tooltip: 'Quitar ${s.nombre}',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => e.guardarServidores(
                          [for (final x in e.servidores) if (!identical(x, s)) x])),
                ),
            ]),
          ),
        ),
        actions: [
          TextButton(
              onPressed: () => showDialog<void>(context: context, builder: (_) => _Nuevo(e)),
              child: const Text('Añadir servidor')),
          FilledButton(onPressed: () => Navigator.pop(context), child: const Text('Cerrar')),
        ],
      );
}

class _Nuevo extends StatefulWidget {
  final Estudio e;
  const _Nuevo(this.e);

  @override
  State<_Nuevo> createState() => _NuevoState();
}

class _NuevoState extends State<_Nuevo> {
  final _nombre = TextEditingController(), _orden = TextEditingController(), _carpeta = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _nombre.dispose();
    _orden.dispose();
    _carpeta.dispose();
    super.dispose();
  }

  void _guardar() {
    final n = _nombre.text.trim(), o = _orden.text.trim(), c = _carpeta.text.trim();
    if (n.isEmpty || o.isEmpty || c.isEmpty) {
      setState(() => _error = 'Rellena los tres campos.');
    } else if (n.contains('/') || widget.e.servidores.any((s) => s.nombre == n)) {
      setState(() => _error = 'Usa un nombre sin «/» que no esté repetido.');
    } else {
      widget.e.guardarServidores([...widget.e.servidores, ServidorMcp(n, o, c)]);
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: const Text('Añadir servidor'),
        content: SizedBox(
          width: 460,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: _nombre, decoration: const InputDecoration(labelText: 'Nombre')),
            const SizedBox(height: 12),
            TextField(
                controller: _carpeta,
                decoration: InputDecoration(
                    labelText: 'Carpeta del servidor',
                    suffixIcon: IconButton(
                        tooltip: 'Elegir carpeta',
                        icon: const Icon(Icons.folder_open),
                        onPressed: () async {
                          final d = await FilePicker.getDirectoryPath();
                          if (d != null) _carpeta.text = d;
                        }))),
            const SizedBox(height: 12),
            TextField(
                controller: _orden,
                autocorrect: false,
                decoration: InputDecoration(
                    labelText: 'Orden',
                    hintText: 'node servidor.js',
                    errorText: _error),
                onSubmitted: (_) => _guardar()),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
          FilledButton(onPressed: _guardar, child: const Text('Añadir')),
        ],
      );
}
