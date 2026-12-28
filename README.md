<p align="center"><img src="assets/icon.png" width="160" alt="PrismPack icon"></p>

# PrismPack

One window for every update on your Mac, and a place to discover what to install next.
PrismPack finds updates from Homebrew, the Mac App Store, Sparkle apps, Python, npm, Rust,
Ruby, editor extensions, GitHub releases and your own sources, each in its own colour.

> **Status: beta.** Under active testing. The `dev` branch is the beta track, and holds the
> code until 1.0.0 is released.
>
> This is an independent project, not made or endorsed by Apple, Homebrew or any of the
> apps it updates.

## What it does
- **Updates:** every available update in one list, with progress, release notes and one
  password per batch.
- **Discover:** find and install apps, tools, fonts and extensions from Homebrew, npm, PyPI,
  crates.io, RubyGems and the editor stores.
- **Installed:** everything on your Mac in one list, with duplicates compared side by side.
- **Clean-up:** uninstall to the Trash with the files an app left behind, and find orphaned
  app files.
- **Control:** Stable or Beta for each app, automatic updates you switch on yourself, and
  ways to hide what you don't want.
- **Menu bar:** a small prism that opens the window. Closing the window frees most of the
  memory it was using.

## Install
1. Download the newest `.zip` from the
   [Releases page](https://github.com/tinkerhound/PrismPack/releases). Betas are marked
   *Pre-release*.
2. Unzip it and drag **PrismPack** to your Applications folder.
3. Open it. A prism appears in the menu bar; click it to open the window.

**First launch:** PrismPack isn't signed with an Apple Developer ID or notarized right now, so
macOS may say it can't verify the developer. Open **System Settings → Privacy & Security**,
scroll to the message about PrismPack and choose **Open Anyway**. I may get a developer
license in the future.

**You need:** macOS 14 or later, on a Mac with Apple silicon or Intel. Homebrew is expected; `mas` is
optional, for App Store updates. The Liquid Glass look needs macOS 26. PrismPack is developed
and tested on macOS 27 with Apple silicon; reports from Intel Macs and macOS 14 to 26 are welcome.

**Homebrew on Intel Macs:** Homebrew's installer no longer works on Intel Macs, so PrismPack can't
find or install Homebrew updates there unless Homebrew is already installed. An existing copy may
keep working, but Homebrew doesn't support it and plans to stop running on Intel Macs in or after
September 2027 ([Homebrew's support page](https://docs.brew.sh/Support-Tiers)). PrismPack's other
update sources don't need Homebrew. macOS 14 isn't supported by Homebrew either, but may work.

PrismPack updates itself after the first install. While you run a beta, it offers you later
betas and the final release.

## Safe by design
- **Nothing installs without a click**, unless you turn on automatic updates. Those never run
  for anything that needs your password, apps that are open, macOS, betas or major upgrades.
- **One password per batch**, kept in memory for that batch only and never saved.
- **Uninstall goes to the Trash**, and shows what will move first.
- **Apps linked to GitHub** only accept a download signed by the same developer. Unsigned apps
  need a clear OK first.
- **Full Disk Access is optional.** Updates and installs never need it. See
  [Full Disk Access, and the macOS 27.3 warnings](#full-disk-access-and-the-macos-273-warnings).

## Full Disk Access, and the macOS 27.3 warnings
**You can skip this.** PrismPack finds and installs updates without Full Disk Access.

**What PrismPack uses it for:** macOS guards the folders where apps keep their data. With Full
Disk Access, PrismPack can move those folders to the Trash when you remove an app or clean up
orphaned files. You see the list first. Without it, PrismPack shows you the folders in Finder
so you can move them yourself.

**What changed:** since macOS 27.3, Apple shows strong warnings before any app gets this access.
They describe what Full Disk Access allows in general, not something macOS found in PrismPack.
If you allowed PrismPack before updating to 27.3, it stays allowed.

| macOS asks you to confirm | What PrismPack does |
|---|---|
| Read, Change, Delete, and Export All Your Data | Looks for files that apps left behind, and moves the ones you choose to the Trash |
| View Hidden and Recently Deleted Photos | Nothing. It comes with Full Disk Access and can't be left out |
| Browse As You on Websites | Nothing. It comes with Full Disk Access and can't be left out |

The access itself is broad, so only allow it if you trust PrismPack. The code is here to read.
Tools that PrismPack starts, such as Homebrew or a custom command you added, can get the same
access while they run.

**To allow it on macOS 27.3 or later:**
1. Open **System Settings → Privacy & Security → Full Disk Access**.
2. Click **+** and choose PrismPack. **Show in Finder** in PrismPack's helper window finds it for you.
3. Click **Bypass System Protections**. That is Apple's name for giving full access.
4. Read the warning (the three items above), then click **Turn On Full Disk Access**.
5. Enter your password and click **Modify Settings**.
6. Quit PrismPack and open it again (or click **Quit Now** if macOS offers it), then click the
   prism in the menu bar.

macOS also offers **Choose Folders**, which allows only the folders you pick. That hasn't been
tested with PrismPack yet.

**To remove it:** select PrismPack in the same list and click **−**.

**Similar name, different permission:** macOS 27.3 also has **System & App Protection
Override**, for apps that control other apps. PrismPack doesn't need it, so don't add it there.

On macOS 14 to 27.2, switch PrismPack on in the Full Disk Access list instead. Apple explains
both permissions in [this support article](https://support.apple.com/149699).

PrismPack shows these same steps in its helper window: in Settings, click **Allow…** next to
Full Disk Access.

## Update sources

| Source | Finds updates with | Updates with |
|---|---|---|
| Homebrew | `brew outdated --json=v2` | `brew upgrade` |
| Mac App Store | `mas outdated` | `mas upgrade` |
| macOS | `softwareupdate -l` | opens Software Update |
| Other apps | Homebrew's list of apps | offers to move the app to Homebrew |
| Sparkle apps | the app's own update feed | the developer's signed download |
| GitHub releases | projects you link to an app | a download signed by the same developer |
| Python, npm, Rust, Ruby | pipx, uv, `npm`, `cargo`, `gem` | each tool's own command |
| Editor extensions | VS Code, VSCodium, Cursor | the editor's command |
| Custom sources | a web page or a command you choose | a command, or opens the download page |

## Background checks
**Check for updates in the background** in Settings adds a launch agent
(`~/Library/LaunchAgents/dev.tinkerhound.prismpack.check.plist`) that checks on the schedule
you choose and sends a notification about new updates.

PrismPack keeps its data in `~/Library/Application Support/PrismPack/`.

## Build it yourself
You need Xcode with the macOS 27 SDK.

```bash
scripts/make-signing-cert.sh     # once per Mac: a signing certificate in your keychain
scripts/build-app.sh --install   # builds PrismPack and copies it to Applications
```

Without the certificate the build still works, but macOS forgets Full Disk Access after each
new build.

## How this is built
AI tools help write the code. I decide what gets built, test it and fix what breaks.

## Why this repo looks new
PrismPack has more history than its few commits show. It began inside UpdateScout, my older
and private update checker. As it grew, it felt like a successor rather than a continuation,
so in December 2026 I moved it into its own repo and started the version numbers again at 1.0.

The first four betas were built in November 2026 and rebuilt for this repo, one commit each.
Earlier bugs and ideas are in the issues, and the [changelog](CHANGELOG.md) has the original
dates.

## Contributing
Bug reports, ideas and code are welcome. Please read [CONTRIBUTING.md](CONTRIBUTING.md) first.

## License
PrismPack's code is open source, under the [GNU General Public License v3.0](LICENSE).
In short:

- Anyone may use, read, change and share it, at home or at work.
- If you share a version of it, changed or not, you must share its source under the same
  license.
- The PrismPack name and icon are not included. Your own version needs a different name and
  icon: see [NOTICE.md](NOTICE.md).

PrismPack is free. If someone asks you to pay for it, get it from the
[Releases page](https://github.com/tinkerhound/PrismPack/releases) instead.
