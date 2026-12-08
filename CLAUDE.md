# One Tool: notes for Claude

A native macOS 14+ SwiftUI app with 30 private, on-device file tools (images, PDF, video, archives, screenshots, QR codes and more). Nothing is uploaded.

## The person

The owner is dyslexic. Use short sentences, numbered steps and plain words, in replies and in all UI text.

## Layout

- `App/`: the SwiftUI app.
  - `Design/Theme.swift`: colours, spacing and shared components.
  - `Models/`: `AppState`, `FileJobModel`, `ToolCatalog`, `QuickActions`, `Preferences` and `ScreenshotService`.
  - `Views/`:
    - `ToolScaffold.swift` is the shared tool screen;
    - `HomeView.swift` is the drop-to-get-quick-actions screen;
    - `ContentView.swift` holds the sidebar;
    - `CommandPalette.swift` is ⌘K;
    - `SettingsView.swift` is the Settings window;
    - `WelcomeView.swift` is the 3-page first-launch Welcome;
    - `PreviewViews.swift` is the before/after slider and the PDF page strip;
    - `DropShelfView.swift` is the floating Drop Shelf (its panel and drag watching are in `Models/DropShelf.swift`);
    - `Tools/*` holds the per-tool option views.
- `Packages/OneToolKit/`: the engine, with no UI. Its tests are in `Packages/OneToolKit/Tests`.
- `project.yml`: XcodeGen spec. `OneTool.xcodeproj` is generated and not committed (`make project`).
- `scripts/`:
  - `make-icon.swift` draws the app icon into `App/Assets.xcassets` and `docs/icon.png`;
  - `setup.sh`, `release.sh` (builds, signs, notarizes, makes the dmg and the GitHub Release) and `reset-to-fresh.sh`;
  - `smoke-test.sh` together with `make-fixtures.swift`.
- `docs/`:
  - `index.html` is the GitHub Pages download site;
  - `UI-PLAN.md` is the design spec;
  - `PLAN.md` is the product plan;
  - the how-to guides are also here.

## Commands

`make build` (prints errors only) · `make run` · `make test` · `make smoke` · `make release` · `make reset`

Always run `make build` and `make test` after changing Swift code. Cloud CI is switched to manual-only.

## Design rules (see docs/UI-PLAN.md)

- Use only `Theme` colours and metrics: never hard-coded colours.
- Use hairlines, not boxes. Use monochrome SF Symbols. Use one accent.
- One main action per screen, in the pinned bottom bar.
- Home offers at most about 6 quick actions for the dropped file kinds.
- Never change or overwrite originals. Results are new files next to the original, or in the folder chosen in Settings.

## Swift pitfalls seen in this codebase

- A View with any `private` stored property (including `@State private var`) gets a **private** memberwise init. If another file builds it with arguments, give it an explicit `init`.
- `XCTUnwrap(await …)` is not allowed. `await` first, then unwrap.
- `try` cannot sit to the right of a non-assignment operator. Write `try cond ? a : b`.
- Wrap work on pages copied out of a `PDFDocument` in `withExtendedLifetime(document)`.
- `NSWorkspace.recycle` needs an explicit `completionHandler: nil`.
- `EachWork` / `AllWork` closures are `@Sendable`, so capture only Sendable values.

## Smoke-test launch arguments

These are used by `scripts/smoke-test.sh`:

- `-OneToolOpenTool <ToolID>`
- `-OneToolPreloadFiles "a|b"`
- `-OneToolAutoRun YES`
- `-OneToolQuickAction <QuickAction>`
- `-OneToolScreenshotFolder` and `-OneToolScreenshotIndex`
- `-OneToolShelf YES` and `-OneToolShelfFiles "a|b"` (opens the Drop Shelf)
