// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
//
// lib/services/code/guardado.dart

import 'repository.dart';

/// Pasa la copia al proyecto. Si otro programa ha cambiado archivos, se traen
/// antes, y con [comprobado] se repiten las pruebas: lo que se probó era otra
/// cosa. Devuelve los archivos que habían cambiado fuera.
Future<List<String>> guardarCopia(LocalRepo repo, {required bool comprobado}) async {
  final ajenos = await repo.sincronizar();
  if (ajenos.isNotEmpty && comprobado && !(await repo.test()).passed) {
    throw StateError('Han cambiado en el proyecto ${ajenos.join(', ')} y con esos cambios las '
        'pruebas ya no pasan. Revísalo y vuelve a guardar.');
  }
  await repo.save(sinPruebas: !comprobado);
  return ajenos;
}
