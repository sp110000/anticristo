// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/screens/diagnostico_navegador_screen.dart
//
// «Diagnóstico del navegador» (solo web): espacio que concede el navegador,
// almacenamiento persistente, ficheros reales en OPFS y últimos errores de
// descarga/carga. Para investigar fallos propios de un navegador (p. ej.
// Firefox Android: «el navegador no guardó el modelo») con una captura, sin
// conectar el dispositivo. Nada sale del dispositivo: «Copiar» solo va al
// portapapeles.

import 'dart:convert';

import 'package:flutter/material.dart';

import '../widgets/movimiento.dart';
import 'package:flutter/services.dart';

import '../app_colors.dart';
import '../app_version.dart';
import '../services/diagnostico/diagnostico_navegador.dart' as diag;

class DiagnosticoNavegadorScreen extends StatefulWidget {
  const DiagnosticoNavegadorScreen({super.key});

  @override
  State<DiagnosticoNavegadorScreen> createState() =>
      _DiagnosticoNavegadorScreenState();
}

class _DiagnosticoNavegadorScreenState
    extends State<DiagnosticoNavegadorScreen> {
  Map<String, dynamic>? _d;
  Map<String, dynamic>? _prueba;
  String? _error;
  bool _probando = false;

  @override
  void initState() {
    super.initState();
    _leer();
  }

  Future<void> _leer() async {
    try {
      final d = await diag.leerDiagnostico();
      if (mounted) setState(() => _d = d);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  Future<void> _probar(int mb) async {
    setState(() {
      _probando = true;
      _prueba = null;
    });
    try {
      final r = await diag.probarEscritura(mb);
      if (mounted) setState(() => _prueba = r);
    } catch (e) {
      if (mounted) setState(() => _prueba = {'error': '$e'});
    }
    if (mounted) setState(() => _probando = false);
    await _leer();
  }

  static String _mb(Object? bytes) {
    if (bytes is! num) return '—';
    if (bytes < 0) return 'ilegible';
    return '${(bytes / 1048576).toStringAsFixed(bytes < 10485760 ? 1 : 0)} MB';
  }

  static String _siNo(Object? v) =>
      v == null ? 'desconocido' : (v == true ? 'sí' : 'no');

  @override
  Widget build(BuildContext context) {
    final d = _d;
    return Scaffold(
      backgroundColor: AppColors.bg,
      appBar: AppBar(
        title: const Entrada(child: Text('Intelligence')),
        actions: [
          if (d == null) IconButton(onPressed: _leer, icon: const Icon(Icons.refresh)),

          IconButton(
            tooltip: 'Copiar',
            icon: const Icon(Icons.copy_outlined),
            onPressed: d == null
                ? null
                : () {
                    Clipboard.setData(ClipboardData(
                        text: const JsonEncoder.withIndent('  ').convert({
                      'version': kAppVersion,
                      ...d,
                      'prueba': _prueba
                    })));
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                        content: Text('Diagnóstico copiado al portapapeles')));
                  },
          ),
        ],
      ),
      body: _error != null
          ? Padding(
              padding: const EdgeInsets.all(16),
              child: Text('No se pudo leer el diagnóstico: $_error'))
          : d == null
              ? const Center(child: CircularProgressIndicator())
          : Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 720), child: ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                const Text('Diagnóstico del navegador', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
                const SizedBox(height: 12),
                Text(
                      'Haz una captura de esta pantalla (o pulsa Copiar) y '
                      'envíala para investigar un fallo. No se envía nada '
                      'automáticamente.',
                      style: TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 12,
                          height: 1.5),
                    ),
                    const SizedBox(height: 16),
                    _bloque('ESPACIO', [
                      ('Cuota del sitio', _mb(d['cuota'])),
                      ('Usado', _mb(d['usado'])),
                      (
                        'Libre',
                        (d['cuota'] is num && d['usado'] is num)
                            ? _mb((d['cuota'] as num) - (d['usado'] as num))
                            : '—'
                      ),
                      ('Almacenamiento persistente', _siNo(d['persistente'])),
                    ]),
                    _bloque('NAVEGADOR', [
                      ('Versión de Intelligence', kAppVersion),
                      ('Núcleos', '${d['nucleos'] ?? '—'}'),
                      (
                        'Memoria (aprox.)',
                        d['memoriaGB'] == null ? '—' : '${d['memoriaGB']} GB'
                      ),
                      ('Multihilo (aislado)', _siNo(d['aislado'])),
                      (
                        'Service worker',
                        d['serviceWorker'] == null ? 'no' : 'sí'
                      ),
                    ]),
                    _texto('${d['navegador'] ?? ''}'),
                    _ficheros(d),
                    const SizedBox(height: 16),
                    FilledButton.icon(onPressed: _leer, icon: const Icon(Icons.refresh), label: const Text('Actualizar')),
                    _bloquePrueba(),
                    _errores(d),
                  ],
              ))),
    );
  }

  Widget _cabecera(String t) => Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 6),
        child: Text(t,
            style: TextStyle(
        color: AppColors.text, fontSize: 17, fontWeight: FontWeight.w700)),
      );

  Widget _caja(List<Widget> hijos) => Container(
        width: double.infinity,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
        color: AppColors.surface, border: Border.all(color: AppColors.line),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
            crossAxisAlignment: CrossAxisAlignment.start, children: hijos),
      );

  Widget _fila(String a, String b) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
                child: Text(a,
                    style:
                        TextStyle(color: AppColors.text, fontSize: 13))),
            const SizedBox(width: 8),
            Flexible(
              child: Text(b,
                  textAlign: TextAlign.right,
                  style: TextStyle(
                      color: AppColors.text,
                      fontSize: 13,
                      fontWeight: FontWeight.w600)),
            ),
          ],
        ),
      );

  Widget _texto(String t) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: SelectableText(t,
            style: TextStyle(color: AppColors.textMuted, fontSize: 11)),
      );

  Widget _bloque(String titulo, List<(String, String)> filas) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _cabecera(titulo),
          _caja([for (final (a, b) in filas) _fila(a, b)]),
        ],
      );

  Widget _ficheros(Map<String, dynamic> d) {
    final lista = (d['opfs'] as List?)?.cast<Map>() ?? const [];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _cabecera('FICHEROS GUARDADOS (OPFS)'),
        _caja([
          if (d['errorOpfs'] != null)
            _texto('No se pudo leer OPFS: ${d['errorOpfs']}')
          else if (lista.isEmpty)
            _texto('Ninguno: el navegador no tiene ningún modelo guardado.')
          else
            for (final f in lista) _fichero(f),
        ]),
      ],
    );
  }

  /// Un fichero de OPFS. Si wllama dejó sus metadatos, muestra el modelo de
  /// origen y avisa si el tamaño guardado no coincide con el anunciado.
  Widget _fichero(Map f) {
    final nombre = '${f['origen'] ?? '${f['ruta']}'.split('/').last}';
    final esperado = f['esperado'];
    final incompleto = esperado is num &&
        esperado > 0 &&
        (f['bytes'] is num) &&
        (f['bytes'] as num) < esperado;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _fila(nombre, _mb(f['bytes'])),
        if (incompleto)
          Text('⚠ Incompleto: debería tener ${_mb(esperado)}',
              style: TextStyle(color: AppColors.danger, fontSize: 12)),
      ],
    );
  }

  Widget _bloquePrueba() {
    final p = _prueba;
    String? resumen;
    if (p != null) {
      if (p['error'] != null) {
        resumen = 'FALLÓ tras escribir ${_mb(p['escritos'])}: ${p['error']}';
      } else if (p['leidos'] != p['pedidos']) {
        resumen = 'INCOMPLETA: se pidieron ${_mb(p['pedidos'])} y el '
            'navegador guardó ${_mb(p['leidos'])}.';
      } else {
        resumen = 'Correcta: ${_mb(p['leidos'])} en '
            '${((p['ms'] as num) / 1000).toStringAsFixed(1)} s. '
            '(El fichero de prueba ya se borró.)';
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _cabecera('PRUEBA DE ESCRITURA'),
        _caja([
          Text(
            'Escribe un fichero de prueba, comprueba que el navegador lo '
            'guarda entero y lo borra. 2 GB equivale a un modelo de 3B.',
            style: TextStyle(color: AppColors.textMuted, fontSize: 12),
          ),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final mb in const [256, 2048])
              FilledButton(
                onPressed: _probando ? null : () => _probar(mb),
                child: Text(
                    mb >= 1024 ? 'Probar ${mb ~/ 1024} GB' : 'Probar $mb MB'),
              ),
          ]),
          if (_probando) ...[
            const SizedBox(height: 8),
            const LinearProgressIndicator(),
          ],
          if (resumen != null) _texto(resumen),
        ]),
      ],
    );
  }

  Widget _errores(Map<String, dynamic> d) {
    final lista = (d['errores'] as List?)?.cast<Map>() ?? const [];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _cabecera('ÚLTIMOS ERRORES'),
        _caja([
          if (lista.isEmpty)
            _texto('Ninguno anotado.')
          else ...[
            for (final e in lista)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: SelectableText(
                  '${e['cuando']}\n${e['contexto']}\n'
                  '${e['tipo'] ?? 'Error'}: ${e['error']}',
                  style: TextStyle(
                      color: AppColors.text, fontSize: 12, height: 1.4),
                ),
              ),
            TextButton(
              onPressed: () {
                diag.borrarErroresAnotados();
                _leer();
              },
              child: const Text('Borrar errores'),
            ),
          ],
        ]),
      ],
    );
  }
}
