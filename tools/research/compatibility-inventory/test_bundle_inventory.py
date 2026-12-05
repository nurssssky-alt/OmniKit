import plistlib
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch
import bundle_inventory as inv

DYLD = '''/tmp/app [arm64]:
    -platform:
        platform     minOS      sdk
             iOS     18.0      26.2
    -linked_dylibs:
        attributes     load path
                       /usr/lib/libSystem.B.dylib
        weak-link      /System/Library/Frameworks/Foo.framework/Foo
    -rpaths:
        @executable_path/Frameworks
'''


class BundleTests(unittest.TestCase):
    def test_parser_keeps_weak_dependency_and_platform(self):
        record = inv.parse_dyld(DYLD)[0]
        self.assertEqual(record['architecture'], 'arm64')
        self.assertEqual(record['platforms'][0]['minimum_os'], '18.0')
        self.assertEqual(record['platforms'][0]['sdk'], '26.2')
        self.assertEqual(record['dependencies'][1]['attributes'], ['weak-link'])
        self.assertEqual(len(record['dependencies']), 2)

    def test_nested_images_and_failed_inspection(self):
        with tempfile.TemporaryDirectory() as root:
            bundle = Path(root) / 'Demo.app'
            bundle.mkdir()
            (bundle / 'Info.plist').write_bytes(plistlib.dumps({'CFBundleExecutable': 'Demo', 'CFBundleIdentifier': 'test.demo'}))
            for path in ('Demo', 'Frameworks/Foo.framework/Foo', 'PlugIns/Widget.appex/Widget', 'bad'):
                target = bundle / path
                target.parent.mkdir(parents=True, exist_ok=True)
                target.write_bytes(bytes.fromhex('cffaedfe') + b'fixture')
            (bundle / 'resource').write_text('not a binary')
            def run(*args):
                if args[-1].endswith('/bad'):
                    raise ValueError('invalid binary')
                return DYLD
            with patch.object(inv, 'command', side_effect=run):
                report = inv.scan(bundle)
            self.assertEqual([x['role'] for x in report['images']], ['main', 'framework', 'extension'])
            self.assertEqual(report['errors'][0]['path'], 'bad')
            self.assertTrue(all(len(x['sha256']) == 64 for x in report['images']))

    def test_fallback_reads_build_version_and_weak_load(self):
        output = """fixture:
Load command 0
      cmd LC_BUILD_VERSION
 platform 2
    minos 18.0
      sdk 26.2
Load command 1
      cmd LC_LOAD_WEAK_DYLIB
     name /System/Library/Frameworks/Foo.framework/Foo (offset 24)
"""
        with patch.object(inv, 'command', side_effect=['arm64', output]):
            record = inv.fallback_otool(Path('/fixture'))[0]
        self.assertEqual(record['platforms'][0], {'platform': 'iOS', 'minimum_os': '18.0', 'sdk': '26.2'})
        self.assertEqual(record['dependencies'][0]['attributes'], ['weak-link'])

    def test_missing_main_is_an_error(self):
        with tempfile.TemporaryDirectory() as root:
            bundle = Path(root) / 'Demo.app'
            bundle.mkdir()
            (bundle / 'Info.plist').write_bytes(plistlib.dumps({'CFBundleExecutable': 'Demo'}))
            self.assertIn('main executable missing', inv.scan(bundle)['errors'][0]['error'])


if __name__ == '__main__':
    unittest.main()
