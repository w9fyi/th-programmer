#!/usr/bin/env python3
"""Tests for compare_screens.py. Run: python3 scripts/test_compare_screens.py"""

import unittest

from compare_screens import compare


class Screens(unittest.TestCase):
    def test_same(self):
        self.assertEqual(compare({"Lists": ["Group", "  Go, Button"]}, {"Lists": ["Group", "    Go, Button"]}),
                         ["VoiceOver reads every screen the same as before."])

    def test_changed_new_and_removed(self):
        text = "\n".join(compare({"A": ["Go, Button"], "Old": ["x"]}, {"A": ["Start, Button"], "B": ["Hi, StaticText"]}))
        for part in ("Changed: A", "Before: `Go, Button`", "Now: `Start, Button`", "New: B", "Reads: `Hi, StaticText`", "Removed: Old"):
            self.assertIn(part, text)

    def test_nothing_to_compare_with(self):
        self.assertIn("nothing to compare", compare({}, {"A": ["x"]})[0])


if __name__ == "__main__":
    unittest.main()
