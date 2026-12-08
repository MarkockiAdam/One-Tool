# One Tool

**Everyday file tools for Mac, in one beautiful app.** Compress, convert, crop, merge, split and zip, all on-device. Nothing is uploaded.

> 📋 Product and build plan: [docs/PLAN.md](docs/PLAN.md)

| Home | Compress images |
|---|---|
| ![Home](docs/screenshots/home.jpg) | ![Compress](docs/screenshots/compress-images.jpg) |
| **Merge PDFs** | **Crop** |
| ![Merge](docs/screenshots/merge-pdf.jpg) | ![Crop](docs/screenshots/crop.jpg) |

*Screenshots are captured automatically by CI from the real app running on macOS.*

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

## Run it on your Mac

Requirements: macOS 14+, Xcode 16+.

```bash
brew install xcodegen
xcodegen generate
open OneTool.xcodeproj   # then press ⌘R
```

Or download the built app: open the latest run under **Actions → CI** and download the **OneTool-app** artifact. It is ad-hoc signed, so the first time you open it, right-click → Open. The app is called **One Tool**.

## Project layout

- `Packages/OneToolKit`: the engine (no UI). Run its tests with `cd Packages/OneToolKit && swift test`.
- `App/`: the SwiftUI app.
- `scripts/smoke-test.sh`: launches the built app, runs tools on sample files and takes screenshots.
- `.github/workflows/ci.yml`: runs engine tests, builds a universal app and runs the smoke test on every push.
