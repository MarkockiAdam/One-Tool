# Put a new version on the website

The website's **Download** button always gives the newest **GitHub Release**. To update the site, make a release:

```bash
make release
```

That command does five things:

1. Builds the app for Apple silicon and Intel.
2. Signs it.
3. Packs it into `dist/One-Tool.dmg`. The disk opens to an install window: drag the app onto Applications.
4. Notarizes it with Apple, if you have set that up.
5. **Asks you**, then publishes the file to GitHub.

Within a minute, the site offers the new version.

To make the `.dmg` without publishing it, run `scripts/release.sh --no-publish`.

The first time, macOS asks: **"Terminal wants to control Finder."** Click **OK**. Finder lays out the install window. If you click Don't Allow, you still get a plain `.dmg`.

To change the install window picture, edit `scripts/make-dmg-background.swift`, then run `swift scripts/make-dmg-background.swift`.

---

## One-time setup

### A. Log in to GitHub on your Mac

```bash
gh auth login
```

Choose **GitHub.com**, then **HTTPS**, then **Login with a web browser**.

### B. Turn on the website (GitHub Pages)

The website lives in `docs/index.html`. To publish it:

1. Open the repo on GitHub, then go to **Settings → Pages**.
2. Under **Source**, choose **Deploy from a branch**.
3. Choose the branch `main` and the folder **/docs**. Click **Save**.
4. After about a minute, the site is live at **https://markockiadam.github.io/One-Tool/**.

> GitHub Pages builds the site on GitHub's own servers. If your GitHub account has a billing lock, Pages may wait until it is cleared. To check the site without publishing it, open `docs/index.html` on your Mac.

### C. Sign with your Developer ID (strongly recommended)

Without it, macOS shows a warning the first time someone opens the app. With it, opening is normal: one click.

Swift Student Challenge winners get a **free year of the Apple Developer Program**. If yours is active:

1. Open **Xcode → Settings → Accounts** and add your Apple ID.
2. Click **Manage Certificates…**, then **+**, then **Developer ID Application**.
3. That's all. `make release` finds the certificate by itself.

### D. Notarize (Apple checks the app, then the warning disappears)

1. Go to [account.apple.com](https://account.apple.com), then **Sign-In and Security → App-Specific Passwords**, and make one.
2. Find your **Team ID** at [developer.apple.com/account](https://developer.apple.com/account), under **Membership details**.
3. Run this once, with your own details:

```bash
xcrun notarytool store-credentials onetool-notary \
  --apple-id "you@example.com" --team-id "ABCDE12345" --password "xxxx-xxxx-xxxx-xxxx"
```

Your password is saved in your Mac's Keychain, never in the project. `make release` notarizes automatically from now on.

---

## Without a Developer ID

The app still works, but macOS blocks the first open. People who download it must do this once:

1. Double-click **One Tool**. macOS says it can't check it. Click **Done**.
2. Open **System Settings → Privacy & Security** and scroll down.
3. Next to "One Tool was blocked…", click **Open Anyway**, then confirm with your password.

The website explains these steps under **"macOS says it can't check the app?"**.

## New version number

Edit `MARKETING_VERSION` in `project.yml` (for example `"0.2.0"`), commit, then run `make release`. The build number goes up by itself.
