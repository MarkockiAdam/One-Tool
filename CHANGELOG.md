# Changelog

Every release, newest first. Versions follow [Semantic Versioning](https://semver.org).

## [Unreleased]

### Added

- **Feedback button:** a small button at the bottom of the sidebar opens the feedback board.

## [0.3.0] - 2026-12-12

### Added

- **Organize PDF:** see every page. Move, turn or delete pages, then save a new PDF.
- **Sign PDF:** draw or type your signature and put it on any page.
- **Redact PDF:** black out words, private details or any area. Each page becomes a picture, so nothing hidden is left to copy.
- **Batch Rename:** give many files new names at once: a name and number, swapped words, added words or the date. With Undo.
- **Find Duplicates:** find files that are exactly the same, and move the extra copies to the Bin.
- **Join Images:** put images side by side, or stack screenshots into one long picture.
- **Remove Background:** cut the person, pet or object out of a photo. You get a see-through PNG.
- **Remove Location & Info:** remove where and when a photo was taken, and the camera, before you share it. No quality loss.
- **Screenshot Background:** put a screenshot on a colour background with space, soft corners and a shadow.
- **Download Video:** paste a YouTube link and save the video (up to 1080p) or just its sound. It uses the yt-dlp helper inside the app. This is the only tool that needs the internet.
- **Four new image tools:** Rotate & Flip, Blur Faces (finds every face and pixelates it), Watermark Images (your words on many images at once) and Images to GIF.
- **Transcribe Speech:** turn what people say in a recording or video into a text file. Works without the internet.
- **Open With from Finder:** right-click any file, choose Open With → One Tool, and it opens on Home with the jobs that fit.
- **Number keys on Home:** press ⌘1 to ⌘6 to run a quick action.
- **AVIF** in Convert Images.
- **Quick Wheel:** hold Shift while dragging a file, and the choices open right under your mouse. Drop on one and it runs.
- **Drop Shelf:** send files with AirDrop, or copy their path.
- AI apps can use Remove Background and Remove Location & Info too.
- **Give feedback:** Help → Give Feedback or Ask for a Tool opens the feedback board.

## [0.2.2] - 2026-12-09

### Added

- **AI apps (MCP):** Claude and other AI apps can use 7 of One Tool's tools on your Mac. Click Settings → AI apps → Copy Setup for AI Apps. See [docs/AI-APPS.md](docs/AI-APPS.md).

## [0.2.1] - 2026-12-08

### Changed

- The window has one fixed size, 1200 × 780. It can't be resized or made full screen, so every screen always looks right.
- The sidebar has a fixed width, and long tool names fit.

## [0.2.0] - 2026-12-08

### Added

- **Install window:** the `.dmg` opens to a themed window. Drag One Tool onto Applications.
- **New Welcome:** 5 pages. A small moving example, what each group of tools helps with, and time savers.
- **Set up page:** macOS permissions are asked here, with the reason next to each one.

### Changed

- One Tool no longer asks for the screenshot folder on first launch before you see why.

## [0.1.0] - 2026-12-08

The first release.

### Added

- 30 tools for images, PDF, video, audio, archives, screenshots and QR codes. Everything runs on your Mac.
- **Home:** drop files, then pick what you want. Up to 6 quick actions for the kinds of file you dropped.
- **Guided steps** on every tool: 1 Add your files, 2 Choose how, 3 Click the button.
- **Drop Shelf:** start dragging a file, and a small shelf appears at the edge of the screen.
- **Before and after:** compare images with a slider. New PDFs show every page.
- **Video scrubber:** pick part of a video by dragging two handles.
- **Liquid Glass** on macOS 26 and later. Light and dark mode.
- Menu bar icon that gives new screenshots clear names.
- ⌘K to find any tool by typing.
- A 3-page Welcome on first launch.

[0.3.0]: https://github.com/MarkockiAdam/One-Tool/releases/tag/v0.3.0
[0.2.2]: https://github.com/MarkockiAdam/One-Tool/releases/tag/v0.2.2
[0.2.1]: https://github.com/MarkockiAdam/One-Tool/releases/tag/v0.2.1
[0.2.0]: https://github.com/MarkockiAdam/One-Tool/releases/tag/v0.2.0
[0.1.0]: https://github.com/MarkockiAdam/One-Tool/releases/tag/v0.1.0
