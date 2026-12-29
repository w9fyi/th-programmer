# Contributing to TH-Programmer

Thank you for helping. TH-Programmer is built for VoiceOver first, and it writes to radios people depend on. Those two facts shape the rules here.

## Reporting Problems and Ideas

- **Problems:** in the app, choose Report a Problem in the Help menu. It collects the details we need.
- **Ideas:** open an issue and choose Suggest an Idea.
- **Security problems:** see the [security policy](SECURITY.md).

## Sending Code

1. For anything larger than a small fix, open an issue first, so nobody does work we cannot use.
2. Keep each pull request to one change.
3. Run `swift build`, `swift test` and `python3 scripts/check_accessibility.py`.
4. Fill in the pull request form.

A maintainer reads every change before it is merged. Passing the automatic checks is needed, but is not enough by itself.

## Accessibility Rules

You do not have to use VoiceOver to contribute. You do have to leave the app usable for someone who does.

Checks on every pull request open each screen and read what VoiceOver would be given. They fail if a control has no name, and they show the reviewer what now reads differently. A maintainer then tries new or changed screens with VoiceOver, and may ask for changes. If you add a screen, add it to `testScreens` in `ScreenAuditTests.swift`.

- **Names:** every button, field, picker and switch has a name that makes sense on its own. An icon by itself is not a name. Use `Label`, or add `accessibilityLabel`.
- **Decoration:** hide images that add nothing with `accessibilityHidden(true)`.
- **Keyboard:** everything works without a mouse. A double-click, drag or hover action also needs a button, menu command or `accessibilityAction`.
- **Color:** never use color alone to show a state. Say it in words too.
- **Changes:** announce results that appear away from where the user is, such as the end of an upload or an error.
- **Standard controls:** use Apple's own controls. A custom-drawn control needs an accessible version from the start.
- **Rows:** make a table or list row read as one item, with its actions in the VoiceOver Actions menu.
- **Words:** use plain words, and do not refer to a control by its color, shape or position.

The checks find common mistakes only. If `check_accessibility.py` flags something that is right, add a comment on that line or the line above, with the reason:

```swift
// a11y-ok: the row above already says this
```

## Radio Safety Rules

- Do not write to a radio address unless you can show where it comes from and how it was checked.
- Check which radio is connected before writing.
- Say plainly what has not been tried on a real radio.
- Do not add Kenwood firmware, or files copied from Kenwood's software.

## Code We Will Not Accept

- Hidden, minified or generated code that cannot be reviewed, and compiled binaries
- New network connections, downloads or data collection that the pull request does not explain
- New dependencies without a discussion first
- Changes to the workflows or checks mixed in with other work

Code written with the help of AI is welcome if you understand it, have tested it, and can answer questions about it.

## License

By sending code you agree that it can be distributed under the project's license, the [GNU General Public License, version 3](LICENSE).
