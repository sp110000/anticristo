// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/screens/cifrado_screen.dart
//
// Cómo se guarda lo hablado en este dispositivo y, si el sistema no da la clave,
// qué se puede hacer.
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../app_state.dart';
import '../services/boveda/boveda.dart';
import '../services/code/almacen_sesion.dart';
import '../services/database_service.dart';
import '../widgets/icono_lili.dart';
import '../widgets/panel.dart';

class CifradoScreen extends StatefulWidget {
  const CifradoScreen({super.key});

  @override
  State<CifradoScreen> createState() => _CifradoScreenState();
}

class _CifradoScreenState extends State<CifradoScreen> {
  bool _ocupado = false;

  Future<void> _haz(Future<void> Function() que) async {
    final app = context.read<AppState>();
    setState(() => _ocupado = true);
    await que();
    await DatabaseService.instance.cifraPendiente();
    await AlmacenSesion.cifraLoQueHaya();
    await app.loadConversations();
    if (mounted) setState(() => _ocupado = false);
  }

  Future<void> _otraClave() async {
    final si = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
              title: const Text('¿Crear otra clave?'),
              content: const Text('Lo que se cifró con la anterior no se podrá leer nunca más. '
                  'Antes prueba a reiniciar el equipo e iniciar sesión como siempre.'),
              actions: [
                TextButton(onPressed: () => Navigator.pop(c), child: const Text('Cancelar')),
                FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Crear otra')),
              ],
            ));
    if (si == true && mounted) await _haz(Boveda.instance.cambiaClave);
  }

  @override
  Widget build(BuildContext context) {
    final b = Boveda.instance;
    final (titulo, texto) = switch (b.guarda) {
      Guarda.sistema when kIsWeb => (
          'Cifradas',
          'La clave la guarda este navegador y no deja copiarla. Quien pueda abrir tu sesión del navegador '
              'sí puede leerlas.'
        ),
      Guarda.sistema => (
          'Cifradas',
          'La clave la guarda el sistema de este equipo. Copiar los archivos de LILI no basta para leerlas.'
        ),
      Guarda.archivo => (
          'Cifradas, con la clave en un archivo',
          'Este equipo no tiene un llavero donde guardar la clave, así que está en un archivo que solo puede '
              'leer tu usuario. Quien copie toda tu carpeta personal podría leerlas.'
        ),
      Guarda.bloqueada => (
          'Sin cifrar por ahora',
          '${b.motivo} Lo que escribas se guarda sin cifrar y se cifrará cuando vuelva la clave. '
              'Lo cifrado antes no se puede leer mientras tanto.'
        ),
      Guarda.ninguna => ('Sin cifrar', 'Las conversaciones se guardan en este dispositivo sin cifrar.'),
    };
    return PaginaPanel(
        titulo: 'Cifrado',
        texto: 'Tus conversaciones, las sesiones de Code y lo que LILI recuerda se guardan cifrados en este dispositivo.',
        children: [
          GrupoPanel(children: [
            ListTile(
                leading: IconoLili(b.cifra ? Icons.shield_outlined : Icons.warning_amber_rounded),
                title: Text(titulo),
                subtitle: Text(texto)),
          ]),
          if (b.bloqueada)
            Wrap(spacing: 10, runSpacing: 10, children: [
              FilledButton(onPressed: _ocupado ? null : () => _haz(b.reintenta), child: const Text('Reintentar')),
              TextButton(onPressed: _ocupado ? null : _otraClave, child: const Text('Crear otra clave')),
            ])
          else
            const TextoPanel('Los documentos que importas para consultarlos no se cifran: el buscador necesita leerlos. '
                'Tampoco lo que tú exportas.'),
        ]);
  }
}
