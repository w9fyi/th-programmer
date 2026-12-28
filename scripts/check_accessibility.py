#!/usr/bin/env python3
"""Find common accessibility mistakes in the app's SwiftUI code.

Usage: python3 scripts/check_accessibility.py [file or folder ...]

It reads the source only, so it cannot tell whether a screen is pleasant to
use. It finds controls with no name, pictures VoiceOver would read as file
names, and actions that need a mouse. If a finding is wrong, put a comment on
that line or the line above:  // a11y-ok: the reason
"""

import re
import sys
from pathlib import Path

NAMED = re.compile(r"\.accessibility(Label|Hidden|Representation)\b|\.accessibilityElement\s*\(\s*children:\s*\.(ignore|combine)")
SILENT = re.compile(r"\.accessibilityHidden\s*\(\s*true|\.accessibilityLabel\b|\.accessibilityRepresentation\b"
                    r"|\.accessibilityElement\s*\(\s*children:\s*\.ignore")
ACTION = re.compile(r"\.accessibilityActions?\b|\.contextMenu\b|\.accessibilityAddTraits\s*\(\s*\.isButton")
CONTROL = r"\b(Toggle|TextField|SecureField|TextEditor|Picker|Slider|Stepper|DatePicker|Button|ProgressView|Gauge)\s*\(\s*\"\s*\""


def blank(source):
    """The source with comments and the insides of strings replaced by spaces."""
    out = list(source)
    i, n = 0, len(source)
    while i < n:
        two = source[i:i + 2]
        if two == "//":
            while i < n and source[i] != "\n":
                out[i] = " "
                i += 1
        elif two == "/*":
            end = source.find("*/", i + 2)
            end = n if end < 0 else end + 2
            for k in range(i, end):
                if source[k] != "\n":
                    out[k] = " "
            i = end
        elif source[i] == '"':
            quote = '"""' if source.startswith('"""', i) else '"'
            i += len(quote)
            while i < n and not source.startswith(quote, i):
                if source[i] == "\\":
                    out[i] = "_"
                    i += 1
                    # Text put into a string, \( ... ), may hold quotes itself.
                    if i < n and source[i] == "(":
                        depth = 0
                        while i < n:
                            depth += {"(": 1, ")": -1}.get(source[i], 0)
                            if source[i] != "\n":
                                out[i] = "_"
                            i += 1
                            if depth == 0:
                                break
                        continue
                if i < n and source[i] != "\n":
                    out[i] = "_"
                i += 1
            i += len(quote)
        else:
            i += 1
    return "".join(out)


def closing(code, start):
    """The index just after the bracket that closes the one at `start`."""
    depth = 0
    for i in range(start, len(code)):
        if code[i] in "({[":
            depth += 1
        elif code[i] in ")}]":
            depth -= 1
            if depth == 0:
                return i + 1
    return len(code)


def view_end(code, start):
    """(end of the view itself, end of its modifiers) for a view named at `start`."""
    i = re.compile(r"[\w.]+").match(code, start).end()
    body = None
    while True:
        gap = re.compile(r"\s*").match(code, i).end()
        if code[gap:gap + 1] in ("(", "{"):
            i = closing(code, gap)
            continue
        label = re.compile(r"\s*\w+\s*:\s*(?=\{)").match(code, i)
        if label and body is None:
            i = closing(code, label.end())
            continue
        if body is None:
            body = i
        modifier = re.compile(r"\s*\??\.\w+").match(code, i)
        if not modifier:
            return body, i
        i = modifier.end()


def containers(code):
    """Every view with a block, as (start, end of view, its modifiers)."""
    found = []
    for match in re.finditer(r"(?<![\w.])[A-Z]\w*(?=\s*[({])", code):
        body, end = view_end(code, match.start())
        if "{" in code[match.start():body]:
            found.append((match.start(), body, code[body:end]))
    return found


def check(source):
    """Findings as (line number, message)."""
    code = blank(source)
    lines = source.split("\n")
    outer = containers(code)
    found = []

    def add(position, message):
        line = code.count("\n", 0, position)
        near = lines[line] + (lines[line - 1] if line else "")
        if not re.search(r"//\s*a11y-ok:\s*\S", near):
            found.append((line + 1, message))

    def covered(position, pattern):
        return any(start < position < body and pattern.search(modifiers) for start, body, modifiers in outer)

    for match in re.finditer(CONTROL, source):
        # Skip examples in comments and strings.
        if code[match.start()] == " " or code[match.start()] == "_":
            continue
        body, end = view_end(code, match.start())
        if not NAMED.search(code[body:end]) and not covered(match.start(), SILENT):
            add(match.start(), f"{match.group(1)} has an empty name. Give it a name, and hide it with labelsHidden() if it should not show.")

    for match in re.finditer(r"(?<![\w.])Image\s*\(", code):
        body, end = view_end(code, match.start())
        inside = source[match.start():body]
        if NAMED.search(code[body:end]) or covered(match.start(), SILENT) or "decorative:" in inside or "label:" in inside:
            continue
        button = next((c for c in reversed(outer) if c[0] < match.start() < c[1] and code.startswith("Button", c[0])), None)
        if button and not re.search(r"\b(Text|Label)\s*\(", code[button[0]:button[1]]):
            add(match.start(), "This button shows only a picture. Use Label, or add accessibilityLabel to the button.")
        else:
            add(match.start(), "VoiceOver reads this picture by its file name. Add accessibilityHidden(true), or accessibilityLabel if it carries meaning.")

    for match in re.finditer(r"\.(onTapGesture|onLongPressGesture|gesture|simultaneousGesture|highPriorityGesture|onDrag|draggable|onHover)\b", code):
        # Look at the modifiers around it: the rest of the chain, and the lines before.
        rest = code[match.start():match.start() + 900]
        before = code[max(0, match.start() - 500):match.start()]
        if not ACTION.search(rest) and not ACTION.search(before):
            add(match.start(), f"{match.group(1)} needs a mouse. Add an accessibilityAction, a button or a menu command that does the same.")

    for match in re.finditer(r"(?<![\w.])(Canvas|GeometryReader)\s*[({]|:\s*NSViewRepresentable\b", code):
        if match.group(1) == "GeometryReader":
            continue
        end = view_end(code, match.start())[1] if match.group(1) else len(code)
        if not re.search(r"accessibility", code[match.start():end], re.I) and not covered(match.start(), SILENT):
            add(match.start(), "VoiceOver cannot see into custom drawing. Add an accessible name, value and actions.")

    return sorted(set(found))


def main(arguments):
    root = Path(__file__).resolve().parent.parent
    places = [Path(a) for a in arguments] or [root / "Sources" / "TH-Programmer"]
    files = sorted(f for p in places for f in ([p] if p.is_file() else p.rglob("*.swift")))
    if not files:
        print("No Swift files found.")
        return 2
    total = 0
    for file in files:
        for line, message in check(file.read_text(encoding="utf-8")):
            total += 1
            name = file.resolve()
            name = name.relative_to(root) if name.is_relative_to(root) else name
            print(f"{name}:{line}: {message}")
    print(f"{len(files)} files checked, {total} problem{'' if total == 1 else 's'} found.")
    return 1 if total else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
