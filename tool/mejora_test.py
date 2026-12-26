"""python3 -m unittest discover -s tool -p '*_test.py'"""
from pathlib import Path
import sys
import tempfile
import unittest

sys.path.insert(0, str(Path(__file__).parent))
import mejora


def fila(tarea, resuelta=False, verificado=False, segundos=10):
    return dict(modelo='m', tarea=tarea, resuelta=resuelta, verificado=verificado, segundos=segundos,
                falso_ok=verificado and not resuelta)


def parche(ruta):
    if (mejora.RAIZ / ruta).exists():
        return f'diff --git a/{ruta} b/{ruta}\nold mode 100644\nnew mode 100755\n'
    return f'diff --git a/{ruta} b/{ruta}\nnew file mode 100644\n--- /dev/null\n+++ b/{ruta}\n@@ -0,0 +1 @@\n+x\n'


class Mejora(unittest.TestCase):
    def test_solo_el_trabajo_del_agente(self):
        with tempfile.NamedTemporaryFile('w', suffix='.patch') as f:
            for ruta in ('lib/services/code/tarea_code.dart', 'test/tarea_code_test.dart', 'tool/banco_code.py',
                         'lib/services/code/aislamiento.dart', 'lib/services/code/tarea_code.dart.dart'):
                f.write(parche(ruta))
            f.flush()
            self.assertEqual(mejora.no_permitidos(f.name), [
                'lib/services/code/aislamiento.dart', 'lib/services/code/tarea_code.dart.dart',
                'test/tarea_code_test.dart', 'tool/banco_code.py'])

    def test_un_cambio_de_nombre_tambien_cuenta(self):
        de, a = 'lib/services/code/aislamiento.dart', 'lib/services/code/nuevo.dart'
        with tempfile.NamedTemporaryFile('w', suffix='.patch') as f:
            f.write(f'diff --git a/{de} b/{a}\nsimilarity index 100%\nrename from {de}\nrename to {a}\n')
            f.flush()
            self.assertEqual(mejora.no_permitidos(f.name), [de, a])

    def test_un_falso_descarta_aunque_resuelva_mas(self):
        base = [fila(t) for t in 'abcd']
        nuevo = [fila(t, True, True) for t in 'abc'] + [fila('d', False, True)]
        self.assertIn('falso', mejora.veredicto(mejora.compara(base, nuevo), False))

    def test_pasar_de_duda_a_verificado_es_mejorar(self):
        c = mejora.compara([fila('a', True), fila('b')], [fila('a', True, True), fila('b')])
        self.assertEqual((c['mejor'], c['peor'], c['azar']), ([('m', 'a')], [], 0.5))
        self.assertIsNone(mejora.veredicto(c, False))

    def test_igual_no_basta_en_el_ajuste_y_si_en_el_examen(self):
        c = mejora.compara([fila('a', True)], [fila('a', True)])
        self.assertIsNotNone(mejora.veredicto(c, False))
        self.assertIsNone(mejora.veredicto(c, True))

    def test_mas_lento(self):
        c = mejora.compara([fila('a')], [fila('a', True, segundos=13)])
        self.assertIn('tarda', mejora.veredicto(c, False))

    def test_no_compara_encargos_distintos(self):
        with self.assertRaises(ValueError):
            mejora.compara([fila('a')], [fila('b')])

    def test_no_repite_lo_medido(self):
        veces = []

        def evalua(cli, modelo, tarea, segundos, registro):
            veces.append(tarea)
            return fila(tarea)
        with tempfile.TemporaryDirectory() as d:
            for _ in range(2):
                r = mejora.mide(Path(d), Path(d) / 'cli', ['m'], ['a', 'b'], 60, evalua)
        self.assertEqual((veces, len(r)), (['a', 'b'], 2))


if __name__ == '__main__':
    unittest.main()
