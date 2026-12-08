# One Tool

**Everyday file tools for Mac, in one beautiful app.** Compress, convert, crop, merge, split and zip, all on-device. Nothing is uploaded.

> 📋 Product and build plan: [docs/PLAN.md](docs/PLAN.md)

| Home | Compress Images | Merge PDFs |
|---|---|---|
| ![Home](docs/screenshots/home-light.webp#gh-light-mode-only)![Home](docs/screenshots/home-dark.webp#gh-dark-mode-only) | ![Compress Images](docs/screenshots/compress-light.webp#gh-light-mode-only)![Compress Images](docs/screenshots/compress-dark.webp#gh-dark-mode-only) | ![Merge PDFs](docs/screenshots/merge-light.webp#gh-light-mode-only)![Merge PDFs](docs/screenshots/merge-dark.webp#gh-dark-mode-only) |

## Tools

| Category | Tools |
|---|---|
| **Screenshots** | Library with text search · Auto-naming · Mark Up & Redact · Copy Text · Clean Up Desktop · Menu bar capture |
| **Images** | Compress · Convert · Resize · Crop |
| **PDF** | Merge · Images→PDF · Split · Compress · PDF→Images · PDF→Text (reads scans) · Watermark & page numbers · Rotate · Lock with password · Unlock |
| **Video & Audio** | Compress video · Trim video or audio · Video→GIF · Extract audio |
| **Files** | Fit to Size (e.g. under 100 KB or 25 MB) · Zip · Unzip (zip/7z/rar/tar) · Split large file · Join parts |
| **Utilities** | Make QR code (link, text, Wi-Fi) · Read QR & barcodes · File checksum (SHA-256, SHA-1, MD5) |

## How it works

1. **Drop files on Home.** One Tool sees what they are and offers the few jobs that make sense: *Make smaller*, *Under 1 MB*, *Combine into PDF*, *Copy text*…
2. **Click one.** The result appears with a preview. Drag it straight into Mail, Slack or a browser.
3. Need control? **Fine-tune** opens the full tool with every option. Press **⌘K** to find any tool by typing what you want to do.

Every tool screen reads the same way: **1** Add your files, **2** Choose how, **3** Click the button.

Originals are never changed. Everything runs on your Mac.

## Made to be easy

- **Drop Shelf.** Start dragging any file, and a small shelf appears at the right of the screen. Drop the file on it, pick what you want, then drag the result out. You don't need to open the window. Switch it off in Settings.
- **Before and after.** When a job is done, drag a slider to compare the old and new image. New PDFs show every page in a row.
- **Drag, don't type.** Trim and Video to GIF have a filmstrip with two handles. Drag them to pick the part you want.
- **Clear "Done".** Every job ends with how many files are ready, how much smaller they got and where they are.
- **Liquid Glass** on macOS 26 and later. Light and dark mode.

> 🎨 Design spec: [docs/UI-PLAN.md](docs/UI-PLAN.md)

## Download

**[Download One Tool for Mac →](https://markockiadam.github.io/One-Tool/)** (macOS 14 or later, Apple silicon and Intel)

## Run it on your Mac

Requirements: macOS 14+, Xcode 26+, [Homebrew](https://brew.sh).

```bash
git clone https://github.com/MarkockiAdam/One-Tool.git One-Tool
cd One-Tool
make setup   # installs XcodeGen, makes the Xcode project
make open    # then press ⌘R
```

| Guide | For |
|---|---|
| [Set up on your Mac (and an SSD)](docs/SETUP-ON-YOUR-MAC.md) | First-time setup, daily commands, fixes |
| [Put a new version on the website](docs/RELEASING.md) | `make release`: sign, notarize, publish the .dmg |
| [Test like a new user](docs/TESTING-FROM-ZERO.md) | `make reset`, then download and try everything |

## Project layout

- `Packages/OneToolKit`: the engine (no UI). Run its tests with `cd Packages/OneToolKit && swift test`.
- `App/`: the SwiftUI app.
- `scripts/smoke-test.sh`: launches the built app, runs tools on sample files and takes screenshots.
- `.github/workflows/ci.yml`: engine tests, universal build and smoke test (manual only for now).
- `docs/index.html`: the download website (GitHub Pages).
- `Makefile`: short commands; type `make help`.
