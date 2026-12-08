# Set up One Tool on your Mac (and your SSD)

This guide moves the project from the cloud onto your Mac. Do it once. It takes about 20 minutes, most of it downloads.

---

## 1. What you need

- A Mac with **Xcode 26 or newer** (free in the App Store). Open it once after installing so it can finish setting up.
- **Homebrew**: install it from [brew.sh](https://brew.sh).
- Your SSD, formatted as **APFS**. See step 2.

## 2. Get the SSD ready

Git and Xcode need a Mac-format drive. They break in strange ways on **exFAT** or **FAT**, the formats most SSDs come with.

**Check the format.** In Finder, select the SSD and press **⌘I**. Look at **Format**.

- If it says **APFS**, you're done.
- If it says **ExFAT** or **MS-DOS (FAT)**, reformat it:
  1. **Copy off** anything you want to keep, because erasing deletes everything.
  2. Open **Disk Utility**, select the SSD, then click **Erase**.
  3. Choose Format **APFS** and click **Erase**.

> The first time Terminal or Xcode uses the SSD, macOS asks whether they may access files on a removable volume. Click **Allow**.

## 3. Download the code

Open **Terminal** and paste these lines one at a time. Replace `MySSD` with your drive's name as it shows in Finder.

```bash
cd /Volumes/MySSD
git clone -b claude/sleepy-cori-203an5 https://github.com/markockiadam/one-tool.git One-Tool
cd One-Tool
make setup
```

`make setup` does three things:

- checks that Xcode is installed;
- installs **XcodeGen**, which makes the Xcode project, and **gh**, the GitHub command-line tool;
- creates `OneTool.xcodeproj`.

> Once this branch is merged into `main`, leave out `-b claude/sleepy-cori-203an5`.

## 4. Run the app

```bash
make open
```

Xcode opens. Press **⌘R**, and One Tool launches.

### ⚠️ The first build may show errors

The newest code (the 11 new tools and the redesign) has **never been compiled**, because cloud CI was switched off. So a few small errors are possible.

1. Run `make build`. It prints only the errors.
2. Copy them into Claude Code and ask it to fix them.
3. Run `make build` again until it says **BUILD SUCCEEDED**.

## 5. Everyday commands

Run these in Terminal, inside the `One-Tool` folder.

| Type this | It does this |
|---|---|
| `make open` | Opens the project in Xcode |
| `make run` | Builds and opens the app without Xcode |
| `make build` | Release build for Apple silicon and Intel; shows only errors |
| `make test` | Runs the engine tests |
| `make smoke` | Runs the automatic UI test: 25 screens, about 5 minutes. It needs Screen Recording permission for Terminal. |
| `make release` | Makes the `.dmg` and puts it on the website. See [RELEASING.md](RELEASING.md). |
| `make reset` | Wipes One Tool's settings, to test like a new user. See [TESTING-FROM-ZERO.md](TESTING-FROM-ZERO.md). |
| `make clean` | Deletes build files |

All build files go into `build/` **inside the project**, so they stay on the SSD and not on your Mac's internal drive.

## 6. Use Claude Code on your Mac

```bash
cd /Volumes/MySSD/One-Tool
claude
```

Claude reads `CLAUDE.md` in the project, so it already knows how the app is built and the rules to follow.

## 7. Good habits with an external drive

- **Quit Xcode before you unplug the SSD.**
- **Push often** with `git push`. GitHub is your backup if the drive is lost.
- After moving the folder, run `make project` to make the Xcode project again. The project file isn't stored in git.

## Something went wrong?

| Message | Fix |
|---|---|
| `xcodebuild: error: tool 'xcodebuild' requires Xcode` | `sudo xcode-select -s /Applications/Xcode.app` |
| `xcodegen: command not found` | `brew install xcodegen` |
| `Operation not permitted` on the SSD | System Settings → Privacy & Security → Files and Folders → turn on **Removable Volumes** for Terminal and Xcode |
| Xcode shows old files or odd errors | `make clean`, then `make open` |
| `Signing for "OneTool" requires a development team` | Xcode → OneTool target → Signing & Capabilities → choose your team, or keep **Sign to Run Locally** |
