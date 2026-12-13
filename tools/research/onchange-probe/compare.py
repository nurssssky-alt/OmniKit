import json
from pathlib import Path
import sys


NATIVE = 'onChange(of:initial:)'
FALLBACK = 'OmniKit.TwoValueOnChange'


def events(trace, implementation):
    if (trace['completed'] is not True or trace['reference'] != implementation
            or trace['schemaVersion'] != 1 or trace['matrixVersion'] != 1):
        raise ValueError('Wrong implementation, incomplete trace or unknown schema')
    result = []
    for case in trace['scenarios']:
        previous = 0
        for step in case['steps']:
            render = step['renderGenerations']
            if step['frames'] < 1 or (render <= previous and step['step'] != 'removed-settled'):
                raise ValueError(f"Missing render: {case['scenario']} {step['step']}")
            if step['step'] in ('ignored-field', 'tracked-field') and step['equalityComparisons'] < 1:
                raise ValueError('Custom equality was not exercised')
            pairs = []
            for event in step['observations']:
                if not previous < event['render'] <= render:
                    raise ValueError('Callback outside the current render interval')
                pairs.append((event['old'], event['new']))
            previous = render
            result.append((case['scenario'], case['initial'], case['observedKind'],
                           step['step'], pairs, step.get('weakObjectAlive')))
    return result


def compare(native, fallback):
    baseline = events(json.loads(Path(__file__).with_name('apple-18.5.json').read_text()), NATIVE)
    for trace, name in [(native, NATIVE), (fallback, FALLBACK)]:
        actual = events(trace, name)
        if len(actual) != 23 or len(actual) != len(baseline):
            raise ValueError(f'{name}: incomplete matrix ({len(actual)} steps)')
        for expected, observed in zip(baseline, actual):
            if expected != observed:
                raise ValueError(f'{name}: expected {expected}, observed {observed}')


if __name__ == '__main__':
    compare(*(json.loads(Path(path).read_text()) for path in sys.argv[1:]))
    print('PASS: 23 steps matched Apple callback pairs and weak lifetime')
