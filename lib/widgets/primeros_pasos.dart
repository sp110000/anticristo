// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/widgets/primeros_pasos.dart
//
// Lo primero que ve quien entra: qué quiere hacer, preparar la IA en un toque
// y, en la web, la app de su dispositivo.
import 'package:flutter/foundation.dart' show defaultTargetPlatform, kIsWeb;
import 'package:flutter/material.dart';
import 'icono_lili.dart';

import '../app_colors.dart';
import '../screens/mis_modelos_screen.dart';
import '../services/model_manager.dart';
import '../services/platform/descargas.dart';
import 'movimiento.dart';

enum _Modo {
  preguntar('Preguntar', Icons.chat_bubble_outline_rounded, '¿Qué quieres hacer hoy?'),
  programar('Programar', Icons.code_rounded, 'Describe el cambio que quieres hacer…'),
  investigar(
      'Investigar', Icons.menu_book_outlined, 'Pregunta sobre tus documentos o busca en internet…');

  const _Modo(this.nombre, this.icono, this.pista);
  final String nombre, pista;
  final IconData icono;
}

class PrimerosPasos extends StatefulWidget {
  const PrimerosPasos({
    super.key,
    required this.alProgramar,
    required this.alPreguntar,
    required this.alInvestigar,
    this.alAnadir,
    this.entrada,
    this.web = kIsWeb,
  });
  final VoidCallback alProgramar, alPreguntar, alInvestigar;
  final VoidCallback? alAnadir;
  final bool web;
  final TextEditingController? entrada;

  @override
  State<PrimerosPasos> createState() => _PrimerosPasosState();
}

class _PrimerosPasosState extends State<PrimerosPasos> {
  final _propio = TextEditingController();
  TextEditingController get entrada => widget.entrada ?? _propio;
  _Modo modo = _Modo.preguntar;

  @override
  void dispose() {
    _propio.dispose();
    super.dispose();
  }

  void enviar() {
    if (entrada.text.trim().isEmpty) return;
    switch (modo) {
      case _Modo.preguntar:
        widget.alPreguntar();
      case _Modo.programar:
        widget.alProgramar();
      case _Modo.investigar:
        widget.alInvestigar();
    }
  }

  Future<void> _modelos(BuildContext context) async {
    final app = descargaPara(defaultTargetPlatform);
    await showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (ctx) => SafeArea(
            child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  PrepararIA(codigo: modo == _Modo.programar),
                  ListTile(
                      leading: const IconoLili(Icons.memory),
                      title: const Text('Mis modelos'),
                      onTap: () {
                        Navigator.pop(ctx);
                        Navigator.push(context,
                            MaterialPageRoute<void>(builder: (_) => const MisModelosScreen()));
                      }),
                  if (widget.web && app != null)
                    ListTile(
                        leading: const Icon(Icons.download_rounded),
                        title: Text(app.$1),
                        onTap: () => abrirDescarga(app.$2)),
                  if (widget.web && app == null)
                    const ListTile(
                        title: Text(
                            'Para instalar Lili, usa «Añadir a pantalla de inicio» en tu navegador.')),
                ]))));
  }

  void fuentes() {
    setState(() => modo = _Modo.investigar);
    (widget.alAnadir ?? widget.alInvestigar)();
  }

  @override
  Widget build(BuildContext context) {
    final mm = ModelManager.instance;
    final estrecho = MediaQuery.sizeOf(context).width < 520;
    final teclado = MediaQuery.viewInsetsOf(context).bottom > 0;
    return Align(
        alignment: teclado ? Alignment.center : const Alignment(0, -.20),
        child: SingleChildScrollView(
            padding: EdgeInsets.all(estrecho ? 12 : 24),
            child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 900),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  if (!teclado) ...[
                    Text('Lili',
                        style: TextStyle(
                            color: AppColors.text,
                            fontSize: estrecho ? 52 : 64,
                            letterSpacing: -1.7,
                            fontWeight: FontWeight.w600,
                            height: 1.10)),
                    SizedBox(height: estrecho ? 24 : 36),
                  ],
                  MarcoEntrada(
                      child: Column(children: [
                    TextField(
                        key: const ValueKey('primer-mensaje'),
                        controller: entrada,
                        minLines: estrecho ? 2 : 3,
                        maxLines: 5,
                        textInputAction: TextInputAction.send,
                        onSubmitted: (_) => enviar(),
                        style: TextStyle(color: AppColors.text, fontSize: estrecho ? 16 : 17),
                        decoration: InputDecoration(
                            hintText: modo.pista,
                            hintMaxLines: 2,
                            hintStyle: TextStyle(color: AppColors.placeholder),
                            filled: false,
                            contentPadding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none)),
                    Row(children: [
                      IconButton(
                          tooltip: 'Adjuntar documentos',
                          onPressed: fuentes,
                          icon: const IconoLili(Icons.add)),
                      Expanded(
                          flex: 4,
                          child: Align(
                              alignment: Alignment.centerLeft,
                              child: PopupMenuButton<_Modo>(
                                  tooltip: 'Cambiar modo',
                                  initialValue: modo,
                                  onSelected: (m) => setState(() => modo = m),
                                  itemBuilder: (_) => [
                                        for (final m in _Modo.values)
                                          PopupMenuItem(
                                              value: m,
                                              child: Row(children: [
                                                IconoLili(m.icono, size: 18),
                                                const SizedBox(width: 10),
                                                Text(m.nombre)
                                              ]))
                                      ],
                                  child: SizedBox(
                                      height: 48,
                                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                                        IconoLili(modo.icono, color: AppColors.teal, size: 19),
                                        const SizedBox(width: 7),
                                        Flexible(
                                            child:
                                                Text(modo.nombre, overflow: TextOverflow.ellipsis)),
                                        const IconoLili(Icons.expand_more, size: 17)
                                      ]))))),
                      Expanded(
                          flex: estrecho ? 2 : 4,
                          child: Align(
                              alignment: Alignment.centerRight,
                              child: ListenableBuilder(
                                  listenable: mm,
                                  builder: (_, __) => TextButton(
                                      key: const ValueKey('selector-modelo'),
                                      onPressed: () => _modelos(context),
                                      child: estrecho
                                          ? const Tooltip(
                                              message: 'Mis modelos',
                                              child: IconoLili(Icons.memory_rounded))
                                          : Row(mainAxisSize: MainAxisSize.min, children: [
                                              Flexible(
                                                  child: Text(mm.activeModelName ?? 'Modelo local',
                                                      maxLines: 1,
                                                      overflow: TextOverflow.ellipsis,
                                                      style: TextStyle(color: AppColors.text))),
                                              const IconoLili(Icons.expand_more, size: 17)
                                            ]))))),
                      ValueListenableBuilder(
                          valueListenable: entrada,
                          builder: (_, valor, __) => IconButton.filled(
                              tooltip: 'Enviar mensaje',
                              onPressed: valor.text.trim().isEmpty ? null : enviar,
                              style: IconButton.styleFrom(
                                  backgroundColor: AppColors.orange, foregroundColor: Colors.black),
                              icon: const IconoLili(Icons.arrow_upward_rounded))),
                    ]),
                  ])),
                  Container(
                      width: double.infinity,
                      margin: EdgeInsets.symmetric(horizontal: estrecho ? 6 : 20),
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                          color: AppColors.surface,
                          borderRadius: const BorderRadius.vertical(bottom: Radius.circular(18))),
                      child: Wrap(children: [
                        TextButton.icon(
                            onPressed: widget.alProgramar,
                            icon: const IconoLili(Icons.folder_open_outlined, size: 18),
                            label: const Text('Abrir proyecto')),
                        TextButton.icon(
                            onPressed: fuentes,
                            icon: const IconoLili(Icons.attach_file, size: 18),
                            label: const Text('Añadir fuentes')),
                      ])),
                ]))));
  }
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
          decoration:
              BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(12)),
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
                    label: Text(
                        codigo ? 'Descargar ${rec.displayName} ($peso)' : 'Descargar IA ($peso)')),
                TextButton(
                    onPressed: () => Navigator.of(context)
                        .push(MaterialPageRoute<void>(builder: (_) => const MisModelosScreen())),
                    child: const Text('Elegir otra')),
              ]),
            ],
          ]),
        );
      },
    );
  }
}
