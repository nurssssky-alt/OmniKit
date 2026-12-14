import json
from pathlib import Path
import unittest
from copy import deepcopy

from compare import compare, FALLBACK


class ComparisonTests(unittest.TestCase):
    def test_separate_provider(self):
        native = json.loads(Path(__file__).with_name('apple-18.5.json').read_text())
        fallback = dict(native, reference=FALLBACK)
        provider = dict(native, reference='ProbeProvider.probeChange')
        compare(native, fallback, provider)
        for invalid in (fallback, native, dict(provider, completed=False)):
            with self.assertRaises(ValueError):
                compare(native, fallback, invalid)

    def test_trace_contract(self):
        native = json.loads(Path(__file__).with_name('apple-18.5.json').read_text())
        control = dict(native, reference=FALLBACK)
        compare(native, control)
        for path, replacement in [
            (('completed',), False),
            (('reference',), native['reference']),
            (('scenarios',), native['scenarios'][:-1]),
            (('scenarios', 4, 'steps', 1, 'equalityComparisons'), 0),
            (('scenarios', 4, 'steps', 2, 'observations', 0, 'old'), 'stale'),
            (('scenarios', 5, 'steps', 1, 'renderGenerations'), 1),
            (('scenarios', 6, 'steps', 2, 'weakObjectAlive'), True),
            (('scenarios', 1, 'steps', 1, 'observations', 0, 'render'), 1),
        ]:
            with self.subTest(path=path):
                trace = deepcopy(control)
                parent = trace
                for key in path[:-1]:
                    parent = parent[key]
                parent[path[-1]] = replacement
                with self.assertRaises(ValueError):
                    compare(native, trace)
