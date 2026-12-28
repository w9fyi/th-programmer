#!/usr/bin/env python3
"""Tests for check_accessibility.py. Run: python3 scripts/test_check_accessibility.py"""

import unittest

from check_accessibility import check


def body(code):
    return "struct Example: View {\n    var body: some View {\n" + code + "\n    }\n}\n"


class Finds(unittest.TestCase):
    def assertFinds(self, code, words):
        found = check(body(code))
        self.assertEqual(len(found), 1, found)
        self.assertIn(words, found[0][1])

    def test_button_with_only_a_picture(self):
        self.assertFinds('Button { go() } label: { Image(systemName: "gear") }', "only a picture")
        self.assertFinds('Button(action: go) { Image(systemName: "gear").font(.title) }.padding()', "only a picture")

    def test_picture_with_no_name(self):
        self.assertFinds('VStack { Image(systemName: "wifi").font(.title); Text("Wi-Fi") }', "file name")

    def test_empty_names(self):
        self.assertFinds('Toggle("", isOn: $on).labelsHidden()', "empty name")
        self.assertFinds('TextField(" ", text: $text)', "empty name")
        self.assertFinds('Button("") { go() }', "empty name")

    def test_mouse_only(self):
        self.assertFinds('Text("Row").onTapGesture(count: 2) { edit() }', "needs a mouse")
        self.assertFinds('Text("Row").onDrag { item }', "needs a mouse")

    def test_custom_drawing(self):
        self.assertFinds('Canvas { context, size in draw(context) }.frame(height: 20)', "custom drawing")

    def test_a_name_on_a_neighbor_does_not_count(self):
        self.assertFinds('HStack { Toggle("", isOn: $a)\n Toggle("", isOn: $b).accessibilityLabel("B") }', "empty name")

    def test_the_line_is_right(self):
        self.assertEqual(check(body('Text("One")\nToggle("", isOn: $on)'))[0][0], 4)


class Accepts(unittest.TestCase):
    def assertFine(self, code):
        self.assertEqual(check(body(code)), [])

    def test_named_controls(self):
        self.assertFine('Button("Save") { save() }')
        self.assertFine('Button { go() } label: { Label("Go", systemImage: "play") }')
        self.assertFine('Button { go() } label: { Image(systemName: "gear") }.accessibilityLabel("Settings")')
        self.assertFine('Toggle("", isOn: $on)\n    .labelsHidden()\n    // The name is on the left.\n    .accessibilityLabel("Beep")')

    def test_hidden_or_covered_pictures(self):
        self.assertFine('Image(systemName: "wifi").foregroundStyle(.secondary).accessibilityHidden(true)')
        self.assertFine('HStack { Image(systemName: "wifi"); Text("Wi-Fi") }.accessibilityElement(children: .ignore).accessibilityLabel("Wi-Fi")')

    def test_mouse_action_with_another_way(self):
        self.assertFine('Text("Row").onTapGesture(count: 2) { edit() }.accessibilityAction(named: "Edit") { edit() }')

    def test_comments_and_strings(self):
        self.assertFine('// Toggle("", isOn: $on)\nText("Image(systemName: x) \\(count == 1 ? "" : "s")")')

    def test_exception_with_a_reason(self):
        self.assertFine('// a11y-ok: the row above says this\nImage(systemName: "wifi")')
        self.assertEqual(len(check(body('// a11y-ok:\nImage(systemName: "wifi")'))), 1)


if __name__ == "__main__":
    unittest.main()
