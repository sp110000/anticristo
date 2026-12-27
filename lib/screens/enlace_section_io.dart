// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/screens/enlace_section_io.dart
//
// Compartir el modelo de este PC, y usar desde aquí el de otro equipo.

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../services/enlace/cliente_enlace.dart';
import '../services/enlace/enlace.dart';
import '../services/enlace/enlace_app.dart';
import '../services/model_manager.dart';
import '../app_colors.dart';

class EnlaceSection extends StatefulWidget {
  const EnlaceSection({super.key});
  @override
  State<EnlaceSection> createState() => _EnlaceSectionState();
}

class _EnlaceSectionState extends State<EnlaceSection> {
  final _app = EnlaceApp.instance;
  var _destinos = <DestinoRemoto>[], _direcciones = <String>[];
  String? _codigo, _aviso;
  var _ocupado = false;
  Timer? _actualizar;
  String _estado = '';

  @override
  void dispose() {
    _actualizar?.cancel();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _hacer(() async {});
    _actualizar = Timer.periodic(const Duration(seconds: 2), (_) {
      final s = _app.servidor;
      if (!mounted || s == null || s.puerto == null) return;
      final nuevo = [s.emparejador.abierto,
        for (final e in s.equipos.todos) '${e.id}:${s.autorizado(e.id)}'].join(',');
      if (nuevo != _estado) setState(() => _estado = nuevo);
    });
  }

  /// Hace [f], y enseña lo que haya fallado sin tecnicismos.
  Future<void> _hacer(Future<void> Function() f, {String? bien}) async {
    setState(() => _ocupado = true);
    String? aviso = bien;
    try {
      await f();
    } on SocketException {
      aviso = 'No se pudo abrir la conexión: otro programa usa el puerto.';
    } on StateError catch (e) {
      aviso = e.message;
    } on FormatException catch (e) {
      aviso = e.message;
    } catch (e) {
      aviso = '$e';
    }
    final d = await EnlaceApp.destinos();
    final a = _app.servidor?.puerto == null ? <String>[] : await _app.direcciones();
    if (!mounted) return;
    setState(() {
      _ocupado = false;
      _aviso = aviso;
      _destinos = d;
      _direcciones = a;
    });
  }

  /// Pide dos datos y los devuelve, o `null` si se cancela.
  Future<(String, String)?> _pedir(String titulo, String a, String b, {bool oculto = false}) async {
    final ca = TextEditingController(), cb = TextEditingController();
    final si = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(titulo),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(controller: ca, autocorrect: false, decoration: InputDecoration(labelText: a)),
          TextField(controller: cb, autocorrect: false, enableSuggestions: false, obscureText: oculto,
              decoration: InputDecoration(labelText: b)),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancelar')),
          TextButton(onPressed: () => Navigator.pop(c, true), child: const Text('Conectar')),
        ],
      ),
    );
    return si == true ? (ca.text.trim(), cb.text.trim()) : null;
  }

  Future<void> _conPc({bool soloPruebas = false}) async {
    final r = await _pedir('Conectar con mi PC', 'Dirección (la enseña el PC)', 'Código');
    if (r == null) return;
    await _hacer(() async {
      final d = await ClienteEnlace.emparejar(direccion: r.$1, codigo: r.$2,
          nombre: Platform.isAndroid ? 'Teléfono Android' : Platform.isIOS ? 'iPhone' : 'Ordenador');
      await EnlaceApp.guardar(d);
      if (!soloPruebas) await ModelManager.instance.usarRemoto(d);
    }, bien: soloPruebas ? 'PC vinculado. Tu modelo sigue igual.' : 'Conectado. Ahora responde el PC.');
  }

  Future<void> _conServidor() async {
    final r = await _pedir('Servidor propio', 'Dirección (https://…)', 'Clave', oculto: true);
    if (r == null) return;
    await _hacer(() async {
      final u = Uri.parse(r.$1);
      final d = DestinoRemoto(nombre: u.host, url: u, token: r.$2);
      await ModelManager.instance.usarRemoto(d);
      await EnlaceApp.guardar(d);
    }, bien: 'Conectado. Ahora responde tu servidor.');
  }

  @override
  Widget build(BuildContext context) {
    final s = _app.servidor;
    final abierto = s?.puerto != null;
    void Function()? si(void Function() f) => _ocupado ? null : f;
    return SizedBox(
      width: double.infinity,
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Container(
          width: double.infinity, margin: const EdgeInsets.all(8),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: AppColors.fondoAviso, borderRadius: BorderRadius.circular(10)),
          child: Text('En pruebas. Lo que escribas viaja cifrado al equipo que elijas.',
            style: TextStyle(color: AppColors.warning, fontWeight: FontWeight.w600)),
        ),
        if (_app.puedeCompartir)
          SwitchListTile(
            value: abierto,
            onChanged: _ocupado ? null : (v) => _hacer(() async {
              _codigo = null;
              await (v ? _app.compartir() : _app.dejarDeCompartir());
            }),
            title: const Text('Compartir el modelo de este PC', style: TextStyle(fontSize: 14)),
            subtitle: Text('Con tus teléfonos, en tu wifi. Se apaga al cerrar la app.', style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
          ),
        if (abierto)
          Padding(
            padding: const EdgeInsets.only(left: 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SelectableText('Dirección: ${_direcciones.isEmpty ? 'sin red' : _direcciones.join(' o ')}'),
              if (_codigo != null && s!.emparejador.abierto)
                SelectableText('Código: $_codigo (sirve una vez, cinco minutos)'),
              TextButton(
                onPressed: si(() => setState(() => _codigo = s!.emparejador.abrir())),
                child: const Text('Emparejar un teléfono'),
              ),
              for (final e in s!.equipos.todos) ...[
                Row(children: [
                  Expanded(child: Text('${e.nombre} · ${e.id.substring(0, 6)}')),
                  TextButton(onPressed: si(() => _hacer(() => s.retirar(e.id))), child: const Text('Quitar')),
                ]),
                if (s.admitePruebas)
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Autorizar una prueba de Code'),
                    subtitle: const Text('QuickJS · un uso · caduca en 5 minutos'),
                    value: s.autorizado(e.id),
                    onChanged: _ocupado ? null :
                        (v) => setState(() => s.permitirPrueba(e.id, v)),
                  )
                else
                  const Text('QuickJS no está disponible en este PC.'),
              ],
            ]),
          ),
        for (final d in _destinos)
          ListTile(
            title: Text(d.nombre, style: const TextStyle(fontSize: 14)),
            subtitle: Text([d.url.authority, if (d.dispositivo != null) 'ID ${d.dispositivo}'].join(' · '), style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
            onTap: si(() => _hacer(() => ModelManager.instance.usarRemoto(d), bien: 'Ahora responde ${d.nombre}.')),
            trailing: IconButton(
              tooltip: 'Olvidar',
              icon: const Icon(Icons.close_rounded, size: 18),
              onPressed: si(() => _hacer(() => EnlaceApp.olvidar(d))),
            ),
          ),
        Divider(height: 1, color: AppColors.line),
        ListTile(leading: const Icon(Icons.devices), title: const Text('Conectar con mi PC'),
          trailing: const Icon(Icons.chevron_right), onTap: si(() => _conPc())),
        ListTile(leading: const Icon(Icons.terminal),
          title: const Text('Vincular solo para pruebas de Code'),
          subtitle: const Text('Mantener el modelo actual'),
          trailing: const Icon(Icons.chevron_right), onTap: si(() => _conPc(soloPruebas: true))),
        Divider(height: 1, color: AppColors.line),
        ListTile(leading: const Icon(Icons.add), title: const Text('Añadir servidor propio'),
          trailing: const Icon(Icons.chevron_right), onTap: si(_conServidor)),
        if (_ocupado) const LinearProgressIndicator(),
        if (_aviso != null)
          Padding(padding: const EdgeInsets.only(left: 16), child: Text(_aviso!, style: const TextStyle(fontSize: 12))),
      ]),
    );
  }
}
