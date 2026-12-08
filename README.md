# One Tool

**Everyday file tools for Mac, in one beautiful app.** Compress, convert, crop, merge, split and zip, all on-device. Nothing is uploaded.

> 📋 Product and build plan: [docs/PLAN.md](docs/PLAN.md)

| Home | Compress images |
|---|---|
| ![Home](docs/screenshots/home.jpg) | ![Compress](docs/screenshots/compress-images.jpg) |
| **Merge PDFs** | **Crop** |
| ![Merge](docs/screenshots/merge-pdf.jpg) | ![Crop](docs/screenshots/crop.jpg) |

*Screenshots are from an earlier version, before the redesign.*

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

Originals are never changed. Everything runs on your Mac.

> 🎨 Design spec: [docs/UI-PLAN.md](docs/UI-PLAN.md)

## Download

**[Download One Tool for Mac →](https://markockiadam.github.io/one-tool/)** (macOS 14 or later, Apple silicon and Intel)

## Run it on your Mac

Requirements: macOS 14+, Xcode 26+, [Homebrew](https://brew.sh).

```bash
git clone -b claude/sleepy-cori-203an5 https://github.com/markockiadam/one-tool.git One-Tool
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
