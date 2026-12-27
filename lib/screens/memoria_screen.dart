// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/screens/memoria_screen.dart
//
// Ajustes → Memoria: lo que Vierordt recuerda en todas las conversaciones.
// Se añade escribiendo en el chat «Recuerda que …» o desde aquí.

import 'package:flutter/material.dart';

import '../widgets/movimiento.dart';

import '../app_colors.dart';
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
    await Memoria.instance.agregar(_ctrl.text);
    _ctrl.clear();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(title: const Text('Intelligence')),
      body: ListenableBuilder(
        listenable: Memoria.instance,
        builder: (context, _) {
          final lista = Memoria.instance.recuerdos;
          return Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 700), child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Entrada(child: Text('Memoria', style: TextStyle(fontSize: 30, fontWeight: FontWeight.w700))),
              const SizedBox(height: 12),
              Text(
                'Intelligence tiene en cuenta estos datos en todas las '
                'conversaciones. Escribe en el chat «Recuerda que …» o '
                'añádelos aquí. Se guardan solo en este dispositivo.',
                style: TextStyle(
                    color: AppColors.textMuted, fontSize: 13, height: 1.5),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _ctrl,
                      decoration: const InputDecoration(
                        hintText: 'Ej.: Programo en Flutter y uso Windows',
                      ),
                      onSubmitted: (_) => _agregar(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                      onPressed: _agregar, child: const Text('Añadir')),
                ],
              ),
              const SizedBox(height: 16),
              if (lista.isEmpty)
                Text('Todavía no hay nada guardado.',
                    style: TextStyle(color: AppColors.textMuted)),
              for (final r in lista.reversed)
                Card(
                  elevation: 0,
                  color: AppColors.surface2,
                  child: ListTile(
                    leading: const Icon(Icons.bookmark_outline),
                    title: Entrada(child: Text(r.texto)),
                    trailing: IconButton(
                      tooltip: 'Olvidar',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => Memoria.instance.borrar(r),
                    ),
                  ),
                ),
            ],
          )));
        },
      ),
    );
  }
}
