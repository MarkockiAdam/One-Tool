<p align="center">
  <img src="docs/icon.png" width="128" height="128" alt="One Tool icon">
</p>

<h1 align="center">One Tool</h1>

<p align="center">
  <strong>Free and open-source file tools for Mac, in one beautiful app.</strong><br>
  Compress, convert, crop, merge, split and zip, all on your Mac. Nothing is uploaded.
</p>

<p align="center">
  <a href="https://markockiadam.github.io/One-Tool/"><strong>Download for Mac</strong></a> ·
  <a href="#how-it-works">How it works</a> ·
  <a href="https://markockiadam.github.io/One-Tool/guides/">Docs</a> ·
  <a href="#open-source">Open source</a> ·
  <a href="https://give-feedback-to-adam.canny.io/one-tool">Give feedback</a> ·
  <a href="CONTRIBUTING.md">Contribute</a>
</p>

<p align="center">
  <a href="https://github.com/MarkockiAdam/One-Tool/releases/latest"><img alt="Latest release" src="https://img.shields.io/github/v/release/MarkockiAdam/One-Tool?label=release&color=3F7A64"></a>
  <img alt="macOS 14 or later" src="https://img.shields.io/badge/macOS-14%2B-2E4039">
  <img alt="Swift" src="https://img.shields.io/badge/Swift-SwiftUI-2E4039">
  <a href="LICENSE"><img alt="MIT License" src="https://img.shields.io/github/license/MarkockiAdam/One-Tool?color=3F7A64"></a>
</p>

<p align="center">
  <a href="https://markockiadam.github.io/One-Tool/#film"><img src="docs/film/readme.webp" width="800" alt="Play the video: One Tool in 48 seconds"></a><br>
  <sub><b>One day on a Mac, in 48 seconds.</b> Click the picture to watch it on the website.</sub>
</p>

| Home | Compress Images | Merge PDFs |
|---|---|---|
| ![Home](docs/screenshots/home-light.webp#gh-light-mode-only)![Home](docs/screenshots/home-dark.webp#gh-dark-mode-only) | ![Compress Images](docs/screenshots/compress-light.webp#gh-light-mode-only)![Compress Images](docs/screenshots/compress-dark.webp#gh-dark-mode-only) | ![Merge PDFs](docs/screenshots/merge-light.webp#gh-light-mode-only)![Merge PDFs](docs/screenshots/merge-dark.webp#gh-dark-mode-only) |

## Tools

| Category | Tools |
|---|---|
| **Screenshots** | Library with text search · Auto-naming · Mark Up & Redact · Screenshot background · Copy Text · Clean Up Desktop · Menu bar capture |
| **Images** | Compress · Convert (HEIC, AVIF…) · Resize · Crop · Rotate & flip · Remove background · Remove location & info · Blur faces · Watermark · Images→GIF · Join |
| **PDF** | Merge · Images→PDF · Organize pages · Sign · Redact · Split · Compress · PDF→Images · PDF→Text (reads scans) · Watermark & page numbers · Rotate · Lock with password · Unlock |
| **Video & Audio** | Compress video · Trim video or audio · Video→GIF · Extract audio · Transcribe speech to text · Download video from a YouTube link |
| **Files** | Fit to Size (e.g. under 100 KB or 25 MB) · Batch rename · Find duplicates · Zip · Unzip (zip/7z/rar/tar) · Split large file · Join parts |
| **Utilities** | Make QR code (link, text, Wi-Fi) · Read QR & barcodes · File checksum (SHA-256, SHA-1, MD5) |

## How it works

1. **Drop files on Home.** One Tool sees what they are and offers the few jobs that make sense: *Make smaller*, *Under 1 MB*, *Combine into PDF*, *Copy text*…
2. **Click one.** The result appears with a preview. Drag it straight into Mail, Slack or a browser.
3. Need control? **Fine-tune** opens the full tool with every option. Press **⌘K** to find any tool by typing what you want to do.

Every tool screen reads the same way: **1** Add your files, **2** Choose how, **3** Click the button.

What is inside your originals never changes. Everything runs on your Mac.

## Made to be easy

- **Drop Shelf.** Start dragging any file, and a small shelf appears at the right of the screen. Drop the file on it, pick what you want, then drag the result out. You don't need to open the window. Hold **Shift** while dragging and the **Quick Wheel** opens right under your mouse: drop on a choice and it runs. Switch both off in Settings.
- **Before and after.** When a job is done, drag a slider to compare the old and new image. New PDFs show every page in a row.
- **Drag, don't type.** Trim and Video to GIF have a filmstrip with two handles. Drag them to pick the part you want.
- **Clear "Done".** Every job ends with how many files are ready, how much smaller they got and where they are.
- **Right-click any file in Finder**, choose Open With → One Tool, and it opens with the jobs that fit. On Home, press **⌘1 to ⌘6** to run a job without the mouse.
- **Works with AI apps.** Claude and other AI apps can use One Tool's tools through MCP. See [Use One Tool from AI apps](docs/AI-APPS.md).
- **Liquid Glass** on macOS 26 and later. Light and dark mode.

## Download

**[Download One Tool for Mac →](https://markockiadam.github.io/One-Tool/)**

- macOS 14 or later, Apple silicon and Intel.
- Signed and notarized by Apple, so it opens with no warning.
- See what's new in the [changelog](CHANGELOG.md).

## Privacy

- Every tool runs on your Mac. Your files are never uploaded.
- No accounts, no tracking, no ads.
- What is inside your original files never changes. Batch Rename changes names (with Undo), and Find Duplicates moves the copies you tick to the Bin.
- It is open source, so you can read the code and check all of this yourself.

## Open source

One Tool is free and open source under the [MIT licence](LICENSE).

1. **Read it.** Every line of the app is here, so anyone can check what it does with your files.
2. **Build it.** Follow the steps below to run your own copy from the code.
3. **Change it.** Fork it, fix it or add a tool. Pull requests are welcome.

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
| [Use One Tool from AI apps](docs/AI-APPS.md) | Set up MCP for Claude and other AI apps |
| [Product plan](docs/PLAN.md) and [design spec](docs/UI-PLAN.md) | What One Tool is for, and how it looks |

## Project layout

- `Packages/OneToolKit`: the engine (no UI). Run its tests with `cd Packages/OneToolKit && swift test`.
- `App/`: the SwiftUI app.
- `scripts/smoke-test.sh`: launches the built app, runs tools on sample files and takes screenshots.
- `.github/workflows/ci.yml`: engine tests, universal build and smoke test (manual only for now).
- `docs/index.html`: the download website (GitHub Pages).
- `Makefile`: short commands; type `make help`.

## Contributing

Bug reports, ideas and pull requests are welcome. To share an idea or ask for a new tool, use the [feedback board](https://give-feedback-to-adam.canny.io/one-tool). Start with [CONTRIBUTING.md](CONTRIBUTING.md). Please follow the [code of conduct](CODE_OF_CONDUCT.md). To report a security problem, see [SECURITY.md](SECURITY.md).

## License

[MIT](LICENSE) © 2026 Adam Markocki

Download Video uses [yt-dlp](https://github.com/yt-dlp/yt-dlp) (public domain, The Unlicense), which ships inside the app. `make build` gets it into `Vendor/` with `scripts/fetch-yt-dlp.sh`, and checks it against yt-dlp's own checksum.
