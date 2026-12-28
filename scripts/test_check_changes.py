#!/usr/bin/env python3
"""Tests for check_changes.py. Run: python3 scripts/test_check_changes.py"""

import unittest

from check_changes import review


def diff(file, *lines):
    return f"diff --git a/{file} b/{file}\n--- a/{file}\n+++ b/{file}\n@@ -0,0 +5,{len(lines)} @@\n" + "\n".join("+" + l for l in lines)


class Changes(unittest.TestCase):
    def test_compiled_files_fail(self):
        for name in ("tool.dylib", "Extra.app/Contents/run", "data.KEX", "x.zip"):
            self.assertTrue(review([name], set(), "")[0], name)
        self.assertTrue(review(["picture.dat"], {"picture.dat"}, "")[0])

    def test_pictures_are_looked_at(self):
        self.assertEqual(review(["icon.png"], {"icon.png"}, ""), ([], ["icon.png: picture or sound"]))

    def test_hidden_characters_fail(self):
        problems, _ = review(["a.swift"], set(), diff("a.swift", "let a = 1", "let b\u202e = 2"))
        self.assertEqual(problems, ["a.swift:6: hidden characters"])

    def test_things_to_look_at(self):
        lines = ['URLSession.shared.dataTask(with: url)', 'let p = Process()', 'try FileManager.default.removeItem(at: url)']
        problems, look = review(["a.swift"], set(), diff("a.swift", *lines))
        self.assertEqual(problems, [])
        self.assertEqual([l.split(":")[1] for l in look], ["5", "6", "7"])
        for name in (".github/workflows/checks.yml", "scripts/check_changes.py", "Package.swift", "TH-Programmer.entitlements"):
            self.assertTrue(review([name], set(), "")[1], name)

    def test_ordinary_code_passes(self):
        self.assertEqual(review(["a.swift"], set(), diff("a.swift", 'Text("Hello")')), ([], []))


if __name__ == "__main__":
    unittest.main()
