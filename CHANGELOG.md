# Changelog

All notable changes to PrismPack. Versions follow `v1.2.3`; betas `v1.2.3-beta.1`.

PrismPack is the successor to UpdateScout. Its first four betas were built in November 2026,
then rebuilt for this repo with a new app ID and version numbers. The dates below are the
original ones.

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
