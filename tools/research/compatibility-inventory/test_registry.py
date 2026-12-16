import json
import unittest
from pathlib import Path

REGISTRY = Path(__file__).resolve().parents[3] / "docs" / "research" / "claude-requirements.json"


class RegistryTests(unittest.TestCase):
    def setUp(self):
        self.document = json.loads(REGISTRY.read_text())

    def test_schema_and_application(self):
        self.assertEqual(self.document["schema_version"], 1)
        self.assertEqual(self.document["application"]["build"], "47469503860")

    def test_every_requirement_has_known_stage(self):
        stages = {"implemented", "binding_target", "unclassified", "missing_image", "missing_strong", "research_candidate"}
        for entry in self.document["requirements"]:
            self.assertIn(entry["stage"], stages, entry)
            self.assertIn(entry["requirement"], {"strong", "weak"}, entry)
            self.assertEqual(entry["stage"] == "implemented", bool(entry["adapters"]), entry)
            if entry["stage"] == "research_candidate":
                self.assertTrue(entry.get("candidate"), entry)

    def test_missing_images_are_recorded_once(self):
        paths = [image["path"] for image in self.document["missing_images"]]
        self.assertEqual(len(paths), len(set(paths)))
        symbols = {image["path"] for image in self.document["missing_images"]}
        self.assertIn("/System/Library/Frameworks/Symbols.framework/Symbols", symbols)

    def test_counts_match_requirements(self):
        counts = self.document["counts"]
        self.assertEqual(counts["missing_images"], len(self.document["missing_images"]))
        recomputed = {}
        for entry in self.document["requirements"]:
            key = f'{entry["library"]}:{entry["requirement"]}:{entry["stage"]}'
            recomputed[key] = recomputed.get(key, 0) + 1
        for key, count in recomputed.items():
            self.assertEqual(counts[key], count, key)


if __name__ == "__main__":
    unittest.main()
