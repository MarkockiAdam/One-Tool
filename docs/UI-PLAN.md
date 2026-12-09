# One Tool: design spec

> **The one rule:** a person arrives with a file and a goal ("make this small enough for Moodle").
> One Tool should get them there with **one drop and one click**, and stay out of the way.

Status: ✅ = built, compiled and checked on a Mac · ⏭ = next.

---

## 1. Principles (Apple's, applied to One Tool)

| Principle | What it means here |
|---|---|
| **Clarity** | One goal per screen. One primary button. Plain words: "Make smaller", not "Optimise". |
| **Deference** | The user's files are the content, so show **real thumbnails**. Chrome is quiet: hairlines instead of boxes, monochrome icons, one accent colour. |
| **Depth** | Home → tool → result. You always know where you are; the sidebar never moves. |
| **Direct manipulation** | Drop files in and **drag results out** (to Mail, Messages, Finder). |
| **Feedback** | Live progress in the bottom bar, then honest results: "6.4 MB → 2.7 MB (−58%)". |
| **Forgiveness** | Originals are never touched. Every result can be shown, opened or moved to the Bin. |
| **Simplicity** | Smart defaults first. Options are visible but never required. |

### Inspiration
- **The reference screenshot** (SANROK): a warm paper sidebar with a folding tree, generous whitespace, a regular-weight headline with a small eyebrow above it, a hairline "meta row" (Date | Type | Version), and a dark primary button with a quiet outline button beside it.
- **[Zlurp](https://zlurp.app/):** drop a file *on the result you want* ("100 KB", "PDF"). This became the Home **quick actions**.
- **[xfiles.tech](https://xfiles.tech/):** many tools stay findable with clear groups, search, and a constant "no upload" promise.

---

## 2. Visual language ✅ (`App/Design/Theme.swift`)

**Colours: paper and ink, plus one green.** Every colour adapts to light and dark mode.

| Token | Light | Dark | Used for |
|---|---|---|---|
| `canvas` | #F7F5F1 | #1A1F1D | main content background |
| `panel` | #EFECE6 | #212826 | sidebar, bottom bar |
| `surface` | #FFFFFF | #252C2A | tiles, rows |
| `well` | #F1EEE8 | #1F2523 | drop areas, search field |
| `hairline` | ink 9% | white 10% | every divider (no heavy boxes) |
| `ink` / `secondaryInk` | #1E2321 / #5C6460 | #E9EDEA / #A2ACA7 | text (secondary passes 4.5:1 contrast) |
| `accent` | #2E4039 | #D3E2DA | the primary button (dark on paper, light on dark) |
| `highlight` | #3F7A64 | #86C2A8 | focus, drop target, progress, success |

- **Type:** SF Pro. Page titles are 30 pt *regular* (calm, not shouty), with a 12 pt eyebrow above (icon + category). Body text is 13–14 pt with extra line spacing. No italics, no ALL CAPS, left-aligned (dyslexia-friendly).
- **Spacing:** 4 · 8 · 12 · 20 · 28 · 40 pt. **Corners:** 8 pt for controls, 12 pt for tiles, 18 pt for the drop stage.
- **Icons:** monochrome SF Symbols. Category colour appears only as a small tint on tool icons.
- **Buttons:**
  - **Primary:** filled ink, used once per screen.
  - **Quiet:** an outline, for secondary actions.
  - **Links:** for "Show in Finder".

---

## 3. Structure

```
┌─ Sidebar (paper) ─────┬─ Content (canvas) ────────────────────────────┐
│ ◎ One Tool            │  eyebrow                                      │
│ Private file tools…   │  Big calm title                               │
│ [🔍 Find a tool  ⌘K]  │  one-line explanation                         │
│                       │                                               │
│ ⌂ Home                │  ┌──────── drop stage / files ─────────────┐  │
│ ★ Favourites          │  │   thumbnails of YOUR files              │  │
│ ▾ Screenshots         │  └─────────────────────────────────────────┘  │
│ ▸ Images        4     │  Options (hairline section)                   │
│ ▸ PDF          10     │  Results (thumbnail rows, drag out)           │
│ ▸ Video & Audio 4     │                                               │
│ ▸ Files         5     ├───────────────────────────────────────────────┤
│ ▸ Utilities     3     │ 2 files · 7.9 MB   Save to ▾   [ Compress ⌘↩] │ ← always visible
│ ⚙︎             ◐      │                                               │
└───────────────────────┴───────────────────────────────────────────────┘
```

### 3.1 Sidebar ✅
- A header with the app mark and a one-line promise ("Private file tools. Nothing leaves your Mac.").
- A search field. **⌘K** opens the command palette from anywhere.
- **Home**, **Favourites** (right-click any tool → *Add to Favourites*), and the 6 categories as **folding sections** with tool counts. The folding state is remembered.
- Monochrome icons and a warm paper background.
- Footer: Settings (⚙︎) and Appearance (◐ System / Light / Dark).

### 3.2 Home: "What do you need to do?" ✅
1. **The drop stage** is the hero. When idle it says "Drop files here" with *Choose Files…* (⌘O).
2. **After a drop, it shows quick actions for those exact files**, each with a one-click outcome:
   - **Images:** Make smaller · Under 1 MB · Convert to JPG (or PNG) · Make a PDF · Copy text · Zip
   - **PDFs:** Make smaller · Under 10 MB · Combine (several) or Add page numbers (one) · Get text · Save pages as images · Zip
   - **Videos:** Make smaller · Under 25 MB · Make a GIF · Get the audio · Zip
   - **Archives:** Extract · **Mixed:** Combine into one PDF · Zip · **Anything else:** Zip

   Results appear right there in the stage, ready to drag out. "**More tools for these files**" opens the full tool with the files already loaded, for fine control.
3. **Recent results:** thumbnails you can drag straight into an email.
4. **Popular tools:** 6 quiet rows. All 30 are in the sidebar.
5. **A meta row footer:** `Tools 30 | Space saved 1.2 GB | Files uploaded None`.

### 3.3 Tool screen ✅ (shared by all 33 tools)
- Eyebrow (category) → title → one-line explanation.
- **Files:** a drop well when empty. With files, it shows a **thumbnail grid** (Quick Look thumbnails), or a reorderable list for Merge and Images to PDF, where order matters.
- **Options:** a hairline-separated section, never a heavy box.
- **Results:** rows with a thumbnail, the size change, *Show in Finder*, and **drag to share**. The context menu has Open, Show in Finder and Move to Bin.
- **A bottom bar that is always visible:** summary · *Save to* · progress · the one primary button (⌘↩).

### 3.4 Command palette ✅ (⌘K)
Type "pdf small" or "heic" and press ↩. Use ↑ and ↓ to move and Esc to close. With no query it shows favourites and popular tools.

### 3.5 Settings ✅ (⌘,)
- Appearance.
- What happens when a job finishes (nothing / show in Finder).
- Default save folder.
- Menu bar icon.
- Open at login.
- Clear recent results.

---

## 4. Accessibility ✅
- Text colours meet 4.5:1 contrast. Layouts work with larger text.
- Every control has a VoiceOver label. Thumbnails are decorative and labelled by their file name.
- Every key action has a keyboard shortcut: ⌘O add, ⌘↩ run, ⌘K find, ⌘0 Home, ⌘, Settings.
- Hover states never carry the only meaning. Motion is limited to short fades and respects *Reduce Motion*.

### 3.6 Welcome ✅ (`App/Views/WelcomeView.swift`)
Five short pages on first launch. Reopen from **Help → Welcome to One Tool**.
1. **One app for every file job:** the promise (Private, Safe, Fast, Free).
2. **Drop, then click:** a tiny moving example (a photo drops in, Make smaller is picked, a 74% smaller copy comes out), then 3 numbered steps. With *Reduce Motion* on, the example stands still.
3. **Help for everyday files:** the 6 groups, each with its tool count and one line on how it helps.
4. **Get there faster:** ⌘K, and switches for the Drop Shelf and the menu bar icon.
5. **Two quick choices (Set up):** the permissions, each with its reason next to it.
   - *Name your screenshots:* **Allow** reads the screenshot folder, so macOS asks right then. It shows a tick, or **Open Settings** if refused.
   - *Capture from the menu bar:* optional Screen Recording.
   - *Open at login:* optional switch.

**Skip** jumps to Set up, so nobody misses it. On first launch the screenshot watcher does not start until Welcome is done, so no macOS prompt appears without a reason. **Start using One Tool** asks for the folder if it was not asked yet.
The usage text macOS shows is set in `project.yml` (`NSDesktopFolderUsageDescription` and friends).

### 3.16 One window size ✅ (`MainWindow` in `App/OneToolApp.swift`)
The main window is always 1200 × 780: big and easy to read. It can't be resized, and full screen is off (the green button is greyed out).
On a screen too small for it, the window shrinks just enough to fit.
The sidebar is fixed at 270 pt. The main column (`Theme.contentWidth`, 930 pt with margins) fills the rest evenly.

### 3.15 Installer window ✅ (`scripts/make-dmg.sh`)
The `.dmg` opens to a 660 × 400 window on paper: the mark, "Install One Tool", the app on the left, an arrow, and Applications on the right. `scripts/make-dmg-background.swift` draws the picture (1x and 2x). The release script uses it.

### 3.7 App icon ✅ (`scripts/make-icon.swift`)
Four paper tiles on ink green. The top-left tile is lit in the accent green: one tool for the job.
The sidebar mark and the website use the same design. To change it, edit the script and run `swift scripts/make-icon.swift`.

### 3.8 Polish pass ✅ (December 2026)
All 28 screens were checked in light and dark mode. Fixed:
- **The bottom bar was cut off on every tool.** The sidebar refused to shrink, so the window content was 55 pt taller than the window. The main button and the sidebar footer are visible again.
- **One green everywhere.** The app's accent colour (`AccentColor`) and `Theme.control` (#3F7A64) replace system blue in the sidebar selection, links, toggles and segmented controls. White text on it passes contrast in both modes.
- **Text links** use `TextLinkStyle` (accent green, underline on hover).
- **Drop-down menus** show their text in ink, not green.
- **Selected sidebar rows** keep their icon (it turns white).
- **Make QR, Clean Up Desktop and Screenshot Library** now use the shared `ToolPage` layout: same margins, hairline sections instead of boxes, one primary button in the bottom bar.
- **No repeats:** the file count shows once (bottom bar), result rows don't repeat the file name, and tools that make no files hide "Save to".
- **Home chips** wrap to fit full tool names (`FlowLayout`) instead of cutting them off.

### 3.9 Sidebar refresh ✅
- **Header:** one line, the app mark and the name. The promise moved to the footer.
- **Footer:** "Nothing is uploaded" (with a lock), then Appearance and Settings as quiet icons.
- **Group counts** show only when a group is folded away.
- **Icons:** all outline, no filled locks. Trim uses scissors, Split PDF a split page.
- **The open tool stays in view:** opening a tool from Home or ⌘K scrolls the sidebar to it (and unfolds its group).
- Settings: buttons in ink, and the window is tall enough for every row.

### 3.10 Guided steps ✅
- **The sidebar always stays open.** There is no hide button and no View › Hide Sidebar. Dragging it shut springs it back.
- **Tool screens read 1 → 2 → 3:** "Add your files", "Choose how", "Click <action>". Each step gets a tick when it is done. Later steps are faint until you add files, with one line saying what will happen there.
- **Click anywhere to add files:** every empty drop well is one big button. It lights up on hover.
- **A clear "Done" banner:** a tick, how many files are ready, how much smaller (for size tools), where they were saved, and one Show in Finder button.
- **Home shows a step trail:** Add a file → Pick what you want → Get your new file. The current step is in ink; done steps get a tick.

### 3.11 Before/after preview ✅
- **Images:** under the Done banner, the original and the new file sit in one frame. Drag the handle (or use the arrow keys) to compare. Each side shows its size.
- It only shows when both have the same shape. After a crop, a slider would mislead.
- **PDFs:** every page of the new PDF in one row, with page numbers and an Open link. A locked PDF says so instead.
- **Several results:** click a row to preview it.
- Works on Home quick actions too. Code: `App/Views/PreviewViews.swift`.

### 3.12 Liquid Glass ✅
- One helper, `glassSurface(in:)` in `Theme.swift`. It uses Liquid Glass on macOS 26 and later, and a frosted material on macOS 14 and 15.
- **Bottom bar:** a floating glass pane, inset from the edges. The page scrolls on underneath it. A light paper tint keeps the text behind it quiet. Its corner radius is the button radius plus the padding, so the corners nest.
- **⌘K palette:** sits on glass (the sheet behind it is clear).
- **Before/after:** the size labels and the slider knob are glass.
- Older macOS keeps the hairline and bar background.

### 3.13 Drop Shelf ✅
- **Start dragging any file** in Finder (or any app), and a small shelf fades in at the right edge of the screen.
- **Drop the file on it.** It shows the same choices as Home (up to 4), plus "Open in One Tool".
- **Click one,** then drag the result straight out of the shelf into Mail, Messages or a folder.
- **Nothing dropped?** The shelf hides itself when you let go.
- Also in the menu bar: Show Drop Shelf. Switch it off in Settings › Drop Shelf.
- **Quick Wheel:** hold Shift while dragging files and up to 6 quick actions open in a circle under the mouse. Drop on one and it runs; the result shows on the shelf. Dropping anywhere else closes it.
- It floats above other windows, never takes focus, and shows on every Space.
- Code: `App/Models/DropShelf.swift` and `App/Views/DropShelfView.swift`. `-OneToolShelf YES -OneToolShelfFiles "a|b"` opens it for screenshots.

### 3.14 Video scrubber ✅
- **Trim** and **Video to GIF** show a big preview frame, a filmstrip and two green handles.
- Drag a handle to set the start or end. The preview shows the frame under it. Drag the middle to move the whole part.
- Under the strip: "From 0:02", the length in seconds, "To 0:08.3". Times snap to tenths of a second, like the engine.
- For GIFs, the part can't be longer than 20 seconds.
- The typed "From / to" fields stay, for exact times. They and the handles stay in step.
- Audio files get a plain strip with a waveform symbol (no frames to show).
- Code: `App/Views/Tools/MediaScrubber.swift`.

## 5. Next ⏭
Every step in the design plan is done. New ideas go here.

## 6. How we check it
- CI screenshots of every screen (light and dark).
- 25 automated smoke runs, including a Home quick action.
- **5-student test:** "make this PDF small enough for Moodle". Target: **under 10 seconds**, no help.
