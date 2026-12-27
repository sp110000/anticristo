// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/widgets/primeros_pasos.dart
//
// Lo primero que ve quien entra: qué quiere hacer, preparar la IA en un toque
// y, en la web, la app de su dispositivo.
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';

import '../app_colors.dart';
import '../screens/mis_modelos_screen.dart';
import '../services/model_manager.dart';
import '../services/platform/descargas.dart';
import 'logo_intelligence.dart';

class PrimerosPasos extends StatelessWidget {
  const PrimerosPasos({
    super.key,
    required this.alProgramar,
    required this.alPreguntar,
    required this.alInvestigar,
    this.web = kIsWeb,
  });
  final VoidCallback alProgramar, alPreguntar, alInvestigar;
  final bool web;

  @override
  Widget build(BuildContext context) {
    final app = descargaPara(defaultTargetPlatform);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Center(child: LogoIntelligence(size: 132)),
            const SizedBox(height: 22),
            Text('¿Qué quieres hacer?',
                style: TextStyle(
                    color: AppColors.text, fontSize: 26, letterSpacing: -0.6, fontWeight: FontWeight.w700)),
            const SizedBox(height: 16),
            _opcion(Icons.code_rounded, 'Programar',
                'Abre o crea un proyecto y edítalo con la IA', alProgramar),
            _opcion(Icons.chat_bubble_outline_rounded, 'Preguntar',
                'Conversa con el modelo', alPreguntar),
            _opcion(Icons.folder_outlined, 'Investigar',
                'En tus documentos o en internet', alInvestigar),
            const SizedBox(height: 12),
            const PrepararIA(),
            if (web) ...[
              const SizedBox(height: 16),
              if (app != null)
                OutlinedButton.icon(
                    onPressed: () => abrirDescarga(app.$2),
                    icon: const Icon(Icons.download_rounded, size: 18),
                    label: Text(app.$1))
              else
                Text(
                    'Para tenerla como app, usa «Añadir a pantalla de inicio» o '
                    '«Instalar» en el menú de tu navegador.',
                    style: TextStyle(color: AppColors.textMuted, height: 1.45)),
            ],
          ]),
        ),
      ),
    );
  }

  Widget _opcion(IconData i, String titulo, String detalle, VoidCallback f) => Card(
        margin: const EdgeInsets.only(bottom: 8),
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          leading: Icon(i, color: AppColors.orange),
          title: Text(titulo, style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text(detalle),
          trailing: const Icon(Icons.chevron_right_rounded),
          onTap: f,
        ),
      );
}

/// Un botón que descarga el modelo recomendado para este dispositivo. No
/// ocupa nada si ya hay un modelo.
class PrepararIA extends StatelessWidget {
  /// Ofrece el mejor para programar, no el mejor para conversar.
  final bool codigo;
  const PrepararIA({super.key, this.codigo = false});

  @override
  Widget build(BuildContext context) {
    final mm = ModelManager.instance;
    return ListenableBuilder(
      listenable: mm,
      builder: (context, _) {
        final estado = mm.getState(ModelId.general);
        if (mm.biblioteca.isNotEmpty ||
            const {ModelState.ready, ModelState.downloaded, ModelState.unloading}
                .contains(estado)) {
          return const SizedBox.shrink();
        }
        final rec = codigo ? mm.recomendadoCodigo : mm.recommendedModel;
        if (rec == null) return const SizedBox.shrink();
        final p = mm.getProgress(ModelId.general);
        final bajando = estado == ModelState.downloading || estado == ModelState.loading;
        final peso = rec.sizeMb >= 1024
            ? '${(rec.sizeMb / 1024).toStringAsFixed(1).replaceAll('.', ',')} GB'
            : '${rec.sizeMb} MB';
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
              color: AppColors.surface, borderRadius: BorderRadius.circular(12)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(
                bajando
                    ? p > 0 && p < 1
                        ? 'Descargando ${rec.displayName} · ${(p * 100).round()} %'
                        : 'Preparando ${rec.displayName}…'
                    : 'Falta la IA. Se descarga una vez y después funciona sin internet.',
                style: TextStyle(color: AppColors.text, height: 1.45)),
            const SizedBox(height: 12),
            if (bajando)
              LinearProgressIndicator(value: p > 0 && p < 1 ? p : null)
            else ...[
              if (estado == ModelState.error)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text('No se pudo preparar. Comprueba la conexión y repite.',
                      style: TextStyle(color: AppColors.danger)),
                ),
              Wrap(spacing: 8, runSpacing: 8, children: [
                FilledButton.icon(
                    onPressed: () async {
                      final avisos = ScaffoldMessenger.of(context);
                      try {
                        await mm.installCatalogModel(rec);
                      } catch (e) {
                        avisos.showSnackBar(SnackBar(content: Text('$e')));
                      }
                    },
                    icon: const Icon(Icons.download_rounded, size: 18),
                    label: Text(codigo
                        ? 'Descargar ${rec.displayName} ($peso)'
                        : 'Descargar IA ($peso)')),
                TextButton(
                    onPressed: () => Navigator.of(context).push(MaterialPageRoute<void>(
                        builder: (_) => const MisModelosScreen())),
                    child: const Text('Elegir otra')),
              ]),
            ],
          ]),
        );
      },
    );
  }
}
