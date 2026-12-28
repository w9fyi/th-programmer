## What this changes

Say what is different for the user, and why. Name the issue if there is one.

## How it was checked

- [ ] `swift build` and `swift test` pass
- [ ] `python3 scripts/check_accessibility.py` passes
- [ ] Tried on a radio: name the model, firmware and connection, or write "not tried on a radio"

## Accessibility

You do not need to use VoiceOver yourself. The checks read every screen the way VoiceOver does, and a maintainer tries new or changed ones.

- [ ] This does not change any window or control
- [ ] It does, and it follows the [accessibility rules](https://github.com/w9fyi/th-programmer/blob/main/CONTRIBUTING.md#accessibility-rules)

## Radio safety

- [ ] This does not change what is written to a radio
- [ ] It does. The places it writes to, and how they were checked, are described above
