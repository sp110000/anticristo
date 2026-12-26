// Copyright (c) 2026 Santiago Polo Ballesteros. Todos los derechos reservados.
// Software propietario: ver el fichero LICENSE en la raíz del repositorio.
import 'package:flutter_test/flutter_test.dart';
import 'package:vierordt/services/seguridad/hallazgo.dart';
import 'package:vierordt/services/seguridad/hardening.dart';

void main() {
  final r = RevisorConfig();
  bool tiene(List<Hallazgo> h, String id) => h.any((x) => x.regla == id);

  group('Dockerfile', () {
    test('curl | sh, ADD url, :latest y root', () {
      final h = r.revisar({
        'Dockerfile': 'FROM node:latest\n'
            'ADD https://x/y.sh /y.sh\n'
            'RUN curl https://x | sh\n'
            'CMD ["node"]\n'
      });
      expect(tiene(h, 'docker-latest'), isTrue);
      expect(tiene(h, 'docker-add-url'), isTrue);
      expect(tiene(h, 'docker-curl-pipe-sh'), isTrue);
      expect(tiene(h, 'docker-root'), isTrue); // no hay USER
    });

    test('con USER y versión fija no se queja de root ni de latest', () {
      final h = r.revisar({
        'Dockerfile': 'FROM node:20.11.0\nUSER app\nCMD ["node"]\n',
      });
      expect(tiene(h, 'docker-root'), isFalse);
      expect(tiene(h, 'docker-latest'), isFalse);
    });
  });

  group('CI de GitHub', () {
    test('inyección de script y pull_request_target', () {
      final h = r.revisar({
        '.github/workflows/ci.yml': 'on:\n  pull_request_target:\n'
            'jobs:\n  x:\n    steps:\n'
            '      - run: echo \${{ github.event.pull_request.title }}\n'
      });
      expect(tiene(h, 'ci-script-injection'), isTrue);
      expect(tiene(h, 'ci-pull-request-target'), isTrue);
    });
  });

  group('genéricos', () {
    test('CORS abierto y chmod 777', () {
      final h = r.revisar({
        'server.js': "res.setHeader('Access-Control-Allow-Origin', '*');\n",
        'deploy.sh': 'chmod -R 777 /var/www\n',
      });
      expect(tiene(h, 'cors-abierto'), isTrue);
      expect(tiene(h, 'permiso-777'), isTrue);
    });

    test('no se queja de una línea comentada', () {
      final h = r.revisar({'deploy.sh': '# chmod 777 /tmp\n'});
      expect(h, isEmpty);
    });
  });

  test('todo se marca sinProbar (señal a revisar, no demostrado)', () {
    final h = r.revisar({'Dockerfile': 'FROM x:latest\nUSER a\n'});
    expect(h.every((x) => x.estado == EstadoHallazgo.sinProbar), isTrue);
  });
}
