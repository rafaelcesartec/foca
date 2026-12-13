# Contributing to Foca

Thanks for helping. Foca is a native macOS app: Swift 6, SwiftUI and AppKit, macOS 15+, no external dependencies.

## Build and test

You need Xcode 26: the app icon and the translated strings are compiled with its tools.

```bash
swift build   # compile
swift test    # run the tests
make run      # build, sign and open Foca Dev at build/FocaDev.app
```

`make run` builds a separate app (`app.foca.Foca.dev`, "Foca Dev", command `foca-dev`) with its own permissions and its own
recordings folder (`~/Movies/Foca Dev`), so it never touches an installed Foca. Without an Apple Development
certificate it is signed ad hoc, and macOS asks for the screen recording permission again after each build.

## Before you change code

Read [AGENTS.md](AGENTS.md). It is the code guide: layers, naming, tests and how we work. It is written in
Portuguese on purpose, but you can open issues and pull requests in English.

Rules that matter most:

- **No external dependencies.** Apple frameworks only.
- **Keep the layers.** Code only depends on the layers below it (`Model`, then `Recording` and `Render`, `UI`, `Editor`, `App`).
- **New rule, new test.** Non-trivial logic gets a small test in `Tests/FocaTests/`.
- **New interface text goes in `Localizable.xcstrings`**, with all 5 languages (English, Simplified Chinese, Spanish,
  Brazilian Portuguese and French). Run `make strings` to pick up new strings, then fill in the translations.
- **Saved data keeps working.** New fields in the files saved on disk need a default value, so old recordings still open.

## License

By submitting a contribution (pull request, patch), you agree that it is yours and that it enters the project under
the [MIT license](LICENSE). The name Foca and the icon are trademarks: see [TRADEMARK.md](TRADEMARK.md).

## Reporting a bug

Open an issue with:

- your macOS version and Mac model (Apple Silicon or Intel);
- the Foca version;
- the steps to reproduce it;
- the recording folder (`~/Movies/Foca/<name>.foca`), if you can share it. Look at it first: it may show private things.
