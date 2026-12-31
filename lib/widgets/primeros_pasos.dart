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
import 'inicio_acciones.dart';

enum _Modo {
  preguntar('Preguntar', Icons.chat_bubble_outline_rounded,
      'Pregunta lo que quieras...'),
  programar(
      'Programar', Icons.code_rounded, 'Describe el cambio que quieres hacer…'),
  investigar('Investigar', Icons.menu_book_outlined,
      'Pregunta sobre tus documentos o busca en internet…'),
  dibujar('Dibujar', Icons.image_outlined, 'Describe la imagen que quieres crear…');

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
    this.alDibujar,
    this.entrada,
    this.web = kIsWeb,
  });
  final VoidCallback alProgramar, alPreguntar, alInvestigar;
  final VoidCallback? alAnadir;

  /// `null` donde no se pueden crear imágenes: la opción no aparece.
  final VoidCallback? alDibujar;
  final bool web;
  final TextEditingController? entrada;

  @override
  State<PrimerosPasos> createState() => PrimerosPasosState();
}

class PrimerosPasosState extends State<PrimerosPasos> {
  final _propio = TextEditingController();
  final _foco = FocusNode();
  final _fila = ScrollController();
  void sugerir(String nombre) {
    if (nombre == 'Inspiración') {
      showModalBottomSheet<String>(
          context: context,
          showDragHandle: true,
          builder: (ctx) => SafeArea(
                  child: ListView(shrinkWrap: true, children: [
                for (final item in ideasInicio.keys)
                  ListTile(
                      title: Text(item), onTap: () => Navigator.pop(ctx, item))
              ]))).then((valor) {
        if (mounted && valor != null) sugerir(valor);
      });
      return;
    }
    if (nombre == 'Crear app') {
      widget.alProgramar();
      return;
    }
    final pista = ideasInicio[nombre] ?? '';
    if (pista.isNotEmpty && entrada.text.isEmpty) {
      entrada.value = TextEditingValue(
          text: pista,
          selection: TextSelection.collapsed(offset: pista.length));
    }
    setState(() => _modo = nombre == 'Investigación profunda'
        ? _Modo.investigar
        : _Modo.preguntar);
    _foco.requestFocus();
  }

  TextEditingController get entrada => widget.entrada ?? _propio;
  _Modo _modo = _Modo.preguntar;

  @override
  void dispose() {
    _foco.dispose();
    _fila.dispose();
    _propio.dispose();
    super.dispose();
  }

  void enviar() {
    if (entrada.text.trim().isEmpty) return;
    switch (_modo) {
      case _Modo.preguntar:
        widget.alPreguntar();
      case _Modo.programar:
        widget.alProgramar();
      case _Modo.investigar:
        widget.alInvestigar();
      case _Modo.dibujar:
        widget.alDibujar?.call();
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
                  PrepararIA(codigo: _modo == _Modo.programar),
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
                  if (widget.web && app != null)
                    ListTile(
                        leading: const Icon(Icons.download_rounded),
                        title: Text(app.$1),
                        onTap: () => abrirDescarga(app.$2)),
                  if (widget.web && app == null)
                    const ListTile(
                        title: Text(
                            'Para instalar LILI, usa «Añadir a pantalla de inicio» en tu navegador.')),
                ]))));
  }

  void fuentes() {
    setState(() => _modo = _Modo.investigar);
    (widget.alAnadir ?? widget.alInvestigar)();
  }

  @override
  Widget build(BuildContext context) {
    final mm = ModelManager.instance;
    final estrecho = MediaQuery.sizeOf(context).width < 520;
    final teclado = MediaQuery.viewInsetsOf(context).bottom > 0;
    final grande = MediaQuery.sizeOf(context).width >= 900;
    final letra = MediaQuery.textScalerOf(context).scale(14) / 14;
    final tono = AppColors.muted;
    final estilo = TextButton.styleFrom(
        foregroundColor: tono,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        textStyle: const TextStyle(
            fontFamily: 'Inter', fontWeight: FontWeight.w400, fontSize: 14));
    return Column(children: [
      Expanded(
          child: Align(
              alignment: teclado ? Alignment.center : const Alignment(0, -.16),
              child: SingleChildScrollView(
                  padding: EdgeInsets.symmetric(
                      horizontal: estrecho ? 12 : 24, vertical: 12),
                  child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 768),
                      child: Column(mainAxisSize: MainAxisSize.min, children: [
                        if (!teclado) ...[
                          Text('LILI',
                              style: TextStyle(
                                  color: AppColors.text,
                                  fontVariations: const [
                                    FontVariation('wght', 700)
                                  ],
                                  fontSize: estrecho ? 48 : 60,
                                  height: 1.08,
                                  letterSpacing: 4,
                                  fontWeight: FontWeight.w700)),
                          SizedBox(height: estrecho ? 18 : 22),
                        ],
                        MarcoEntrada(
                            child: Column(children: [
                          TextField(
                              key: const ValueKey('primer-mensaje'),
                              focusNode: _foco,
                              controller: entrada,
                              minLines: 2,
                              maxLines: 5,
                              textInputAction: TextInputAction.send,
                              onSubmitted: (_) => enviar(),
                              style: TextStyle(
                                  color: AppColors.text,
                                  fontSize: 16,
                                  height: 1.3),
                              decoration: InputDecoration(
                                  hintText: _modo.pista,
                                  hintMaxLines: 2,
                                  hintStyle: TextStyle(
                                      color: AppColors.placeholder,
                                      letterSpacing: 0),
                                  filled: false,
                                  contentPadding:
                                      const EdgeInsets.fromLTRB(10, 12, 10, 2),
                                  border: InputBorder.none,
                                  enabledBorder: InputBorder.none,
                                  focusedBorder: InputBorder.none)),
                          if (!estrecho) const SizedBox(height: 14),
                          Row(children: [
                            IconButton(
                                tooltip: 'Adjuntar documentos',
                                onPressed: fuentes,
                                icon: const IconoLili(Icons.add, size: 20)),
                            if (!estrecho) const Spacer(),
                            Flexible(
                                flex: 4,
                                child: Align(
                                    alignment: Alignment.centerRight,
                                    child: PopupMenuButton<_Modo>(
                                        tooltip: 'Cambiar modo',
                                        initialValue: _modo,
                                        onSelected: (m) =>
                                            setState(() => _modo = m),
                                        itemBuilder: (_) => [
                                              for (final m in _Modo.values)
                                                if (m != _Modo.dibujar || widget.alDibujar != null)
                                                PopupMenuItem(
                                                    value: m,
                                                    child: Row(children: [
                                                      IconoLili(m.icono,
                                                          size: 18),
                                                      const SizedBox(width: 10),
                                                      Text(m.nombre)
                                                    ]))
                                            ],
                                        child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                                vertical: 10),
                                            child: Text(
                                                _modo == _Modo.preguntar
                                                    ? 'Instantáneo'
                                                    : _modo.nombre,
                                                style: TextStyle(
                                                    fontSize: 13,
                                                    color: AppColors.text),
                                                overflow:
                                                    TextOverflow.ellipsis))))),
                            ListenableBuilder(
                                listenable: mm,
                                builder: (_, __) => Tooltip(
                                    message: mm.fichaActiva?.nombre ??
                                        mm.activeModelName ??
                                        'Mis modelos',
                                    child: TextButton(
                                        key: const ValueKey('selector-modelo'),
                                        style: estilo.copyWith(
                                            minimumSize:
                                                const WidgetStatePropertyAll(
                                                    Size(32, 40)),
                                            padding: const WidgetStatePropertyAll(
                                                EdgeInsets.symmetric(
                                                    horizontal: 5))),
                                        onPressed: () => _modelos(context),
                                        child: estrecho
                                            ? const IconoLili(Icons.memory,
                                                size: 17)
                                            : Text('Local',
                                                style: TextStyle(
                                                    fontSize: 13,
                                                    color: AppColors.placeholder))))),
                            if (!estrecho)
                              IconButton(
                                  tooltip: 'Dictado',
                                  icon:
                                      const IconoLili(Icons.mic_none, size: 17),
                                  onPressed: () => ScaffoldMessenger.maybeOf(
                                          context)
                                      ?.showSnackBar(const SnackBar(
                                          content: Text(
                                              'Usa el dictado del teclado de tu dispositivo para escribir aquí.')))),
                            ValueListenableBuilder(
                                valueListenable: entrada,
                                builder: (_, valor, __) => IconButton.filled(
                                    tooltip: 'Enviar mensaje',
                                    onPressed: valor.text.trim().isEmpty
                                        ? null
                                        : enviar,
                                    style: IconButton.styleFrom(
                                        minimumSize: const Size.square(36),
                                        fixedSize: const Size.square(36),
                                        backgroundColor: AppColors.orange,
                                        foregroundColor: Colors.black,
                                        disabledBackgroundColor:
                                            AppColors.lineStrong,
                                        disabledForegroundColor:
                                            AppColors.surface),
                                    icon: const IconoLili(
                                        Icons.arrow_upward_rounded,
                                        size: 18))),
                          ])
                        ])),
                        Container(
                            width: double.infinity,
                            margin: EdgeInsets.symmetric(
                                horizontal: estrecho ? 6 : 20),
                            padding: EdgeInsets.symmetric(
                                horizontal: 8, vertical: estrecho ? 0 : 8),
                            decoration: BoxDecoration(
                                color: AppColors.surface2,
                                borderRadius: const BorderRadius.vertical(
                                    bottom: Radius.circular(18))),
                            child: Wrap(children: [
                              TextButton.icon(
                                  style: estilo,
                                  onPressed: widget.alProgramar,
                                  icon: const IconoLili(Icons.folder_outlined,
                                      size: 16),
                                  label: Text(estrecho
                                      ? 'Proyecto'
                                      : 'Seleccionar proyecto')),
                              TextButton.icon(
                                  style: estilo,
                                  onPressed: () =>
                                      complementosInicio(context, fuentes),
                                  icon: const IconoLili(
                                      Icons.extension_outlined,
                                      size: 16),
                                  label: const Text('Complementos')),
                            ])),
                        if (!teclado) ...[
                          const SizedBox(height: 24),
                          Padding(
                              padding: EdgeInsets.symmetric(
                                  horizontal: estrecho ? 0 : 28),
                              child: SizedBox(
                                  height: 32 * letra.clamp(1, 3),
                                  child: Row(children: [
                                    Expanded(
                                        child: ListView(
                                            controller: _fila,
                                            scrollDirection: Axis.horizontal,
                                            children: [
                                          for (final (i, nombre)
                                              in ideasInicio.keys.indexed)
                                            Padding(
                                                padding: const EdgeInsets.only(
                                                    right: 7),
                                                child: TextButton.icon(
                                                    style: estilo.copyWith(
                                                        backgroundColor:
                                                            WidgetStatePropertyAll(
                                                                AppColors
                                                                    .surface2),
                                                        tapTargetSize:
                                                            MaterialTapTargetSize
                                                                .shrinkWrap,
                                                        shape:
                                                            const WidgetStatePropertyAll(
                                                                StadiumBorder())),
                                                    onPressed: () =>
                                                        sugerir(nombre),
                                                    icon: IconoLili(
                                                        const [
                                                          Icons.view_in_ar,
                                                          Icons.slideshow,
                                                          Icons.biotech,
                                                          Icons.build_outlined,
                                                          Icons
                                                              .description_outlined
                                                        ][i],
                                                        size: 16),
                                                    label: Text(nombre)))
                                        ])),
                                    IconButton(
                                        tooltip: 'Más ideas',
                                        style: IconButton.styleFrom(
                                            backgroundColor: AppColors.surface2,
                                            padding: EdgeInsets.zero,
                                            minimumSize: const Size.square(32),
                                            tapTargetSize: MaterialTapTargetSize
                                                .shrinkWrap),
                                        onPressed: () {
                                          if (_fila.offset >=
                                              _fila.position.maxScrollExtent -
                                                  1) {
                                            sugerir('Inspiración');
                                          } else {
                                            _fila.animateTo(
                                                _fila.position.maxScrollExtent,
                                                duration: ritmo(context, 300),
                                                curve: Curves.easeOut);
                                          }
                                        },
                                        icon: const IconoLili(
                                            Icons.chevron_right,
                                            size: 16)),
                                  ]))),
                        ],
                      ]))))),
      if (grande && !teclado)
        TextButton.icon(
            style: estilo.copyWith(
                foregroundColor: WidgetStatePropertyAll(AppColors.placeholder)),
            onPressed: () => sugerir('Inspiración'),
            icon: const IconoLili(Icons.lightbulb_outline_rounded, size: 16),
            label: const Text('Explorar inspiración')),
      if (grande && !teclado) const SizedBox(height: 10),
    ]);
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
            const {
              ModelState.ready,
              ModelState.downloaded,
              ModelState.unloading
            }.contains(estado)) {
          return const SizedBox.shrink();
        }
        final rec = codigo ? mm.recomendadoCodigo : mm.recommendedModel;
        if (rec == null) return const SizedBox.shrink();
        final p = mm.getProgress(ModelId.general);
        final bajando =
            estado == ModelState.downloading || estado == ModelState.loading;
        final peso = rec.sizeMb >= 1024
            ? '${(rec.sizeMb / 1024).toStringAsFixed(1).replaceAll('.', ',')} GB'
            : '${rec.sizeMb} MB';
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: BorderRadius.circular(12)),
          child:
              Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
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
                  child: Text(
                      'No se pudo preparar. Comprueba la conexión y repite.',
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
                    onPressed: () => Navigator.of(context).push(
                        MaterialPageRoute<void>(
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
