// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// «Leer imágenes» en Gestión de modelos: instala el modelo de visión.

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../services/vision/lector_vision.dart';
import '../services/vision/vision_model.dart';

class TarjetaVision extends StatefulWidget {
  const TarjetaVision({super.key});

  @override
  State<TarjetaVision> createState() => _TarjetaVisionState();
}

class _TarjetaVisionState extends State<TarjetaVision> {
  double? _progreso;
  bool _bajando = false;

  Future<void> _instalar() async {
    setState(() {
      _bajando = true;
      _progreso = null;
    });
    String? error;
    try {
      await LectorVision.instalar(onProgress: (p) {
        if (mounted) setState(() => _progreso = p.clamp(0, 1));
      });
    } catch (e) {
      error = '$e';
    }
    if (!mounted) return;
    setState(() => _bajando = false);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text(error == null
            ? 'Listo. Vuelve a importar los documentos que tengan imágenes.'
            : 'No se pudo instalar: $error')));
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(
      valueListenable: LectorVision.activo,
      builder: (context, activo, _) => Card(
        margin: const EdgeInsets.only(bottom: 16),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Icon(activo ? Icons.check_circle : Icons.image_search,
                    color: activo ? Colors.green : null),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text('Leer imágenes',
                      style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ]),
              const SizedBox(height: 8),
              Text(activo
                  ? 'Activo. Lee páginas escaneadas, fotos, tablas y gráficos al '
                      'importar un documento. Tarda alrededor de un minuto por '
                      'página${kIsWeb ? '; en el navegador, varios' : ''}.'
                  : 'Saca el texto, las tablas y los datos de los gráficos de tus '
                      'escaneados y fotos, sin salir de este equipo. Descarga '
                      '${VisionModel.displayName} (${VisionModel.sizeMb} MB, una '
                      'sola vez) y usa unos 2 GB de memoria mientras lee. '
                      'Tarda ${kIsWeb ? 'varios minutos' : 'alrededor de un minuto'} por página.'),
              if (_bajando) ...[
                const SizedBox(height: 12),
                Text(_progreso == null
                    ? 'Descargando…'
                    : 'Descargando… ${(_progreso! * 100).round()}%'),
                const SizedBox(height: 6),
                LinearProgressIndicator(value: _progreso),
              ] else if (!activo) ...[
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerRight,
                  child: ElevatedButton.icon(
                    onPressed: _instalar,
                    icon: const Icon(Icons.download),
                    label: const Text('Instalar (${VisionModel.sizeMb} MB)'),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
