# One Tool: product and build plan

**One line:** the Swiss Army knife for the Mac. Every small everyday file job (compress, convert, crop, merge, split, zip) is one drag away. It is fast and native, and it runs **100% on your Mac**, so nothing is uploaded.

---

## 1. Why this can win

Today a student switches between 5 to 10 places for small jobs:

| Job | What people use today | Problem |
|---|---|---|
| Compress or merge a PDF | Smallpdf, iLovePDF (web) | Uploads private files, has daily limits and paywalls |
| HEIC → JPG, resize photos | Preview (hidden menus), random websites | Hard to find, one file at a time |
| Compress a video | HandBrake | Powerful but confusing |
| Open .rar / .7z | Keka, The Unarchiver | Yet another app |
| Split a big file for email or USB | Terminal | Most people can't |

**Our angle:** one beautiful app that does all of this in a single, consistent way:

1. **Drop first.** Drop any file and One Tool suggests what you can do with it.
2. **Private by default.** Nothing leaves your Mac, and photo location data is stripped unless you keep it.
3. **Never destructive.** Originals are never overwritten. Results get clear names, like `photo-compressed.jpg`.
4. **Native and fast.** It uses the Mac's own hardware-accelerated engines: Media Engine for video, ImageIO, and PDFKit.

---

## 2. Technology decision

**Choice: Swift + SwiftUI, on top of Apple's own frameworks. No Rust for now.**

| Option | Verdict | Why |
|---|---|---|
| **Swift + SwiftUI (chosen)** | ✅ | Native look (including macOS 26 Liquid Glass), smallest app, best battery life. It gets direct access to ImageIO, PDFKit, AVFoundation, Vision and Core ML. These are hardware-accelerated and already faster than anything we would write ourselves. |
| Rust core + Swift UI | Later, maybe | Rust adds FFI glue and build complexity. Use it only for a gap Apple doesn't cover, for example lossless PNG optimisation (oxipng, MIT licence). |
| Electron / Tauri / Flutter | ❌ | Not "Mac-native", heavier, and can't integrate as deeply (Finder, Shortcuts, Spotlight). Apple Design Award-level polish needs native code. |

**Minimum macOS:** 14 Sonoma. This covers almost every active Mac and still gets modern SwiftUI. Built with Xcode 26, the app automatically adopts the new macOS 26 design.

### Architecture

```
One-Tool/
├── Packages/OneToolKit/      ← the "engine": no UI, fully unit-tested
│   ├── Images/               convert, compress, resize, crop (ImageIO)
│   ├── PDF/                  merge, split, extract, compress, export (PDFKit)
│   ├── Media/                video compress, audio extract (AVFoundation)
│   ├── Files/                zip/unzip (ditto, libarchive), split/join
│   └── Core/                 safe naming, errors, page ranges, process runner
├── App/                      ← SwiftUI app (screens only, no file logic)
├── project.yml               ← Xcode project definition (XcodeGen)
├── scripts/smoke-test.sh     ← launches the real app and checks it works
└── .github/workflows/ci.yml  ← builds and tests on a real Mac in the cloud
```

All logic lives in the **engine**, which keeps future features cheap. The Finder right-click menu, Shortcuts, Spotlight, the menu bar and a share extension will all call the same tested code.

---

## 3. Design principles (Apple Design Award checklist)

- **One layout for every tool:** header → drop area → options → one big button → results. Learn it once.
- **Smart defaults:** most people should never need to touch the options. For example, image compression defaults to 70% quality and skips files that wouldn't get smaller.
- **Plain language:** "Smaller ↔ Better", not "Q-factor 0.7". "Every N pages", not "chunking".
- **Honest results:** "2.4 MB → 640 KB (−73%)". If nothing can be saved, say so and keep the original.
- **Keyboard and accessibility:** ⌘O to add files, ⌘↩ to run, ⌘F to search tools. VoiceOver labels and Dynamic Type-friendly layouts. Short, clear text throughout (good for dyslexic users too).
- **Native, not themed:** system colours, SF Symbols, sidebar navigation. It should feel like Apple made it.

---

## 4. Roadmap

### Phase 1: Core tools ✅ *(built in this branch, tested on a real Mac in CI)*

| Images | PDF | Video & Audio | Files |
|---|---|---|---|
| Compress images | Merge PDFs (+ images) | Compress video (H.264 / HEVC) | Zip files and folders |
| Convert (HEIC, PNG, JPEG, TIFF, GIF, BMP) | Images → PDF (A4 / Letter / fit) | Extract audio → .m4a | Unzip: zip, 7z, rar, tar.gz… |
| Resize (px or %) + crop to ratio | Split (every page / every N / ranges) | | Split large file (.001, .002…) |
| Crop (drag editor, aspect presets) | Extract pages, compress (3 levels), PDF → images | | Join split files |

### Phase 1b: Screenshots 🟡 *(engine, tests and app written — not yet compiled: CI is blocked, see §6)*

A screenshot manager built into One Tool, in the spirit of Clevershot:

| Feature | How it works (all on-device) |
|---|---|
| **Screenshot Library** | Watches your screenshot folder and shows every screenshot in a searchable grid. Search finds words *inside* the images. |
| **Auto-naming** | New screenshots become `Quarterly Report Q4 (2026-12-06 19.52.05).png`. Uses Apple Intelligence (macOS 26, Apple silicon) when available, otherwise picks the headline from the text on screen and ignores menu bar text. |
| **Mark Up & Redact** | Arrows, boxes, highlights, text, black-box or pixelate redaction. **Find Sensitive Info** hides emails, phone and card numbers (Luhn-checked), IBANs (checksum-checked), IP addresses and API keys automatically. |
| **Copy Text from Image** | OCR in many languages; the text goes straight to the clipboard. |
| **Clean Up Desktop** | Moves screenshots into `Pictures/Screenshots/2026-12/…`, with Undo. Optional: do it automatically for every new screenshot. |
| **Menu bar** | Capture area, window or full screen, see recent screenshots, open the library. Works with ⇧⌘4 too. Keeps running after the window closes; optional launch at login. |

### Phase 1c: More everyday tools 🟡 *(engine, tests and app written. Not yet compiled: CI is blocked, see §6)*

Ideas taken from [Zlurp](https://zlurp.app/) (drop a file on a size like "100 KB") and [xfiles.tech](https://xfiles.tech/) (hundreds of small no-upload tools):

| Tool | What it does |
|---|---|
| **Fit to Size** | Pick a limit (100 KB … 25 MB, or your own). Images, PDFs and videos are made just small enough, at the best quality that fits. |
| **PDF to Text** | Saves all the text as .txt. Scanned pages are read with on-device OCR. |
| **Watermark & Page Numbers** | "DRAFT" across every page and/or "1 / 12" at the bottom. Text stays sharp. |
| **Rotate PDF Pages** | All pages or only some ("2, 5-7"). |
| **Lock / Unlock PDF** | Add a password, or remove one you know (also removes copy/print limits). |
| **Trim Video or Audio** | Keep "1:05 to 2:30". No re-encoding, so it's instant and lossless. |
| **Video to GIF** | Up to 20 s, 10 or 15 fps, 3 sizes. |
| **QR codes** | Make one (link, text, Wi-Fi) or read QR codes and barcodes from any image. |
| **File checksum** | SHA-256 / SHA-1 / MD5, with "matches ✅ / doesn't match ❌" against a pasted value. |

Also in Phase 1: the home screen with "drop anything → suggested tools", tool search, batch processing (4 images at once), progress bars, "Show in Finder", and choosing an output folder.

### Phase 2: "Everywhere" (makes it a daily habit)
- **Screenshots, round 2:** scrolling capture (stitch a long page into one image), pin a screenshot on top of all windows, global hotkeys, "AI bug report" (Apple Intelligence describes what's on screen), screen recording to GIF/MP4.
- **Finder right-click menu** (Quick Actions): "Compress with One Tool", "Convert to JPG", "Merge into PDF".
- **Shortcuts + Spotlight (App Intents):** on macOS 26, users can run "Compress PDF" straight from Spotlight.
- **Menu bar mini-window:** a drop target that's always one click away.
- Drop onto the Dock icon, "Open With → One Tool", and a Settings window.
- **UI redesign:** see [UI-PLAN.md](UI-PLAN.md). It includes the floating **Drop Shelf** (drop a file on "100 KB", "PDF" or "JPG" without opening the app), a command palette and before/after previews.
- ✅ PDF page editor with thumbnails: reorder, rotate, delete. ✅ Sign a PDF. ✅ Redact a PDF. Still to do: make scanned PDFs searchable.
- **Documents:** Word / Markdown / web page → PDF, CSV ↔ JSON / Excel.
- **Text from any area of the screen** (OCR on a screen selection).
- **Remove background** from photos (Vision, on-device).
- ✅ Video → GIF, batch rename, find duplicates, file checksum (SHA-256).

### Phase 3: "Hidden Mac superpowers" (the Overload-style utilities)
Keep Mac awake, show hidden files, clipboard history, colour picker, screen ruler, word and character counter, text case converter, focus timer (Pomodoro), eject all disks, clean up the desktop.

### Phase 4: On-device AI (Pro)
Built on Apple's Foundation Models framework (macOS 26, free, private): summarise a PDF, auto-name scanned files, "explain this slide". Plus Core ML image upscaling.

---

## 5. Business plan (target: $10k/month)

**Model:** free app with the most common tools, plus **One Tool Pro**:
- Free: compress, convert and merge, with small batch limits.
- Pro: unlimited batches, Finder and Shortcuts integration, OCR, background removal, Fit to size, and the AI features.
- Price: **$24.99 one-time**, or **$2.99/month**. Student discount: 50% off with a .edu email.

**The maths:** $10k/month ≈ 450 Pro sales a month at ~$22 net, or ~3,600 subscribers. Setapp revenue adds on top.

**Distribution (in this order):**
1. **Direct download** (notarised DMG, with Paddle or Lemon Squeezy for payments, and Sparkle for updates). Fastest to ship, keeps ~95% of revenue, and has no sandbox limits.
2. **Setapp:** a curated Mac app subscription. It is a natural fit for utilities and brings steady income.
3. **Mac App Store:** for discovery. Requires App Sandbox, so add a "choose output folder" flow. The engine is already structured for this.

**Marketing:** short videos ("5 Mac tricks your uni won't tell you"), Product Hunt launch, r/macapps, student ambassadors at universities (start with your WISE network and think tank), and SEO pages that capture searches like "compress PDF without uploading" or "HEIC to JPG Mac".

**Your story is a marketing asset:** a Swift Student Challenge 2026 winner building the Mac utility students actually need. Lead with it.

---

## 6. How quality is guaranteed while you're away from a Mac

Every push to GitHub runs on a **real Mac in the cloud** (free for public repos):

1. **Engine tests:** 50+ automated tests that create real images, PDFs, videos and archives, run every tool, and check the results. For example: "after an EXIF rotation, the red corner is in the right place"; "GPS data is removed"; "split then join gives identical bytes".
2. **App build:** a universal (Apple Silicon + Intel) Release build.
3. **UI smoke test:** launches the actual app, loads sample files into tools, presses Run automatically, confirms the output files exist, and takes screenshots.
4. **Downloadable app:** the built `OneTool.zip` is attached to every CI run.

To run it on your Mac: `brew install xcodegen && xcodegen generate && open OneTool.xcodeproj`, then press ⌘R.

---

> ⚠️ **Status (8 Dec 2026):** GitHub refuses to start Actions jobs with *"your account is locked due to a billing issue."* Fix it under GitHub → Settings → Billing and plans, then re-run the latest CI run. Until then, the Screenshots tools (Phase 1b) and the new tools (Phase 1c) have not been compiled.

## 7. Decisions needed from you

1. **Name and brand:** keep "One Tool"? Then design the app icon (the most important design asset).
2. **Apple Developer Program** ($99/year): needed for notarised downloads and the App Store.
3. **Distribution order:** direct + Setapp first (recommended), or App Store first?
4. **Phase 2 priority:** I recommend Finder right-click + Fit to size + OCR first. They have the highest "wow" for students.
