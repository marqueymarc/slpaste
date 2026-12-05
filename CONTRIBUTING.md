# Contributing to `slpaste`

Contributions, bug reports, and macOS app-compatibility reports are welcome!

## Development

```bash
git clone https://github.com/marqueymarc/slpaste.git
cd slpaste
swift test
```

To run the live macOS compatibility matrix (requires Accessibility permission for your terminal):

```bash
./scripts/test-matrix.sh
```

## Pull Requests

1. Keep `SLPasteCore` protocol-oriented and testable without requiring live GUI state.
2. Add or update unit tests in `Tests/SLPasteTests/SLPasteTests.swift` for any behavior changes.
3. Run `swift test` and verify all tests pass before opening a PR.
