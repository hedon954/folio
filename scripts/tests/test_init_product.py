import io
import sys
import tempfile
import unittest
from contextlib import redirect_stdout
from pathlib import Path
from unittest.mock import patch

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import init_product as wizard
from cli_locale import translator


class LocaleTests(unittest.TestCase):
    def test_selects_first_supported_language_and_script(self):
        for preferences, field in [
            (["fr", "zh_CN.UTF-8", "en"], "产品名称"),
            (["zh-HK"], "產品名稱"),
            (["zh-Hans-TW"], "产品名称"),
            (["zh-Hant-CN"], "產品名稱"),
            (["en", "zh"], "Product name"),
            (["fr"], "Product name"),
        ]:
            with self.subTest(preferences=preferences):
                self.assertEqual(translator(preferences)("Product name"), field)


class ProductSetupTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        english = patch.object(wizard, "tr", lambda message: message)
        english.start()
        self.addCleanup(english.stop)
        self.root = Path(tmp.name) / "My App"
        self.config = self.root / wizard.CONFIG
        self.environment = self.root / wizard.ENVIRONMENT
        self.readme = self.root / wizard.READMES[0]
        self.config.parent.mkdir(parents=True)
        self.environment.parent.mkdir(parents=True)
        self.config.write_text("APP_NAME = Swift Starter\nAPP_BUNDLE_ID = com.example.swift-starter\n"
                               "MARKETING_VERSION = 0.1.0  // release tag\nCURRENT_PROJECT_VERSION = 1\n"
                               "UPDATE_REPOSITORY =\nCUSTOM = keep me\n")
        self.readme.write_text("# Swift macOS App Template\n\nProject instructions.\n")
        self.chinese_readme = self.root / wizard.READMES[1]
        self.chinese_readme.write_text("# Swift macOS App Template\n\n[English](README.md)\n")
        self.environment.write_text('name = "Swift macOS App"\n\n[[actions]]\nname = "Run"\n')
        self.answers = ["拾页 Folio", "com.studio.folio", "studio/folio", "2.4.0", "7"]

    def run_wizard(self, answers):
        with patch("builtins.input", side_effect=answers), redirect_stdout(io.StringIO()):
            wizard.main(self.root)

    def snapshot(self):
        return {path: path.read_bytes() for path in (self.config, self.readme, self.chinese_readme, self.environment)}

    def test_confirm_edit_retry_and_run_again(self):
        # Invalid ID and version re-prompt just that field. Change the name from the preview.
        self.run_wizard(["", "bad/id", "com.studio.folio", "studio/folio", "two", "2.4.0", "7",
                         "1", "拾页 Folio", ""])
        self.assertIn("APP_NAME = 拾页 Folio\n", self.config.read_text())
        self.assertIn("MARKETING_VERSION = 2.4.0  // release tag\n", self.config.read_text())
        self.assertIn("CURRENT_PROJECT_VERSION = 7\n", self.config.read_text())
        self.assertIn("CUSTOM = keep me", self.config.read_text())
        self.assertEqual(self.readme.read_text(), "# 拾页 Folio\n\nProject instructions.\n")
        self.assertEqual(self.chinese_readme.read_text(), "# 拾页 Folio\n\n[English](README.md)\n")
        self.assertEqual(self.environment.read_text(), 'name = "拾页 Folio"\n\n[[actions]]\nname = "Run"\n')
        saved = self.snapshot()
        self.run_wizard([""] * 5)
        self.assertEqual(self.snapshot(), saved)

    def test_clear_updates_and_preserve_custom_titles(self):
        self.run_wizard(self.answers + ["y"])
        self.readme.write_text("# Product handbook\n")
        self.environment.write_text('name = "Development"\n')
        self.run_wizard(["New Name", "", "-", "", "", ""])
        self.assertIn("UPDATE_REPOSITORY =\n", self.config.read_text())
        self.assertEqual(self.readme.read_text(), "# Product handbook\n")
        self.assertEqual(self.environment.read_text(), 'name = "Development"\n')

    def test_cancel_or_eof_keeps_all_files(self):
        original = self.snapshot()
        self.run_wizard(self.answers + ["n"])
        self.assertEqual(self.snapshot(), original)
        with self.assertRaises(EOFError):
            self.run_wizard([self.answers[0], EOFError()])
        self.assertEqual(self.snapshot(), original)

    def test_concurrent_edit_is_preserved(self):
        original = self.snapshot()
        def answers():
            yield from self.answers
            self.config.write_text("concurrent edit\n")
            yield "y"

        with self.assertRaisesRegex(ValueError, "changed during setup"):
            self.run_wizard(answers())
        self.assertEqual(self.config.read_text(), "concurrent edit\n")
        self.assertEqual(self.environment.read_bytes(), original[self.environment])

    def test_failed_write_rolls_back_previous_files(self):
        original = self.snapshot()
        real_write = wizard.write_atomic

        def fail_last(path, text):
            if path == self.environment:
                raise OSError("write failed")
            real_write(path, text)

        with patch.object(wizard, "write_atomic", side_effect=fail_last), self.assertRaises(OSError):
            self.run_wizard(self.answers + ["y"])
        self.assertEqual(self.snapshot(), original)


if __name__ == "__main__":
    unittest.main()
