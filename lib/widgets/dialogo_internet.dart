// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/widgets/dialogo_internet.dart
//
// Permiso para UNA búsqueda: enseña el texto exacto que sale y a qué servicios.
import 'package:flutter/material.dart';

import '../app_colors.dart';
import '../services/internet/busqueda_internet.dart';

/// Si el ajuste está apagado, pregunta si se activa. Devuelve si quedó activo.
Future<bool> activarInternet(BuildContext context) async {
  final b = BusquedaInternet.instance;
  if (b.activo) return true;
  final si = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
            title: const Text('Buscar en internet'),
            content: const Text(
                'Está desactivado. Si lo activas, verás y aprobarás cada búsqueda '
                'antes de que salga. La IA seguirá funcionando en tu dispositivo.'),
            actions: [
              TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Ahora no')),
              FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Activar')),
            ],
          ));
  if (si == true) await b.cambiar(true);
  return b.activo;
}

/// Devuelve la búsqueda aprobada y sus resultados, o `null` si se cancela.
Future<(String, List<ResultadoInternet>)?> pedirBusqueda(
        BuildContext context, String texto) =>
    showDialog(context: context, builder: (_) => DialogoInternet(texto: texto));

class DialogoInternet extends StatefulWidget {
  const DialogoInternet({super.key, required this.texto});
  final String texto;

  @override
  State<DialogoInternet> createState() => _DialogoInternetState();
}

class _DialogoInternetState extends State<DialogoInternet> {
  late final _consulta = TextEditingController(
      text: widget.texto.length > BusquedaInternet.maxConsulta
          ? widget.texto.substring(0, BusquedaInternet.maxConsulta)
          : widget.texto);
  final _fuentes = {FuenteInternet.wikipedia, FuenteInternet.articulos};
  bool _buscando = false;
  String? _error;

  @override
  void dispose() {
    _consulta.dispose();
    super.dispose();
  }

  Future<void> _buscar() async {
    final q = _consulta.text.trim();
    if (q.isEmpty || _fuentes.isEmpty || _buscando) return;
    setState(() {
      _buscando = true;
      _error = null;
    });
    String error;
    try {
      final r = await BusquedaInternet.instance.buscar(q, {..._fuentes});
      if (!mounted) return;
      if (r.resultados.isNotEmpty) {
        Navigator.pop(context, (q, r.resultados));
        return;
      }
      error = r.fallos.isEmpty
          ? 'Sin resultados. Prueba con menos palabras.'
          : r.fallos.join('\n');
    } catch (e) {
      error = '$e';
    }
    if (!mounted) return;
    setState(() {
      _buscando = false;
      _error = error;
    });
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        scrollable: true,
        title: const Text('Buscar en internet'),
        content: SizedBox(
          width: 420,
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            TextField(
                controller: _consulta,
                enabled: !_buscando,
                autofocus: true,
                maxLength: BusquedaInternet.maxConsulta,
                minLines: 1,
                maxLines: 4,
                textInputAction: TextInputAction.search,
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _buscar(),
                decoration: const InputDecoration(labelText: 'Texto que se enviará')),
            for (final f in FuenteInternet.values)
              CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: Text(f.nombre),
                  value: _fuentes.contains(f),
                  onChanged: _buscando
                      ? null
                      : (v) => setState(() => v! ? _fuentes.add(f) : _fuentes.remove(f))),
            const SizedBox(height: 8),
            const Text(
                'Solo sale este texto. Los servicios marcados lo reciben junto con tu '
                'dirección de internet; el resto de la conversación no.',
                style: TextStyle(color: AppColors.textMuted, fontSize: 13, height: 1.45)),
            if (_buscando) ...[
              const SizedBox(height: 12),
              const LinearProgressIndicator(),
            ],
            if (_error != null) ...[
              const SizedBox(height: 12),
              Text(_error!, style: const TextStyle(color: AppColors.danger)),
            ],
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancelar')),
          FilledButton(
              onPressed: _buscando || _fuentes.isEmpty || _consulta.text.trim().isEmpty
                  ? null
                  : _buscar,
              child: const Text('Buscar')),
        ],
      );
}
