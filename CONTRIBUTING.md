# Contributing to One Tool

Thank you for helping. Small fixes are as welcome as big ones.

## Ways to help

- **Report a bug.** Open an [issue](https://github.com/MarkockiAdam/One-Tool/issues/new/choose) and pick "Bug report".
- **Suggest an idea.** Open an issue and pick "Feature idea".
- **Fix something.** Open a pull request. For a big change, open an issue first, so we can agree on the plan.

## Build it

You need macOS 14 or later, Xcode 26 or later, and [Homebrew](https://brew.sh).

```bash
git clone https://github.com/MarkockiAdam/One-Tool.git
cd One-Tool
make setup
make open
```

Then press ⌘R in Xcode. The full guide is in [docs/SETUP-ON-YOUR-MAC.md](docs/SETUP-ON-YOUR-MAC.md).

## Before you open a pull request

1. Run `make build`. It must say **BUILD SUCCEEDED**.
2. Run `make test`. Every test must pass.
3. If you changed a screen, run `make smoke` and look at the screenshots.
4. Keep the pull request to one change.

## The rules

These keep the app simple and safe.

1. **Nothing is uploaded.** Every tool runs on the Mac. No network calls for file work.
2. **Never change the original file.** Results are new files.
3. **Plain words.** Short sentences in all text people see. Many readers are dyslexic.
4. **One main button per screen**, in the bar at the bottom.
5. **Use the shared design.** Colours and spacing come from `App/Design/Theme.swift`. The design spec is [docs/UI-PLAN.md](docs/UI-PLAN.md).
6. **The engine has no UI.** File work goes in `Packages/OneToolKit`, with tests.

## Code of conduct

Please be kind. See [CODE_OF_CONDUCT.md](CODE_OF_CONDUCT.md).

## License

By contributing, you agree that your work is shared under the [MIT License](LICENSE).
