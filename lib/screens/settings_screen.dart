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
import '../app_version.dart';
import 'model_management_screen.dart';
import 'mis_modelos_screen.dart';
import '../services/enlace/enlace.dart';
import 'enlace_section.dart';
import '../services/internet/busqueda_internet.dart';
import '../services/gpu/gpu_settings.dart';
import '../services/tema_app.dart';
import '../services/server/local_api_server.dart';
import '../services/diagnostico/diagnostico_navegador.dart';
import 'aviso_legal_screen.dart';
import 'memoria_screen.dart';
import 'diagnostico_navegador_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: const Row(children: [
          LogoIntelligence(size: 31),
          SizedBox(width: 10),
          Flexible(child: Text('Ajustes')),
        ]),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Center(child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 760),
          child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const _SectionHeader(label: 'APARIENCIA'),
            const _Apariencia(),
            const SizedBox(height: 20),
            const _SectionHeader(label: 'MOTOR IA ACTIVO'),
            // Usamos ListenableBuilder para reconstruir solo este widget
            // cuando cambie `nativeModelAvailable` en AppState.
            ListenableBuilder(
              listenable: context.watch<AppState>(),
              builder: (context, child) =>
                  _buildEngineStatus(context.read<AppState>()),
            ),
            const SizedBox(height: 20),

            _buildNativeSection(context),
            Entrada(child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.memory_outlined),
              title: const Text('Mis modelos'),
              subtitle: const Text('Importar GGUF y ajustar el motor'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                  builder: (_) => const MisModelosScreen())),
            )),
            const SizedBox(height: 20),

            if (GpuSettings.instance.supported) ...[
              const _SectionHeader(label: 'ACELERACIÓN POR GPU'),
              const _GpuSection(),
              const SizedBox(height: 20),
            ],

            if (LocalApiServer.instance.supported) ...[
              const _SectionHeader(label: 'SERVIDOR LOCAL (PROGRAMACIÓN)'),
              const _ApiSection(),
              const SizedBox(height: 20),
            ],

            if (enlaceHabilitado) ...[
              const _SectionHeader(label: 'OTRO EQUIPO'),
              const EnlaceSection(),
              const SizedBox(height: 20),
            ],

            const _SectionHeader(label: 'INTERNET'),
            const _InternetSection(),
            const SizedBox(height: 20),

            const _SectionHeader(label: 'MEMORIA, LEGAL Y SOPORTE'),
            const _LegalSection(),
            const SizedBox(height: 16),
            MarcaAutor(color: AppColors.muted),
          ],
        ),
        )),
      ),
    );
  }

  Widget _buildEngineStatus(AppState state) {
    String label;
    Color color;
    IconData icon;

    if (state.nativeModelAvailable) {
      label = 'Motor IA Local (GGUF) — Offline 100%';
      color = AppColors.success;
      icon = Icons.memory_rounded;
    } else {
      label = 'Modo Offline Básico (sin motor IA)';
      color = AppColors.danger;
      icon = Icons.key_off_rounded;
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: color, size: 20),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Motor activo',
                    style: TextStyle(
                        color: color,
                        fontSize: 11,
                        fontWeight: FontWeight.w600)),
                Text(label,
                    style:
                        TextStyle(color: AppColors.text, fontSize: 13)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNativeSection(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Text(
            'Elige el modelo de IA del catálogo según la memoria de tu equipo, '
            'activa la búsqueda por significado en tus documentos o libera '
            'espacio.',
            style: TextStyle(
                color: AppColors.textMuted, fontSize: 12, height: 1.5),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              icon: const Icon(Icons.data_object_rounded),
              label: const Text('Gestionar Modelos de IA'),
              onPressed: () {
                Navigator.of(context).push(MaterialPageRoute(
                  builder: (context) => const ModelManagementScreen(),
                ));
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.orange,
                foregroundColor: AppColors.onOrange,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ),
        ],
      ),
    );
  }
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
          padding: const EdgeInsets.only(top: 6),
          child: Row(
            children: [
              SizedBox(
                width: 90,
                child: Text(etiqueta,
                    style: TextStyle(
                        color: AppColors.textMuted, fontSize: 12)),
              ),
              Expanded(
                child: SelectableText(etiqueta == 'Token' ? '••••••••••••' : valor,
                    style: const TextStyle(
                        fontFamily: 'JetBrainsMono', fontSize: 12)),
              ),
              IconButton(
                tooltip: 'Copiar',
                iconSize: 16,
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.copy_rounded),
                onPressed: () => _copiar(valor, etiqueta),
              ),
            ],
          ),
        );
    return Container(
      padding: const EdgeInsets.fromLTRB(4, 4, 12, 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SwitchListTile(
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
        ListTile(
          leading: Icon(icono, color: AppColors.text),
          title: Text(titulo,
              style: TextStyle(color: AppColors.text, fontSize: 14)),
          subtitle: Text(sub,
              style: TextStyle(color: AppColors.textMuted, fontSize: 12)),
          trailing: Icon(Icons.chevron_right, color: AppColors.textMuted),
          onTap: onTap,
        );
    return Container(
      decoration: BoxDecoration(
        color: AppColors.surface,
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
              side: BorderSide(color: AppColors.lineStrong),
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

class _SectionHeader extends StatelessWidget {
  final String label;
  const _SectionHeader({required this.label});
  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(label,
          style: TextStyle(
              color: AppColors.textMuted,
              fontSize: 12,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.65)),
    );
  }
}

/// «Usar GPU (experimental)». Se aplica al reiniciar la app (ver GpuSettings).
class _InternetSection extends StatelessWidget {
  const _InternetSection();

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        listenable: BusquedaInternet.instance,
        builder: (context, _) => Material(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(12),
          child: SwitchListTile(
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
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(12),
          ),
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
