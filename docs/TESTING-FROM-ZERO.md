# Test One Tool like a brand-new user

The aim is to try the app exactly as a stranger would: find the website, download, install, open, and use it with no help.

## 1. Start from zero

```bash
make reset
```

This removes:

- One Tool's settings and favourites;
- its recent results and screenshot index;
- its permissions;
- the copy in Applications.

It **never** touches your own files.

## 2. Install it the normal way

1. Open the website in **Safari**: https://markockiadam.github.io/One-Tool/
2. Click **Download for Mac**.
3. Open **One-Tool.dmg** from Downloads.
4. Drag **One Tool** into **Applications**.
5. Eject the disk image.
6. Open One Tool from **Launchpad** or the Applications folder.

✏️ Note anything that felt slow, unclear or scary, for example a warning you didn't expect.

## 3. Things to try (about 15 minutes)

Tick each one. If something feels wrong, write it down straight away.

**First look**
- [ ] Is it clear what to do in the first 5 seconds?
- [ ] Does it look right in both light and dark mode? Switch them in the sidebar footer or with ⌘,.

**Home: the main path**
- [ ] Drop **one photo** on Home. Do the suggested jobs make sense?
- [ ] Click **Make smaller**. Is the result clear? How much was saved?
- [ ] Drag the result into Mail or a browser upload.
- [ ] Click **Do Something Else with These**, then **Under 1 MB**.
- [ ] Drop **two photos and a PDF**, then **Combine into PDF**.
- [ ] Drop a **screenshot with text**, then **Copy text**, and paste it into Notes.
- [ ] Drop a **video**, then **Make smaller**, then **Fine-tune**. Does the right tool open?

**Finding tools**
- [ ] Press **⌘K** and type "pdf small". Press Return.
- [ ] Use ↑ and ↓ in the ⌘K list. Do they move the highlight?
- [ ] Right-click a tool in the sidebar, then **Add to Favourites**. It should move to the top.

**Tool screens**
- [ ] The main button stays at the bottom. **⌘↩** runs it.
- [ ] Results show a preview. Right-click a result and try **Open**, **Show in Finder** and **Move to Bin**.

**Settings (⌘,)**
- [ ] Set **Save results to** a folder, run a tool, and check the result lands there.
- [ ] Turn the menu bar icon off and on.

**Screenshots**
- [ ] Take a screenshot with ⇧⌘4. Does it get a good name?

## 4. Report what you found

For each problem, write three short lines and add a screenshot if you can:

```
I did:      dropped 3 HEIC photos on Home, clicked "Under 1 MB"
I expected: 3 small JPGs
I got:      only 2 files, no error
```

Paste it into a [GitHub issue](https://github.com/MarkockiAdam/One-Tool/issues/new/choose).
