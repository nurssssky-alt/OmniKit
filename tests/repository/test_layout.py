"""Repository layout policy tests.

The checks call library code that accepts repository relative paths and returns
the offending entries.
"""

import unittest

from check_layout import violations


ALLOWED_ROOT_FILES = (
    ".gitignore",
    "AGENTS.md",
    "README.md",
    "Makefile",
    "Package.swift",
    "OmniKit.plist",
    "control",
)

ALLOWED_PATHS = (
    ".github/workflows/symbols.yml",
    "Tweaks/Compatibility/UIKitBridge/Tweak.x",
    "Tweaks/Compatibility/UIKitBridge/Resources/Info.plist",
    "Tweaks/InstallFixes/uikit-fix/Tweak.xm",
    "Tweaks/Settings/OmniKit/Preferences.m",
    "layout/DEBIAN/control",
    "tests/repository/test_layout.py",
    "tests/package/test-compatibility-gate.sh",
    "tests/early-launch/main.m",
    "tests/scratch/probe.py",
    "tools/research/symbols-abi-probe/Tweak.x",
    "tools/research/notes/plan.txt",
    "docs/research/dyld-observation.md",
)


def clean_paths():
    return list(ALLOWED_ROOT_FILES) + list(ALLOWED_PATHS)


class LayoutPolicyTest(unittest.TestCase):
    def assert_flags(self, extra_paths, expected):
        found = violations(clean_paths() + list(extra_paths))
        self.assertIsInstance(found, list)
        for entry in found:
            self.assertIsInstance(entry, str)
        joined = "\n".join(found)
        self.assertIn(
            expected,
            joined,
            msg="{0!r} was not reported in {1!r}".format(expected, found),
        )
        return found

    def test_allowed_repository_is_clean(self):
        self.assertEqual(violations(clean_paths()), [])

    def test_empty_repository_is_clean(self):
        self.assertEqual(violations([]), [])

    def test_root_scratch_file_is_rejected(self):
        self.assert_flags(["notes.txt"], "notes.txt")

    def test_unknown_root_directory_is_rejected(self):
        self.assert_flags(["vendor/README.md"], "vendor")

    def test_module_directory_is_required(self):
        self.assert_flags(["Tweaks/Compatibility/Loose.m"], "Tweaks/Compatibility")

    def test_unknown_tweaks_area_is_rejected(self):
        self.assert_flags(["Tweaks/Unstable/Thing/Tweak.x"], "Tweaks/Unstable")

    def test_misplaced_tools_entry_is_rejected(self):
        self.assert_flags(["tools/build-helper.sh"], "tools/build-helper.sh")

    def test_tools_file_outside_topic_is_rejected(self):
        self.assert_flags(["tools/research/file.py"], "tools/research/file.py")

    def test_unknown_tools_directory_is_rejected(self):
        self.assert_flags(["tools/unknown/probe.py"], "tools/unknown")

    def test_misplaced_test_entry_is_rejected(self):
        self.assert_flags(["tests/loose-check.sh"], "tests/loose-check.sh")

    def test_nested_regression_suite_is_allowed(self):
        self.assertEqual(violations(["tests/observation/fixtures/probe.py"]), [])

    def test_misplaced_docs_entry_is_rejected(self):
        self.assert_flags(["docs/notes.md"], "docs/notes.md")

    def test_unknown_docs_directory_is_rejected(self):
        self.assert_flags(["docs/unknown/test.md"], "docs/unknown")

    def test_misplaced_layout_entry_is_rejected(self):
        self.assert_flags(["layout/readme.txt"], "layout/readme.txt")

    def test_generated_files_inside_allowed_directories_are_rejected(self):
        self.assert_flags(["tests/package/__pycache__/gate.pyc"], "__pycache__")
        self.assert_flags(["tests/scratch/Build/probe.o"], "probe.o")
        self.assert_flags(["docs/research/probe.pyc"], "probe.pyc")
        self.assert_flags(["tools/research/notes/Cache/module.o"], "module.o")
        self.assert_flags(
            ["tools/research/symbols-abi-probe/Packages/probe.deb"], "probe.deb"
        )
        self.assert_flags(
            ["Tweaks/Settings/OmniKit/staging/Settings.app/Settings"], ".app"
        )

    def test_nested_build_artifacts_are_rejected(self):
        cases = (
            ("Tweaks/Compatibility/UIKitBridge/Build/main.o", "main.o"),
            ("Tweaks/Compatibility/UIKitBridge/Build/module.pyc", "module.pyc"),
            ("Tweaks/InstallFixes/uikit-fix/Packages/fix.deb", "fix.deb"),
            ("Tweaks/InstallFixes/uikit-fix/Packages/fix.ipa", "fix.ipa"),
            ("Tweaks/Settings/OmniKit/Build/libhook.dylib", "libhook.dylib"),
            ("Tweaks/Settings/OmniKit/.DS_Store", ".DS_Store"),
            ("Tweaks/Settings/OmniKit/.theos/build.log", ".theos"),
            ("Tweaks/Settings/OmniKit/staging/OmniKit.app/Info.plist", ".app"),
            ("Tweaks/Settings/OmniKit/packages/fix.deb", "packages"),
            ("tests/repository/__pycache__/test_layout.pyc", "__pycache__"),
        )
        for path, expected in cases:
            with self.subTest(path=path):
                self.assert_flags([path], expected)

    def test_reported_entries_reference_offending_paths(self):
        found = violations(clean_paths() + ["scratch.txt", "vendor/README.md"])
        self.assertTrue(found)
        self.assertTrue(any("scratch.txt" in entry for entry in found))
        self.assertTrue(any("vendor" in entry for entry in found))

    def test_allowed_paths_stay_clean_with_rejections(self):
        found = violations(clean_paths() + ["scratch.txt"])
        for entry in found:
            self.assertNotIn("Tweaks/Compatibility/UIKitBridge/Tweak.x", entry)
            self.assertNotIn("docs/research/dyld-observation.md", entry)
            self.assertNotIn("tests/scratch/probe.py", entry)
            self.assertNotIn("tools/research/notes/plan.txt", entry)


if __name__ == "__main__":
    unittest.main()
