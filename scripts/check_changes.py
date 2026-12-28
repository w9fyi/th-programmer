#!/usr/bin/env python3
"""Point out parts of a change that a maintainer must look at closely.

Usage: python3 scripts/check_changes.py BASE

It compares the current commit with BASE, a branch or commit. Compiled files
and hidden characters make it fail. New network connections, programs that are
started, dependencies and changes to the checks are listed for the reviewer.
It cannot prove that code is safe.
"""

import os
import re
import subprocess
import sys

BINARY = re.compile(r"\.(o|a|so|dylib|exe|dll|app|framework|xcframework|pkg|dmg|zip|gz|tar|7z|jar|wasm|kex|bin|command)(/|$)", re.I)
# Pictures and sounds hold no code, but someone must look at them.
DATA = re.compile(r"\.(png|jpe?g|gif|icns|tiff?|heic|wav|aiff?|m4a|ambe)$", re.I)
# Text direction and zero-width characters can make code read differently from
# what it does.
HIDDEN = re.compile("[\u200b-\u200f\u202a-\u202e\u2060-\u2064\u2066-\u2069\ufeff]")
LOOK = [
    (re.compile(r"https?://|URLSession|NWConnection|\bsocket\s*\(|\bconnect\s*\("), "connects to the network, or names an address"),
    (re.compile(r"\bProcess\s*\(|NSAppleScript|osascript|/bin/(ba|z)?sh|\bsystem\s*\(|\bdlopen\b|\bpopen\b"), "starts another program or loads code"),
    (re.compile(r"Data\s*\(\s*base64Encoded|[A-Za-z0-9+/]{160,}"), "holds encoded data"),
    (re.compile(r"SecItem|kSecClass|NSPasteboard|AVCaptureDevice|CGEvent|addGlobalMonitorForEvents"), "uses passwords, the clipboard, the microphone or the keyboard"),
    (re.compile(r"removeItem|FileManager.*(remove|move)|unlink\s*\("), "deletes or moves files"),
]
SENSITIVE = re.compile(r"^(\.github/|scripts/|Package\.(swift|resolved)$|project\.yml$|.*\.entitlements$|.*\.xcodeproj/|Tests/.*ScreenAudit)")


def git(*arguments):
    return subprocess.run(["git", *arguments], check=True, capture_output=True, text=True, errors="replace").stdout


def added_lines(diff):
    """(file, line number, text) for every line a diff adds."""
    file, number = None, 0
    in_hunk = False
    for line in diff.split("\n"):
        if line.startswith("diff --git "):
            file, in_hunk = None, False
        elif not in_hunk and line.startswith("+++ "):
            file = line[6:] if line.startswith("+++ b/") else None
        elif line.startswith("@@"):
            in_hunk = True
            number = int(re.search(r"\+(\d+)", line).group(1))
        elif in_hunk and line.startswith("+"):
            if file:
                yield file, number, line[1:]
            number += 1
        elif in_hunk and line.startswith(" "):
            number += 1


def review(names, binaries, diff):
    """(problems, things to look at) as lists of text."""
    data = {name for name in binaries if DATA.search(name)}
    problems = [f"{name}: compiled, packed or unknown file" for name in names if BINARY.search(name) or name in binaries - data]
    look = [f"{name}: picture or sound" for name in names if name in data]
    look += [f"{name}: changes the checks, the build or the app's permissions" for name in names if SENSITIVE.search(name)]
    for file, number, text in added_lines(diff):
        if HIDDEN.search(text):
            problems.append(f"{file}:{number}: hidden characters")
        if file.endswith((".swift", ".c", ".h", ".m", ".py", ".sh", ".yml")):
            look += [f"{file}:{number}: {why}" for pattern, why in LOOK if pattern.search(text)]
    return problems, look


def main(base):
    span = f"{base}...HEAD"
    names = [n for n in git("diff", "--name-only", "--diff-filter=d", "-z", span).split("\0") if n]
    binaries = {line.split("\t", 2)[2] for line in git("diff", "--numstat", "--diff-filter=d", "--no-renames", span).split("\n")
                if line.startswith("-\t-\t")}
    problems, look = review(names, binaries, git("diff", "--no-color", "--no-ext-diff", "--no-renames", "--unified=0", span))
    text = ["## Change check", ""]
    text += ["### Must be fixed", ""] + [f"- {p}" for p in problems] + [""] if problems else ["Nothing that must be fixed.", ""]
    if look:
        text += ["### For the reviewer to look at", ""] + [f"- {item}" for item in look[:100]]
        if len(look) > 100:
            text.append(f"- and {len(look) - 100} more")
    else:
        text.append("Nothing marked for a closer look. The code still needs to be read.")
    report = "\n".join(text)
    print(report)
    if summary := os.environ.get("GITHUB_STEP_SUMMARY"):
        with open(summary, "a", encoding="utf-8") as file:
            file.write(report + "\n")
    return 1 if problems else 0


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    sys.exit(main(sys.argv[1]))
