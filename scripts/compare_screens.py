#!/usr/bin/env python3
"""Show how what VoiceOver reads differs between two versions of the app.

Usage: python3 scripts/compare_screens.py OLD NEW

OLD and NEW are folders written by ScreenAuditTests with SCREEN_OUTLINES set.
The result is a list for the reviewer, not a pass or fail.
"""

import difflib
import os
import sys
from pathlib import Path


def outlines(folder):
    return {f.stem: f.read_text(encoding="utf-8").splitlines() for f in Path(folder).glob("*.txt")}


def compare(old, new):
    """The report as lines of Markdown."""
    if not old:
        return ["The version before this one has no screen outlines, so there is nothing to compare."]
    report = []
    for name in sorted(old.keys() | new.keys()):
        if name not in new:
            report += [f"### Removed: {name}", ""]
            continue
        if name not in old:
            report += [f"### New: {name}", "", "Try this one with VoiceOver.", ""]
            changes = [("Reads", line) for line in new[name]]
        else:
            # Indentation only shows what is inside what.
            before, after = [l.strip() for l in old[name]], [l.strip() for l in new[name]]
            changes = [({"-": "Before", "+": "Now"}[line[0]], line[2:]) for line in difflib.ndiff(before, after) if line[0] in "-+"]
            if not changes:
                continue
            report += [f"### Changed: {name}", ""]
        report += [f"- {kind}: `{line.strip().replace('`', chr(39))}`" for kind, line in changes[:60]]
        if len(changes) > 60:
            report.append(f"- and {len(changes) - 60} more lines")
        report.append("")
    return report or ["VoiceOver reads every screen the same as before."]


def main(old, new):
    current = outlines(new)
    if not current:
        print(f"No outlines in {new}.")
        return 1
    text = "\n".join(["## What VoiceOver reads", ""] + compare(outlines(old), current))
    print(text)
    if summary := os.environ.get("GITHUB_STEP_SUMMARY"):
        with open(summary, "a", encoding="utf-8") as file:
            file.write(text + "\n")
    return 0


if __name__ == "__main__":
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    sys.exit(main(sys.argv[1], sys.argv[2]))
