# Changelog

All notable changes to PrismPack. Versions follow `v1.2.3`; betas `v1.2.3-beta.1`.

PrismPack is the successor to UpdateScout. Its first four betas were built in November 2026,
then rebuilt for this repo with a new app ID and version numbers. The dates below are the
original ones.

## 1.0.0-beta.9 (not released yet)
### Added
- New cards on the Updates page, with a bigger icon and the version beside the button.
- Settings › Beta options, only in betas: three card styles (Compact, Square, Picture) and two kinds of letter icon.
- Every item without an icon gets the same kind: its first letter in its source's colour, with the source's symbol.
### Changed
- Sources that couldn't be checked share one strip, with Details and Try Again.
- Releases will be for Apple silicon only. Betas stay universal (Apple silicon and Intel).
### Fixed
- Checks no longer time out because the Mac was asleep. Background checks get more time, and a slow source is tried again.
- A source that can't be checked keeps its earlier updates and hidden choices.
- A check that runs too long is stopped.

## 1.0.0-beta.8 (27 December 2026)
### Fixed
- On an Intel Mac without Homebrew, Setup says it isn't available instead of asking for it, and links to the
  Intel installer for `mas`. Discover doesn't offer Homebrew installs there, and the Updates page has no
  "Homebrew is not installed" banner.
- `mas` is found when MacPorts installed it, and Settings notices a new tool when you come back to the app.
- Moving many orphaned items to the Trash no longer makes a pop-up taller than the screen: the list scrolls.

## 1.0.0-beta.7 (27 December 2026)
### Added
- Intel Macs and macOS 14: PrismPack is now one universal app. Not tested on either yet.
- Downloads match the Mac's processor: GitHub releases, editor extensions and Homebrew's app list.
- An update that only runs on Apple silicon is refused on an Intel Mac, and the installed app stays.

## 1.0.0-beta.6 (21 December 2026)
### Added
- A one-time welcome to PrismPack 1.0 (it started out as UpdateScout), with a banner on the Updates page.
- An Other section on the Updates page for GitHub releases, Custom and Serato.
### Fixed
- Installed was blank when its Show switch was set to Duplicates and there were none.
- The notifications row no longer shows "On" before macOS answers.
- The Full Disk Access helper fits its steps; the welcome waits until Setup is closed.

## 1.0.0-beta.5 (20 December 2026)
### Added
- Installer apps that update themselves (Zoom, Nextcloud, Microsoft apps) when they are really older (#12).
- Serato DJ Lite and Pro checks from Serato's website, each shown as its own app (#14, #15).
- The last 50 background checks in Settings, and a catch-up check when one is overdue (#16).
- A notifications warning in Settings, with Send Test Notification (#18).
- An offer to move GitHub apps to Homebrew, including a maker's own tap (#19).
- A Microsoft AutoUpdate setting in Settings, with a Set to Manual button.
- Each source's last error in Settings › Sources.
### Fixed
- Finished updates leave the list at once, checked against the version on disk (#11).
- One row per app: apps Homebrew manages are listed from Homebrew only (#13).
- SF Symbols shows its own version; macOS shows build numbers when versions match.
- Apps skipped because they were open are tried again at later checks (#17).
- Full Disk Access steps for the released macOS 27.3; Safari-folder access alone no longer counts (#21).

## 1.0.0-beta.4 (30 November 2026)
### Added
- A question before an update quits an open app: Quit and Update, or Skip.
- PrismPack's own updates, and failed ones, in Activity.
- When the last background check ran, with a Repair button, in Settings.
### Fixed
- Background checks no longer stop after PrismPack updates itself.
- A source that hangs no longer blocks the rest of a check.

## 1.0.0-beta.3 (26 November 2026)
### Added
- Details for each Activity entry, and Export Activity.
### Fixed
- Apps that Homebrew lists as outdated at the version already installed are skipped.
- Release Notes opens on the newest version.

## 1.0.0-beta.2 (25 November 2026)
### Added
- Set up window on first launch.
- Daily cleanup of package manager caches.
- Repair and Update for Homebrew apps stuck on a failed upgrade.
- Open and Dismiss buttons on notifications.
### Changed
- One password prompt that says what it is for.
- Two editions of one product are shown as look-alikes, not duplicates.
### Fixed
- A second launch no longer opens a second window and menu bar icon.
- Homebrew apps that need a password wait for you instead of failing in the background.
- Automatic updates stop after two failures in a row.

## 1.0.0-beta.1 (3 November 2026)
### Added
- One window with Updates, Installed, Orphaned App Files, Discover, Activity and Settings.
- Updates from Homebrew, the Mac App Store, Sparkle apps, Python, npm, Rust, Ruby gems, editor
  extensions, GitHub releases and custom sources.
- Uninstall and clean-up through the Trash.
- Stable or Beta for each app, optional automatic updates, and hiding updates.
