// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/screens/settings_screen.dart
// «Mi LILI» y Ajustes. El estilo, compartido con todo lo que se abre desde aquí,
// está en widgets/panel.dart.

import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/material.dart';

import '../widgets/movimiento.dart';
import '../widgets/logo_lili.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../app_colors.dart';
import '../services/database_service.dart';
import '../services/memoria/memoria.dart';
import '../widgets/mapa_actividad.dart';
import '../widgets/marca_autor.dart';
import '../widgets/mosaico_lili.dart';
import '../widgets/panel.dart';
import '../app_state.dart';
import '../services/model_manager.dart';
import '../app_version.dart';
import 'model_management_screen.dart';
import 'mis_modelos_screen.dart';
import '../services/enlace/enlace.dart';
import 'enlace_section.dart';
import '../services/internet/busqueda_internet.dart';
import '../services/gpu/gpu_settings.dart';
import 'imagenes_screen.dart';
import '../services/server/local_api_server.dart';
import '../services/diagnostico/diagnostico_navegador.dart';
import 'aviso_legal_screen.dart';
import 'cifrado_screen.dart';
import 'memoria_screen.dart';
import 'diagnostico_navegador_screen.dart';

/// «Mi LILI» (lo vivido con ella) y, en la otra pestaña, los ajustes.
class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key, this.vista});

  /// Pestaña a la vista; el menú la cambia. Sin ella, abre en los ajustes.
  final ValueNotifier<int>? vista;

  static const miLili = 0, ajustes = 1;

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _propia = ValueNotifier(SettingsScreen.ajustes);
  ValueNotifier<int> get _vista => widget.vista ?? _propia;

  @override
  void dispose() {
    _propia.dispose();
    super.dispose();
  }

  void _abrir(Widget pagina) =>
      Navigator.push(context, MaterialPageRoute<void>(builder: (_) => pagina));

  Widget _fila(IconData icono, String titulo, Widget pagina, [String? detalle]) =>
      FilaPanel(icono, titulo, detalle: detalle, alTocar: () => _abrir(pagina));

  @override
  Widget build(BuildContext context) => TemaPanel(
        child: Scaffold(
          backgroundColor: AppColors.bg,
          appBar: AppBar(leading: botonMenu(context)),
          body: LayoutBuilder(
            builder: (_, hueco) => ValueListenableBuilder(
              valueListenable: _vista,
              builder: (_, vista, __) => SingleChildScrollView(
                padding: margenPanel(hueco.maxWidth),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  const _Presentacion(),
                  const SizedBox(height: 26),
                  SelectorPanel(
                      opciones: const ['Mi LILI', 'Ajustes'],
                      elegida: vista,
                      alElegir: (i) => _vista.value = i),
                  const SizedBox(height: 18),
                  if (vista == SettingsScreen.miLili) _MiLili(alAbrirMemoria: () => _abrir(const MemoriaScreen()))
                  else ..._ajustes(),
                ]),
              ),
            ),
          ),
        ),
      );

  List<Widget> _ajustes() => [
        GrupoPanel(titulo: 'Modelos', children: [
          _fila(Icons.view_in_ar, 'Mis modelos', const MisModelosScreen()),
          _fila(Icons.tune, 'Ajustes del motor', const MisModelosScreen(soloMotor: true)),
          _fila(Icons.download_rounded, 'Catálogo de modelos', const ModelManagementScreen()),
          if (creadorImagenes case final c?) _fila(Icons.image_outlined, 'Imágenes', ImagenesScreen(creador: c)),
        ]),
        GrupoPanel(titulo: 'Este equipo', children: [
          if (GpuSettings.instance.supported)
            _fila(Icons.memory, 'Aceleración por GPU', const PaginaPanel(titulo: 'Aceleración por GPU',
                texto: 'Con una tarjeta gráfica compatible con Vulkan las respuestas pueden ser varias veces más rápidas.',
                children: [_GpuSection()])),
          if (LocalApiServer.instance.supported)
            _fila(Icons.terminal, 'Servidor local', const PaginaPanel(titulo: 'Servidor local',
                texto: 'Usa el modelo cargado desde tu editor u otras herramientas de este equipo.',
                children: [_ApiSection()])),
          if (enlaceHabilitado)
            _fila(Icons.link, 'Otro equipo', const PaginaPanel(titulo: 'Otro equipo', children: [EnlaceSection()])),
          _fila(Icons.wifi, 'Internet', const PaginaPanel(titulo: 'Internet',
              texto: 'LILI trabaja sin conexión. Solo busca fuera si lo activas aquí, y te pide permiso cada vez.',
              children: [_InternetSection()])),
          _fila(Icons.psychology_outlined, 'Memoria', const MemoriaScreen(), 'Lo que recuerda en todas las conversaciones'),
          _fila(Icons.lock_outline, 'Cifrado', const CifradoScreen(), 'Cómo se guardan tus conversaciones'),
        ]),
        GrupoPanel(titulo: 'Acerca de', children: [
          _fila(Icons.shield_outlined, 'Aviso legal y licencia', const AvisoLegalScreen()),
          FilaPanel(Icons.notes, 'Licencias de terceros', alTocar: () => showLicensePage(
                context: context,
                applicationName: 'LILI',
                applicationVersion: 'v$kAppVersion',
                applicationLegalese: '© 2026 Santiago Polo Ballesteros. Todos los derechos reservados.',
              )),
          if (diagnosticoDisponible)
            _fila(Icons.troubleshoot_outlined, 'Diagnóstico del navegador', const DiagnosticoNavegadorScreen(),
                'Espacio, modelos guardados y últimos errores'),
        ]),
        Center(child: Text('LILI v$kAppVersion', style: TextStyle(fontSize: 13, color: AppColors.placeholder))),
        Center(child: MarcaAutor(color: AppColors.placeholder)),
      ];
}

class _Presentacion extends StatelessWidget {
  const _Presentacion();

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: context.read<AppState>(),
        builder: (context, _) {
          final app = context.read<AppState>();
          final chats = app.conversations;
          const fuerte = TextStyle(color: AppColors.white, fontWeight: FontWeight.w500);
          final desde = chats.isEmpty
              ? null
              : chats.map((c) => c.createdAt).reduce((a, b) => a.isBefore(b) ? a : b);
          final dias = desde == null
              ? 0
              : (DateTime.utc(DateTime.now().year, DateTime.now().month, DateTime.now().day)
                          .difference(DateTime.utc(desde.year, desde.month, desde.day))
                          .inHours ~/ 24) + 1;
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const LogoLili(size: 58),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 10,
                runSpacing: 8,
                children: [
                  Entrada(child: Semantics(header: true, child: Text('Mi LILI',
                      style: semiNegrita.copyWith(fontSize: 23, letterSpacing: -.5)))),
                  _EstadoMotor(app: app),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Text.rich(
              chats.isEmpty
                  ? const TextSpan(text: 'Tu primera conversación aparecerá aquí. Todo se queda en este dispositivo.')
                  : TextSpan(children: [
                      const TextSpan(text: 'LILI lleva '),
                      TextSpan(text: '$dias', style: fuerte),
                      TextSpan(text: dias == 1 ? ' día contigo, con ' : ' días contigo, con '),
                      TextSpan(text: '${chats.length}', style: fuerte),
                      TextSpan(text: chats.length == 1 ? ' conversación. ' : ' conversaciones. '),
                      const TextSpan(text: 'Todo se queda en este dispositivo.'),
                    ]),
              style: TextStyle(fontSize: 14, height: 1.55, color: AppColors.muted),
            ),
          ]);
        },
      );
}

class _MiLili extends StatefulWidget {
  const _MiLili({required this.alAbrirMemoria});
  final VoidCallback alAbrirMemoria;

  @override
  State<_MiLili> createState() => _MiLiliState();
}

class _MiLiliState extends State<_MiLili> {
  late final _app = context.read<AppState>();
  Map<DateTime, int> _dias = const {};

  @override
  void initState() {
    super.initState();
    _app.addListener(_contar);
    Memoria.instance.cargar();
    _contar();
  }

  @override
  void dispose() {
    _app.removeListener(_contar);
    super.dispose();
  }

  /// Los avisos llegan también durante una respuesta: solo se cuenta al acabar.
  bool _contando = false;
  Future<void> _contar() async {
    if (_contando || _app.isLoading || !DatabaseService.instance.lista) return;
    _contando = true;
    try {
      final dias = await DatabaseService.instance.preguntasPorDia();
      if (mounted && !mapEquals(dias, _dias)) setState(() => _dias = dias);
    } catch (_) {
      // Sin base de datos, el mapa queda vacío.
    } finally {
      _contando = false;
    }
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const TextoPanel('Cada pregunta que le haces enciende su día'),
        const SizedBox(height: 14),
        MapaActividad(dias: _dias),
        const SizedBox(height: 34),
        Text('LILI puede recordar lo que te importa',
            style: semiNegrita.copyWith(fontSize: 17, letterSpacing: -.3)),
        const SizedBox(height: 8),
        const TextoPanel('Escribe en un chat «Recuerda que…» y lo tendrá en cuenta en todas las conversaciones. '
            'Puedes verlo y borrarlo cuando quieras.'),
        const SizedBox(height: 16),
        Align(
          alignment: Alignment.centerLeft,
          child: ListenableBuilder(
              listenable: Memoria.instance,
              builder: (_, __) {
                final n = Memoria.instance.recuerdos.length;
                return FilledButton(
                    onPressed: widget.alAbrirMemoria,
                    child: Text(n == 0 ? 'Abrir la memoria' : n == 1 ? 'Ver 1 recuerdo' : 'Ver $n recuerdos'));
              }),
        ),
        const SizedBox(height: 26),
        const MosaicoLili(),
      ]);
}

/// Servidor local compatible con OpenAI: para usar el modelo de LILI
/// desde VS Code (Continue, Cline…) u otras herramientas del propio equipo.
class _ApiSection extends StatefulWidget {
  const _ApiSection();

  @override
  State<_ApiSection> createState() => _ApiSectionState();
}

class _ApiSectionState extends State<_ApiSection> {
  final _api = LocalApiServer.instance;
  bool _ocupado = false;

  Future<void> _cambiar(bool v) async {
    setState(() => _ocupado = true);
    await _api.setEnabled(v);
    if (mounted) setState(() => _ocupado = false);
  }

  void _copiar(String texto, String que) {
    Clipboard.setData(ClipboardData(text: texto));
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text('$que copiado')));
  }

  @override
  Widget build(BuildContext context) {
    Widget fila(String etiqueta, String valor) => Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(etiqueta, style: semiNegrita),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.only(left: 12),
          decoration: BoxDecoration(color: AppColors.surfaceGrey, borderRadius: BorderRadius.circular(10)),
          child: Row(children: [
            Expanded(child: SelectableText(etiqueta == 'Token' ? '••••••••••••' : valor,
              style: const TextStyle(fontFamily: 'JetBrainsMono', fontSize: 13))),
            IconButton(tooltip: 'Copiar', icon: const Icon(Icons.copy_rounded, size: 18),
              onPressed: () => _copiar(valor, etiqueta)),
          ]),
        ),
      ]));
    return GrupoPanel(relleno: const EdgeInsets.fromLTRB(16, 8, 16, 16), children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _api.running,
            onChanged: _ocupado ? null : _cambiar,
            title: const Text('API compatible con OpenAI'),
            subtitle: const Text('Solo escucha en 127.0.0.1 y pide el token.'),
          ),
          if (_api.ultimoError != null)
            Text(_api.ultimoError!, style: TextStyle(color: AppColors.danger, fontSize: 13)),
          if (_api.running) ...[
                  fila('URL base', _api.baseUrl),
                  fila('Token', _api.token),
                  fila('Modelo', 'lili'),
                  const SizedBox(height: 14),
                  Align(alignment: Alignment.centerLeft, child: FilledButton(
                    onPressed: () async {
                      await _api.regenerarToken();
                      if (mounted) setState(() {});
                    },
                    child: const Text('Cambiar token'),
                  )),
          ],
        ]);
  }
}

/// «Usar GPU (experimental)». Se aplica al reiniciar la app (ver GpuSettings).
class _InternetSection extends StatelessWidget {
  const _InternetSection();

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: BusquedaInternet.instance,
        builder: (context, _) => GrupoPanel(relleno: const EdgeInsets.fromLTRB(16, 8, 16, 8), children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Buscar en internet'),
            subtitle: const Text('Apruebas cada búsqueda antes de que salga. Solo se envía ese texto.'),
            value: BusquedaInternet.instance.activo,
            onChanged: BusquedaInternet.instance.cambiar,
          ),
        ]),
      );
}

class _GpuSection extends StatelessWidget {
  const _GpuSection();

  @override
  Widget build(BuildContext context) {
    final gpu = GpuSettings.instance;
    return ListenableBuilder(
      listenable: gpu,
      builder: (context, _) {
        final String estado;
        if (gpu.crashedLastTime) {
          estado = 'La app se cerró la última vez que usó la GPU, así que se '
              'ha desactivado. LILI usa el procesador.';
        } else if (gpu.activeThisRun && gpu.devices.isNotEmpty) {
          estado = ['${gpu.enProcesador ? 'Detectada' : 'En uso'}: ${gpu.devices}.', if (gpu.reparto case final r?) '$r.'].join(' ');
        } else if (gpu.activeThisRun) {
          estado = 'No se detectó ninguna GPU compatible (Vulkan). LILI '
              'usa el procesador.';
        } else if (gpu.enabled) {
          estado = 'Se aplicará al reiniciar la app.';
        } else {
          estado = 'LILI usa el procesador.';
        }
        final pendiente = gpu.enabled != gpu.activeThisRun;
        return GrupoPanel(relleno: const EdgeInsets.fromLTRB(16, 8, 16, 16), children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text('Usar GPU (experimental)',
                    style: TextStyle(color: AppColors.text)),
                subtitle: Text(estado,
                    style: TextStyle(
                        color: gpu.crashedLastTime
                            ? AppColors.warning
                            : AppColors.textMuted,
                        fontSize: 12)),
                value: gpu.enabled,
                onChanged: (v) => gpu.setEnabled(v),
              ),
              Text(
                'Aún no se ha probado en '
                'muchos equipos: si la app se cierra, se desactiva sola.'
                '${pendiente ? ' Cierra y vuelve a abrir LILI para aplicar el cambio.' : ''}',
                style: TextStyle(
                    color: AppColors.textMuted, fontSize: 13, height: 1.5),
              ),
            ]);
      },
    );
  }
}

class _EstadoMotor extends StatelessWidget {
  const _EstadoMotor({required this.app, this.detalle = false});
  final AppState app;
  final bool detalle;

  @override
  Widget build(BuildContext context) {
    final motor = ModelManager.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([motor, app]),
      builder: (context, _) {
        const id = ModelId.general;
        final estado = app.isLoadingModel ? ModelState.loading : motor.getState(id);
        final (texto, color, mensaje) = switch (estado) {
          ModelState.ready => ('IA activa', AppColors.success, 'El motor está listo para responder.'),
          ModelState.loading => ('Cargando', AppColors.teal, 'Preparando el modelo.'),
          ModelState.downloading => ('Cargando', AppColors.teal, 'Descargando el modelo.'),
          ModelState.error => ('Error', AppColors.danger, motor.getError(id) ?? 'El modelo no se pudo cargar.'),
          ModelState.unloading => ('IA inactiva', AppColors.muted, 'Liberando memoria.'),
          ModelState.downloaded => ('IA inactiva', AppColors.muted, 'Modelo disponible, aún sin cargar.'),
          ModelState.notDownloaded => ('IA inactiva', AppColors.muted, 'Elige un modelo para empezar.'),
        };
        if (detalle) {
          final nombre = app.loadingModelName != null && app.isLoadingModel
              ? app.loadingModelName : motor.activeModelName ?? motor.fichaActiva?.nombre;
          return SafeArea(child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(22, 0, 22, 24),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(texto, style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 22)),
              const SizedBox(height: 12),
              if (nombre != null) Text(nombre, style: semiNegrita),
              Text(mensaje),
              const SizedBox(height: 20),
              FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Mis modelos')),
            ]),
          ));
        }
        return TextButton(
          style: TextButton.styleFrom(
            foregroundColor: color, backgroundColor: color.withValues(alpha: .10),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            shape: const StadiumBorder(), minimumSize: const Size(48, 36),
          ),
          onPressed: () async {
            final abrir = await showModalBottomSheet<bool>(
              context: context, showDragHandle: true,
              builder: (_) => _EstadoMotor(app: app, detalle: true));
            if (abrir == true && context.mounted) {
              Navigator.push(context, MaterialPageRoute<void>(builder: (_) => const MisModelosScreen()));
            }
          },
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            _Pulso(estado: estado, color: color),
            const SizedBox(width: 6),
            Flexible(child: Text(texto, style: semiNegrita)),
            const Icon(Icons.chevron_right, size: 18),
          ]),
        );
      },
    );
  }
}

class _Pulso extends StatefulWidget {
  const _Pulso({required this.estado, required this.color});
  final ModelState estado;
  final Color color;

  @override
  State<_Pulso> createState() => _PulsoState();
}

class _PulsoState extends State<_Pulso> with SingleTickerProviderStateMixin {
  late final reloj = AnimationController(vsync: this, duration: const Duration(milliseconds: 2100));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (WidgetsBinding.instance is WidgetsFlutterBinding &&
        TickerMode.of(context) && !MediaQuery.disableAnimationsOf(context)) {
      if (!reloj.isAnimating) reloj.repeat();
    } else {
      reloj.stop();
    }
  }

  @override
  void dispose() {
    reloj.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox.square(dimension: 18,
    child: AnimatedBuilder(animation: reloj, builder: (_, __) {
      final t = reloj.isAnimating ? reloj.value : 0.0;
      final color = widget.color;
      if (widget.estado == ModelState.loading || widget.estado == ModelState.downloading) {
        return Transform.rotate(angle: t * 12.56637, child: const CircularProgressIndicator(
          value: .72, strokeWidth: 2, color: AppColors.orange));
      }
      final error = widget.estado == ModelState.error;
      final activo = widget.estado == ModelState.ready;
      final fase = error ? (t < .44 ? (t / .22) % 1 : 1.0) : t;
      final aire = Curves.easeInOut.transform(1 - (2 * t - 1).abs());
      return Stack(alignment: Alignment.center, children: [
        if (activo || error)
          _punto(10 + 8 * fase, color.withValues(alpha: .25 * (1 - fase))),
        _punto(activo || error ? 9 : 8 + 2 * aire, color),
      ]);
    }));

  Widget _punto(double lado, Color color) => Container(width: lado, height: lado,
    decoration: BoxDecoration(shape: BoxShape.circle, color: color));
}
