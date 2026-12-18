#!/usr/bin/env python3
import importlib.util
from pathlib import Path
import sys
import unittest

sys.dont_write_bytecode = True
script = Path(__file__).resolve().parents[1] / "scripts/gnome-app-focus.py"
spec = importlib.util.spec_from_file_location("gnome_app_focus", script)
focus = importlib.util.module_from_spec(spec)
spec.loader.exec_module(focus)


class FavoriteOrderTests(unittest.TestCase):
    def test_apps_fit_in_first_nine_and_order_is_idempotent(self):
        ghostty, chrome = (app for app, _ in focus.APPS)
        cases = [
            [],
            [str(i) for i in range(12)],
            [str(i) for i in range(8)] + [ghostty, "other", chrome],
            [str(i) for i in range(10)] + [ghostty, chrome],
            [chrome] + [str(i) for i in range(10)] + [ghostty],
        ]
        for original in cases:
            with self.subTest(original=original):
                ordered = focus.favorite_order(original)
                self.assertLess(ordered.index(ghostty), 9)
                self.assertLess(ordered.index(chrome), 9)
                self.assertTrue(set(original).issubset(ordered))
                self.assertEqual(focus.favorite_order(ordered), ordered)


if __name__ == "__main__":
    unittest.main()
