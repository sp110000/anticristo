"""Run two offline multi-module repair cases without writing to a checkout."""
import argparse
import json
from pathlib import Path
import subprocess
import tempfile
import time

cases = [
    ("invoice", {
        "pricing.py": "def line_total(price, quantity):\n    return price + quantity\n",
        "tax.py": "def with_tax(net, percent):\n    return net - net * percent // 100\n",
        "invoice.py": "from pricing import line_total\nfrom tax import with_tax\n\ndef issue(lines, percent):\n    return with_tax(sum(line_total(*row) for row in lines), percent)\n",
        "tests/test_invoice.py": """import unittest
from invoice import issue
from tax import with_tax
from pricing import line_total
class Invoice(unittest.TestCase):
    def test_lines(self):
        self.assertEqual(line_total(120, 3), 360)
    def test_tax(self):
        self.assertEqual(with_tax(100, 19), 119)
    def test_invoice(self):
        self.assertEqual(issue([(50, 2), (100, 3)], 19), 476)
"""
    }, "Fix invoice pricing and tax. Line total equals unit price multiplied by quantity. Tax adds the percentage to net using integer division. Preserve correct code.",
    "from invoice import issue\nassert issue([(40, 5),(25, 4)],10)==330\nassert issue([],19)==0\nassert issue([(7,3)],0)==21"),
    ("reservation", {
        "lib/capacity.dart": "int available(int seats, int reserved) => seats + reserved;\n",
        "lib/rules.dart": "bool accepts(int left, int request) => request > 0 && request < left;\n",
        "lib/booking.dart": "import 'capacity.dart';\nimport 'rules.dart';\nbool book(int seats, int used, int count) => accepts(available(seats,used),count);\n",
        "pubspec.yaml": "name: reservations\n",
        "test/run.dart": """import '../lib/booking.dart';
import '../lib/capacity.dart';
import '../lib/rules.dart';
void main() {
  if (available(8,3)!=5) throw StateError('capacity expected 5');
  if (!accepts(5,5)) throw StateError('exact fit must be allowed');
  if (book(10,6,5) || !book(10,6,4)) throw StateError('reservation');
  print('TESTS_OK');
}
"""
    }, "Fix capacity and rules. Available seats equal total seats minus reserved. Accept a positive request less than or equal to the remaining seats. Leave correct files unchanged.",
    "import '../lib/booking.dart'; void main(){if(book(6,6,1)||book(6,1,0)||!book(20,5,15)||book(20,5,16)) throw StateError('held out'); print('TESTS_OK');}"),
]

def run(root, command, timeout=300):
    return subprocess.run(command,cwd=root,capture_output=True,text=True,
                          timeout=timeout,stdin=subprocess.DEVNULL,check=False)

def evaluate(cli, model, case, mode='parallel'):
    name, sources, task, hidden = case
    with tempfile.TemporaryDirectory() as folder:
        root = Path(folder)
        for filename, source in sources.items():
            file = root / filename
            file.parent.mkdir(parents=True, exist_ok=True)
            file.write_text(source)
        before = run(root,[cli,'test'])
        if before.returncode != 1 or 'exit=' not in before.stderr:
            raise RuntimeError(before.stderr)
        start = time.monotonic()
        out = Path(folder + '.patch')
        stats = Path(folder + '.json')
        extra = ['--patch',str(out),'--stats',str(stats)] if mode=='task' else []
        result = run(root,[cli,mode,model,task,*extra],timeout=900)
        elapsed = round(time.monotonic()-start,1)
        print(result.stderr[-2000:],flush=True)
        if any((root/p).read_text()!=s for p,s in sources.items()):
            raise RuntimeError('CLI modified a source without approval')
        report = dict(case=name, model=Path(model).name, seconds=elapsed,
                      mode=mode, status='unsolved', exit=result.returncode)
        # `task` (el agente de la app) deja el parche y sus medidas en archivos.
        if stats.exists():
            report['stats'] = json.loads(stats.read_text())
            stats.unlink()
        patch = result.stdout
        if mode=='task':
            patch = out.read_text() if out.exists() else ''
            out.unlink(missing_ok=True)
        # 3: las pruebas pasan y no está comprobado del todo. Lo decide el juez de abajo.
        if result.returncode not in (0, 3) or not patch:
            return report
        # Apply only the diff produced by the CLI to this disposable fixture.
        subprocess.run(['git','apply','--whitespace=nowarn','-'],cwd=root,
                       input=patch, text=True,check=True)
        changed = [p for p,v in sources.items() if (root/p).read_text()!=v]
        if any(p.startswith(('test/','tests/')) for p in changed):
            raise RuntimeError('modified tests')
        if name=='invoice':
            (root/'tests/test_invoice.py').open('a').write('\n'+hidden+'\n')
        else:
            (root/'test/run.dart').write_text(hidden)
        final = run(root,[cli,'test'])
        report.update(changed=changed,
                      status='passed' if final.returncode==0 and len(changed)>=2 else 'failed')
        return report

if __name__ == '__main__':
    parser = argparse.ArgumentParser()
    parser.add_argument('cli',type=Path)
    parser.add_argument('model',type=Path)
    parser.add_argument('--mode',choices=['parallel','task'],default='parallel')
    args = parser.parse_args()
    results = []
    for item in cases:
        result = evaluate(str(args.cli.resolve()),str(args.model.resolve()),item,args.mode)
        print(json.dumps(result),flush=True)
        results.append(result)
    raise SystemExit(int(any(r['status']!='passed' for r in results)))
