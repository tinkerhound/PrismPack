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

**You need:** macOS 15 or later on a Mac with Apple silicon. Homebrew is expected; `mas` is
optional, for App Store updates. The Liquid Glass look needs macOS 26. PrismPack is developed
and tested on macOS 27; reports from macOS 15 and 26 are welcome.

PrismPack updates itself after the first install. While you run a beta, it offers you later
betas and the final release.

## Safe by design
- **Nothing installs without a click**, unless you turn on automatic updates. Those never run
  for anything that needs your password, apps that are open, macOS, betas or major upgrades.
- **One password per batch**, kept in memory for that batch only and never saved.
- **Uninstall goes to the Trash**, and shows what will move first.
- **Apps linked to GitHub** only accept a download signed by the same developer. Unsigned apps
  need a clear OK first.
- **Full Disk Access is optional.** It is only used to clear app data that macOS protects.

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
