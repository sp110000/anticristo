import 'package:flutter/material.dart';

import '../../services/code/estudio.dart';
import '../../services/enlace/cliente_enlace.dart';
import '../../services/enlace/enlace.dart';
import '../../services/enlace/enlace_app.dart';
import '../../services/enlace/pruebas_code.dart';

class BotonPruebaPc extends StatelessWidget {
  final Estudio estudio;
  const BotonPruebaPc({super.key, required this.estudio});

  Future<void> _elegir(BuildContext context) async {
    final repo = estudio.repo;
    if (repo == null || estudio.bloqueado) return;
    try {
      final destinos = (await EnlaceApp.destinos()).where((d) => d.huella != null).toList();
      if (!context.mounted || repo != estudio.repo || estudio.bloqueado) return;
      if (destinos.isEmpty) {
        throw const FormatException('Conecta tu PC en Ajustes → Otro equipo.');
      }
      final archivos = {
        for (final n in repo.files.names)
          if (PruebasCode.extension.hasMatch(n)) n: repo.files.contents(n),
      };
      final bytes = PruebasCode.preparar(archivos).length;
      final elegido = await showDialog<DestinoRemoto>(
        context: context,
        builder: (ctx) => SimpleDialog(
          title: const Text('Probar en mi PC'),
          contentPadding: const EdgeInsets.all(18),
          children: [
            Text('Se enviará esta copia de ${archivos.length} archivos '
                '(${(bytes / 1024).toStringAsFixed(1)} KiB). Revisa si contienen datos privados.'),
            ExpansionTile(title: const Text('Archivos que se enviarán'),
              children: [for (final ruta in archivos.keys) ListTile(title: Text(ruta))]),
            const Text('En el PC, autoriza una prueba para este dispositivo. '
                'El resultado no verifica el encargo completo.'),
            for (final d in destinos)
              ListTile(leading: const Icon(Icons.computer), title: const Text('Enviar y probar'),
                subtitle: Text([d.nombre, d.url.authority, if (d.dispositivo != null) 'ID ${d.dispositivo}'].join(' · ')),
                onTap: () => Navigator.pop(ctx, d)),
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
          ],
        ),
      );
      if (!context.mounted || elegido == null || estudio.repo != repo || estudio.bloqueado) return;
      if (archivos.entries.any((e) => !repo.files.names.contains(e.key) ||
          repo.files.contents(e.key) != e.value) ||
          repo.files.names.where(PruebasCode.extension.hasMatch).length != archivos.length) {
        throw const FormatException('La copia cambió. Revisa los archivos otra vez.');
      }
      await estudio.pruebaExterna((corte) => ClienteEnlace(elegido).probar(archivos, corte: corte));
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(
          e is FormatException ? e.message : 'No se pudo preparar la prueba.')));
    }
  }

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Probar en mi PC',
    onPressed: estudio.bloqueado ? null : () => _elegir(context),
    icon: const Icon(Icons.computer, size: 19),
  );
}
