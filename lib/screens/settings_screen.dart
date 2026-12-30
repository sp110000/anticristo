// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/screens/settings_screen.dart
// Pantalla de ajustes refactorizada para usar ListenableBuilder

import 'package:flutter/material.dart';

import '../widgets/movimiento.dart';
import '../widgets/logo_intelligence.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../app_colors.dart';
import '../widgets/marca_autor.dart';
import '../app_state.dart';
import '../services/model_manager.dart';
import '../app_version.dart';
import 'model_management_screen.dart';
import 'mis_modelos_screen.dart';
import '../services/enlace/enlace.dart';
import 'enlace_section.dart';
import '../services/internet/busqueda_internet.dart';
import '../services/gpu/gpu_settings.dart';
import '../services/imagenes/creador_imagenes.dart';
import 'imagenes_screen.dart';
import '../services/tema_app.dart';
import '../services/server/local_api_server.dart';
import '../services/diagnostico/diagnostico_navegador.dart';
import 'aviso_legal_screen.dart';
import 'memoria_screen.dart';
import 'diagnostico_navegador_screen.dart';

/// `null` donde esta instalación no trae el motor de imágenes.
final _creador = crearCreadorImagenes();

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(title: const Row(children: [
        LogoIntelligence(size: 36), SizedBox(width: 8),
        Flexible(child: Text('Intelligence', style: TextStyle(fontSize: 20))),
      ])),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Center(child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: double.infinity, child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 10,
              children: [
                const Entrada(child: Text('Ajustes', style: TextStyle(
                  fontSize: 32, fontWeight: FontWeight.w700, letterSpacing: -1))),
                _EstadoMotor(app: context.read<AppState>()),
              ],
            )),
            const SizedBox(height: 16),
            const _Apariencia(),
            const SizedBox(height: 16),
            _fila(context, Icons.smart_toy_outlined, 'Mis modelos', const MisModelosScreen()),
            _fila(context, Icons.tune, 'Ajustes del motor', const MisModelosScreen(soloMotor: true)),
            _fila(context, Icons.download_outlined, 'Catálogo de modelos', const ModelManagementScreen()),
            if (_creador case final c?) _fila(context, Icons.image_outlined, 'Imágenes', ImagenesScreen(creador: c)),
            if (GpuSettings.instance.supported)
              _detalle(context, Icons.memory, 'Aceleración por GPU', const _GpuSection()),
            if (LocalApiServer.instance.supported)
              _detalle(context, Icons.dns_outlined, 'Servidor local', const _ApiSection()),
            if (enlaceHabilitado)
              _detalle(context, Icons.devices_rounded, 'Otro equipo', const EnlaceSection()),
            _detalle(context, Icons.wifi, 'Internet', const _InternetSection()),
            const _LegalSection(),
            const SizedBox(height: 22),

            Center(child: Text('Intelligence v$kAppVersion', style: TextStyle(color: AppColors.muted))),
            Center(child: MarcaAutor(color: AppColors.muted)),
          ],
        ),
        )),
      ),
    );
  }

  Widget _fila(BuildContext context, IconData icon, String title, Widget page) =>
    Column(children: [
      ListTile(contentPadding: const EdgeInsets.symmetric(horizontal: 6),
        leading: Icon(icon), title: Text(title),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => Navigator.push(context, MaterialPageRoute<void>(builder: (_) => page))),
      Divider(height: 1, color: AppColors.line),
    ]);

  Widget _detalle(BuildContext context, IconData icon, String title, Widget child) =>
    _fila(context, icon, title, Scaffold(
      appBar: AppBar(),
      body: Align(alignment: Alignment.topCenter, child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680),
        child: ListView(padding: const EdgeInsets.symmetric(horizontal: 20), children: [
          Entrada(child: Text(title, style: const TextStyle(fontSize: 28,
            fontWeight: FontWeight.w700, letterSpacing: -.8))),
          const SizedBox(height: 20),
          Entrada(child: child),
          const SizedBox(height: 24),
        ]))),
    ));
}

/// Servidor local compatible con OpenAI: para usar el modelo de Vierordt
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
        Text(etiqueta, style: const TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.only(left: 12),
          decoration: BoxDecoration(color: AppColors.surface, borderRadius: BorderRadius.circular(10),
            border: Border.all(color: AppColors.line)),
          child: Row(children: [
            Expanded(child: SelectableText(etiqueta == 'Token' ? '••••••••••••' : valor,
              style: const TextStyle(fontFamily: 'JetBrainsMono', fontSize: 13))),
            IconButton(tooltip: 'Copiar', icon: const Icon(Icons.copy_rounded, size: 18),
              onPressed: () => _copiar(valor, etiqueta)),
          ]),
        ),
      ]));
    return SizedBox(
      width: double.infinity,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: _api.running,
            onChanged: _ocupado ? null : _cambiar,
            title: const Text('API compatible con OpenAI',
                style: TextStyle(fontSize: 14)),
            subtitle: const Text(
              'Usa el modelo cargado desde VS Code (Continue, Cline…) u otras '
              'herramientas de ESTE equipo. Solo escucha en 127.0.0.1 y pide '
              'el token.',
              style: TextStyle(fontSize: 12),
            ),
          ),
          if (_api.ultimoError != null)
            Padding(
              padding: const EdgeInsets.only(left: 16),
              child: Text(_api.ultimoError!,
                  style:
                      TextStyle(color: AppColors.danger, fontSize: 12)),
            ),
          if (_api.running)
            Padding(
              padding: const EdgeInsets.only(left: 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  fila('URL base', _api.baseUrl),
                  fila('Token', _api.token),
                  fila('Modelo', 'vierordt'),
                  const SizedBox(height: 14),
                  TextButton(
                    onPressed: () async {
                      await _api.regenerarToken();
                      if (mounted) setState(() {});
                    },
                    child: const Text('Cambiar token'),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Aviso legal, licencias de terceros y (solo web) diagnóstico del navegador.
class _LegalSection extends StatelessWidget {
  const _LegalSection();

  @override
  Widget build(BuildContext context) {
    Widget fila(
            IconData icono, String titulo, String sub, VoidCallback onTap) =>
      Column(children: [
        ListTile(contentPadding: const EdgeInsets.symmetric(horizontal: 6),
          leading: Icon(icono), title: Text(titulo),
          trailing: Tooltip(message: sub, child: const Icon(Icons.chevron_right)),
          onTap: onTap),
        Divider(height: 1, color: AppColors.line),
      ]);
    return Container(
      decoration: BoxDecoration(
          color: AppColors.bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          fila(Icons.psychology_outlined, 'Memoria',
              'Lo que Intelligence recuerda en todas las conversaciones', () {
            Navigator.push(context,
                MaterialPageRoute(builder: (_) => const MemoriaScreen()));
          }),
          fila(Icons.gavel_outlined, 'Aviso legal y licencia',
              'Software propietario · © 2026 Santiago Polo Ballesteros', () {
            Navigator.push(context,
                MaterialPageRoute(builder: (_) => const AvisoLegalScreen()));
          }),
          fila(Icons.description_outlined, 'Licencias de terceros',
              'llama.cpp, wllama, pdf.js, tesseract.js, Flutter…', () {
            showLicensePage(
              context: context,
              applicationName: 'Intelligence',
              applicationVersion: 'v$kAppVersion',
              applicationLegalese:
                  '© 2026 Santiago Polo Ballesteros. Todos los derechos reservados.',
            );
          }),
          if (diagnosticoDisponible)
            fila(Icons.troubleshoot_outlined, 'Diagnóstico del navegador',
                'Espacio, modelos guardados y últimos errores', () {
              Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (_) => const DiagnosticoNavegadorScreen()));
            }),
        ],
      ),
    );
  }
}

class _Apariencia extends StatelessWidget {
  const _Apariencia();

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: TemaApp.instance,
        builder: (_, __) => SizedBox(
          width: double.infinity,
          child: SegmentedButton<ThemeMode>(
            style: SegmentedButton.styleFrom(
              selectedBackgroundColor: AppColors.orange,
              selectedForegroundColor: AppColors.black,
          backgroundColor: AppColors.surface,
          side: BorderSide.none,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
            ),
            segments: const [
              ButtonSegment(
                  value: ThemeMode.system,
                  icon: Icon(Icons.brightness_auto_outlined),
                  label: Text('Sistema')),
              ButtonSegment(
                  value: ThemeMode.light,
                  icon: Icon(Icons.light_mode_outlined),
                  label: Text('Claro')),
              ButtonSegment(
                  value: ThemeMode.dark,
                  icon: Icon(Icons.dark_mode_outlined),
                  label: Text('Oscuro')),
            ],
            showSelectedIcon: false,
            selected: {TemaApp.instance.modo},
            onSelectionChanged: (s) => TemaApp.instance.cambiar(s.first),
          ),
        ),
      );
}



/// «Usar GPU (experimental)». Se aplica al reiniciar la app (ver GpuSettings).
class _InternetSection extends StatelessWidget {
  const _InternetSection();

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: BusquedaInternet.instance,
        builder: (context, _) => Material(
        color: AppColors.bg,
        child: SwitchListTile(
          contentPadding: EdgeInsets.zero,
          secondary: const Icon(Icons.wifi),
            title: Text('Buscar en internet',
                style: TextStyle(color: AppColors.text)),
            subtitle: Text(
                'Apruebas cada búsqueda antes de que salga. Solo se envía ese texto.',
                style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
            value: BusquedaInternet.instance.activo,
            onChanged: BusquedaInternet.instance.cambiar,
          ),
        ),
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
              'ha desactivado. Intelligence usa el procesador.';
        } else if (gpu.activeThisRun && gpu.devices.isNotEmpty) {
          estado = ['${gpu.enProcesador ? 'Detectada' : 'En uso'}: ${gpu.devices}.', if (gpu.reparto case final r?) '$r.'].join(' ');
        } else if (gpu.activeThisRun) {
          estado = 'No se detectó ninguna GPU compatible (Vulkan). Intelligence '
              'usa el procesador.';
        } else if (gpu.enabled) {
          estado = 'Se aplicará al reiniciar la app.';
        } else {
          estado = 'Intelligence usa el procesador.';
        }
        final pendiente = gpu.enabled != gpu.activeThisRun;
        return Container(
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(border: Border.symmetric(horizontal: BorderSide(color: AppColors.line))),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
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
                'Con una tarjeta gráfica compatible con Vulkan las respuestas '
                'pueden ser varias veces más rápidas. Aún no se ha probado en '
                'muchos equipos: si la app se cierra, se desactiva sola.'
                '${pendiente ? ' Cierra y vuelve a abrir Intelligence para aplicar el cambio.' : ''}',
                style: TextStyle(
                    color: AppColors.textMuted, fontSize: 12, height: 1.5),
              ),
            ],
          ),
        );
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
              if (nombre != null) Text(nombre, style: const TextStyle(fontWeight: FontWeight.w600)),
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
            Flexible(child: Text(texto, style: const TextStyle(fontWeight: FontWeight.w700))),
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
