"""Acceptance test of the packaged CLI on a multi-region fulfillment project.

  python3 tool/acceptance_linux16.py <cli> <model.gguf> [parallel|task]
"""
import sys
from pathlib import Path
from autonomy16 import evaluate

sources = {
    'inventory.py': 'def available(stock, reserved):\n    return stock + reserved\n',
    'eligibility.py': 'def accepts(left, request):\n    return request > 0 and request < left\n',
    'fulfillment.py': '''from inventory import available
from eligibility import accepts
from tariff import quote
def submit(region, stock, held, units, price):
    if not accepts(available(stock, held), units):
        raise ValueError("rejected")
    return quote(region, units, price)
''',
    'tariff.py': '''import importlib
def quote(region, units, price):
    policy = importlib.import_module("region_%02d" % region)
    return policy.total(units, price)
''',
    'tests/test_invoice.py': '''import unittest
from fulfillment import submit
from inventory import available
from eligibility import accepts
class Inventory(unittest.TestCase):
    def test_capacity(self):
        self.assertEqual(available(16, 7), 9)
    def test_edge(self):
        self.assertTrue(accepts(5, 5))
    def test_negative(self):
        with self.assertRaises(ValueError):
            submit(1,12,4,-1,300)
''',
}
for region in range(40):
    rate = (region*3)%19
    minimum = 2 + region%9
    fee = region*2 + 1
    sources['region_%02d.py'%region] = f'''def total(units, price):
    if units <= 0 or price < 0:
        raise ValueError("invalid order")
    cost = units * price
    if units >= {minimum}:
        cost -= cost * {rate} // 100
    return cost + {fee}
'''
    sources['tests/test_region_%02d.py'%region] = f'''import unittest
from fulfillment import submit
class Region{region}(unittest.TestCase):
    def test_bulk(self):
        self.assertEqual(submit({region},30,10,20,100),{2000-20*rate+fee})
    def test_small(self):
        self.assertEqual(submit({region},3,1,1,20),{20+fee})
    def test_limit(self):
        with self.assertRaises(ValueError):
            submit({region},18,10,9,50)
'''
goal = ('Fix inventory and eligibility for fulfillment. Available inventory equals '
        'stock minus reserved. Accept a positive request less than or equal to '
        'the available stock. Preserve correct regional tariff behavior.')
hidden = '''for stock in range(1,30):
    for held in range(stock+1):
        for n in (0,1,stock-held,stock-held+1):
            assert accepts(available(stock, held), n) == (0 < n <= stock-held)
'''
print('Project:',len(sources),'files', flush=True)
result=evaluate(str(Path(sys.argv[1]).resolve()),str(Path(sys.argv[2]).resolve()),
                ('invoice', sources, goal, hidden),
                sys.argv[3] if len(sys.argv)>3 else 'parallel')
print(result, flush=True)
if result['status']!='passed' or set(result.get('changed',[]))!={'inventory.py','eligibility.py'}:
    raise SystemExit(1)
