// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/screens/memoria_screen.dart
//
// Ajustes → Memoria: lo que LILI recuerda en todas las conversaciones.
// Se añade escribiendo en el chat «Recuerda que …» o desde aquí.

import 'package:flutter/material.dart';

import '../widgets/movimiento.dart';
import '../widgets/panel.dart';

import '../services/memoria/memoria.dart';

class MemoriaScreen extends StatefulWidget {
  const MemoriaScreen({super.key});

  @override
  State<MemoriaScreen> createState() => _MemoriaScreenState();
}

class _MemoriaScreenState extends State<MemoriaScreen> {
  final _ctrl = TextEditingController();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _agregar() async {
    final texto = await showDialog<String>(context: context, builder: (ctx) {
      void guardar() {
        if (_ctrl.text.trim().isNotEmpty) Navigator.pop(ctx, _ctrl.text.trim());
      }
      return AlertDialog(
        title: const Text('Añadir a la memoria'),
        content: TextField(controller: _ctrl, autofocus: true, minLines: 2, maxLines: 5,
          decoration: const InputDecoration(hintText: 'Ej.: Programo en Flutter y uso Windows')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          FilledButton(onPressed: guardar, child: const Text('Guardar')),
        ],
      );
    });
    if (texto == null || !mounted) return;
    await Memoria.instance.agregar(texto);
    if (mounted) _ctrl.clear();
  }
  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
        listenable: Memoria.instance,
        builder: (context, _) {
          final lista = Memoria.instance.recuerdos;
          return PaginaPanel(
            titulo: 'Memoria',
            texto: 'LILI tiene en cuenta estos datos en todas las conversaciones. Escribe en el chat '
                '«Recuerda que …» o añádelos aquí. Se guardan solo en este dispositivo.',
            accion: FilledButton.icon(onPressed: _agregar, icon: const Icon(Icons.add, size: 18), label: const Text('Añadir')),
            children: [
              if (lista.isEmpty)
                const GrupoPanel(relleno: EdgeInsets.all(18), children: [TextoPanel('Todavía no hay nada guardado.')])
              else
                GrupoPanel(children: [
                  for (final r in lista.reversed)
                    ListTile(
                      contentPadding: const EdgeInsets.only(left: 12, right: 4),
                      title: Entrada(child: Text(r.texto)),
                      trailing: IconButton(
                        tooltip: 'Olvidar',
                        icon: const Icon(Icons.delete_outline, size: 20),
                        onPressed: () => Memoria.instance.borrar(r),
                      ),
                    ),
                ]),
            ],
          );
        },
      );
  }
}
