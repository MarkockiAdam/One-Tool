# One Tool: UI improvement plan

**Goal:** make One Tool feel like Apple built it, and make every job take **one drag and one click**.

One Tool now has **30 tools**. The current layout was designed for 15, so it needs to grow up.

---

## 1. What's wrong today (from the CI screenshots)

| Problem | Where | Why it matters |
|---|---|---|
| The sidebar is a long scrolling list of 30 tools | Every screen | Hard to scan. Students won't find "Fit to Size" or "Lock PDF". |
| The home screen is mostly a wall of 30 cards | Home | The drop zone, the best part, is small and easy to miss. |
| The file list shows generic icons, not thumbnails | Tool screens | You can't see *which* photo or page you're working on. |
| Options, the button and the results are stacked in one tall column | Tool screens | The **Compress** button and the results often sit below the fold. |
| Results are text only | Results | No preview, and you can't drag the result straight into Mail or Moodle. |
| The title appears twice (window title + big header) | Tool screens | Wastes the most valuable space. |
| There's no Settings window, no welcome screen and no favourites | App-wide | Every user gets the same app, and first-time users get no guidance. |

---

## 2. The new design: 8 changes

### ① Home becomes "Drop anything" *(biggest impact)*
- A **large drop area** fills the top half, with a soft animated outline when a file is dragged over it.
- After a drop, show **action tiles for that file**, the way Zlurp does: `100 KB` · `PDF` · `JPG` · `Compress` · `Zip`. One click runs it immediately with smart defaults.
- Under the drop area: **Recent results** (thumbnails you can drag out) and **Favourites** (tools you pinned).
- A small line at the bottom builds trust and pride: *"You've saved 1.2 GB. Nothing was uploaded."*

### ② The sidebar: favourites first, folded categories
- On top: **Home**, then **Favourites** (right-click any tool → *Pin*).
- Below that: the 6 categories as **folding sections**, each showing its count ("PDF · 10"). Only the category you're in is open.
- **⌘K command palette:** type "pdf 10mb" or "heic jpg" and press ↩. It is the fastest way for power users and keyboard users.

### ③ The tool screen: two panes instead of one long column
```
┌──────────── Tool: Fit to Size ─────────────────────────────┐
│  FILES (thumbnails)              │  OPTIONS (inspector)    │
│  ┌────┐ ┌────┐ ┌────┐            │  Must be under: [10 MB] │
│  │ 🖼 │ │ 📄 │ │ 🎬 │  + Add     │  ☐ Custom size          │
│  └────┘ └────┘ └────┘            │                          │
│  photo.jpg  essay.pdf  clip.mov  │  Save to: Same folder    │
│                                  │                          │
├──────────────────────────────────┴──────────────────────────┤
│  3 files · 48 MB                      [ Make Smaller  ⌘↩ ]  │  ← always visible
└─────────────────────────────────────────────────────────────┘
```
- **Real thumbnails** for every file, from Quick Look (`QLThumbnailGenerator`).
- The **options sit in an inspector on the right**, so they never push the button down.
- The **run bar is pinned to the bottom**, so the button is always visible.
- After a run, each thumbnail flips to show its **result**: a size badge (`−73%`), a ✅, and a **drag handle**. Drag the result straight into Mail, Messages, Moodle or Finder.

### ④ Before / after preview
- **Images:** a draggable split slider (original | compressed) with the new file size, live as you move the quality slider.
- **PDFs:** a page strip. This is where Rotate and the page editor will live.
- **Video:** a scrubber with start/end handles for Trim and GIF, so nobody has to type "1:23".

### ⑤ The Drop Shelf *(the "wow" feature, inspired by Zlurp's corner icon)*
- Drag any file toward the **menu bar icon** or a **screen corner** and a small glass panel appears with 6 big targets: `100 KB` · `1 MB` · `PDF` · `JPG` · `Zip` · `Text`.
- Drop on one and the result appears next to the original. There's no window and no clicks.
- The targets can be customised in Settings.

### ⑥ A visual language that feels native
- **macOS 26 Liquid Glass:** use `.glassEffect()` for the run bar, the Drop Shelf and the palette (guarded with `if #available(macOS 26, *)`). Use `.regularMaterial` on macOS 14 and 15.
- **Category colour = the icon tile colour** everywhere: sidebar, home and tool header. This is already started; we'll make it consistent.
- **One spacing scale** (4 / 8 / 12 / 20 / 28 pt) and **one corner radius** (12 pt cards, 8 pt controls).
- **SF Symbols with effects:** `.symbolEffect(.bounce)` on ✅ when a job finishes, and the drop arrow pulses while dragging. Turned off with *Reduce Motion*.
- **Dark mode** checked on every screen (CI will screenshot both).

### ⑦ Easy to read for everyone (dyslexia-friendly by design)
- Short labels (2–4 words) and one idea per line. Keep the plain-language rule already in the plan.
- Text is left-aligned, never italic, and never all caps (except watermark examples). Line length is under 70 characters.
- High contrast: secondary text is at least 4.5:1 (some current grey captions fail this; fix them).
- Supports **larger text** (Settings → Accessibility → Text size) with no clipping.
- **VoiceOver:** every thumbnail, tile and button has a label; results are announced when a job finishes.
- Every action has a **keyboard shortcut**: ⌘O add, ⌘↩ run, ⌘K palette, ⌘, Settings, ⌘⇧R show the result in Finder.

### ⑧ Welcome, Settings and finishing touches
- **Welcome (3 short screens):** "Drop anything" → "Nothing is uploaded" → "Turn on the menu bar helper". Skippable, shown once.
- **Settings window (⌘,):**
  - default save folder;
  - what happens after a run (show in Finder / open / nothing);
  - file name style (`photo-compressed.jpg` or `photo (small).jpg`);
  - Drop Shelf targets;
  - screenshot options;
  - launch at login.
- **Saved presets:** "Moodle upload = PDF under 10 MB". Shown as a tile on Home.
- **Notifications** when a long job (video) finishes while you're in another app. **Progress on the Dock icon.**
- **App icon:** the most important single design asset. Suggested direction: a rounded glass tile with a single bold multi-tool glyph in the 6 category colours.

---

## 3. Build order

| Step | What | Size | Why first |
|---|---|---|---|
| **U1** | Two-pane tool screen + pinned run bar + thumbnails + drag-out results | Medium | Fixes the biggest daily annoyance on every tool. |
| **U2** | New Home (big drop area, action tiles, recents, favourites) + folding sidebar | Medium | First impression; makes 30 tools feel simple. |
| **U3** | ⌘K palette + Settings window + Welcome | Small–medium | Polish that reviewers and power users notice. |
| **U4** | Before/after previews + video scrubber | Medium | The "Apple Design Award" moments. |
| **U5** | Drop Shelf (floating panel) + presets | Medium | The feature people tell friends about. Great for launch videos. |
| **U6** | Liquid Glass pass, dark mode, accessibility audit, app icon | Small | Finishing pass before launch. |

## 4. How we'll know it works

1. **CI screenshots** of every screen in light *and* dark mode, at normal and large text sizes.
2. **Smoke tests** keep running every tool automatically (they already cover 24 cases).
3. **5-student test:** ask "make this PDF small enough for Moodle" and time it. **Target: under 10 seconds** with no help.
4. An accessibility audit with VoiceOver and Accessibility Inspector before launch.

---

## 5. What we learned from the reference apps

- **[Zlurp](https://zlurp.app/):** its best idea is *drop the file on the result you want* ("100 KB", "MP4"). This is the model for the Home action tiles and the Drop Shelf.
- **[xfiles.tech](https://xfiles.tech/):** hundreds of tools stay findable because of **clear categories + search + a constant "no upload" promise**. This is the model for the folding sidebar, the ⌘K palette and the "nothing was uploaded" line.
- **[Clevershot](https://clevershot.app/):** it lives in the **menu bar** and works without opening a window. The Drop Shelf extends that idea from screenshots to every file.
