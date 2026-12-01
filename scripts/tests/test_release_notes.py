import sys
import unittest
from pathlib import Path

SCRIPTS = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(SCRIPTS))
from release_notes import release_body


class ReleaseNotesTests(unittest.TestCase):
    def test_extracts_exact_tag_and_preserves_markdown(self):
        notes = "### Fixes\n\n- **Fixed** the [update window](https://example.com/changes).\n\n````md\n## [9.8.7]\n```\n````"
        changelog = (
            "## [Unreleased]\n\n- Deferred feature.\n\n## [1.2.30] - 2026-02-01\n\n- New release.\n\n"
            f"## [1.2.3](https://example.com/compare) - 2026-01-01\n\n{notes}\n\n---\n\n"
            "## [1.2.2] - 2025-12-01\n\n- Previous release.\n"
        )
        self.assertEqual(release_body(changelog, "v1.2.3"), notes + "\n")

    def test_rejects_missing_ambiguous_or_empty_notes(self):
        for text, tag in [
            ("## [Unreleased]\n", "v1.2.3"),
            ("## [1.2.3]\n- Fixed a bug.", "1.2.3"),
            ("## [1.2.3]\n### Fixes\n<!-- Draft notes -->\n", "v1.2.3"),
            ("## [1.2.3]\n- Fixed a bug.\n## [1.2.3]\n", "v1.2.3"),
            ("## [1.2.3]\n- Fixed a bug.\n## [1.2]\n- Old feature.", "v1.2.3"),
        ]:
            with self.subTest(text=text, tag=tag), self.assertRaises(ValueError):
                release_body(text, tag)


if __name__ == "__main__":
    unittest.main()
