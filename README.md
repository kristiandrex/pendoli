# pendoli

Syncs macOS Spaces across monitors without disabling SIP and without turning other screens black during native fullscreen.

Switching Spaces moves all displays together:

- Press `Ctrl + Left` / `Ctrl + Right` to switch displays as one logical desktop.
- Or switch normally with trackpad gestures, `Cmd + Tab`, or Mission Control; the other displays follow automatically.
- Put any app or video in native fullscreen and the other displays stay active. Switching away and back returns to that fullscreen window.

The code supports any number of displays, though it has only been tested on a 2-monitor setup (Apple Silicon, macOS 26.3).

## Install

Requires macOS 14+.

**Homebrew:**

```bash
brew install --cask kristiandrex/tap/pendoli
```

**Direct download:**

Download [Pendoli.dmg](https://github.com/kristiandrex/pendoli/releases/latest/download/Pendoli.dmg), drag `Pendoli.app` to Applications, and allow the first launch in **System Settings > Privacy & Security > Open Anyway** (or run `xattr -dr com.apple.quarantine /Applications/Pendoli.app`).

Pendoli isn't notarized (no Apple Developer Program fee). Enable it in **System Settings > Privacy & Security > Accessibility**, and re-enable it there after updates.

## macOS setup

1. Open **System Settings > Desktop & Dock > Mission Control**:
   - Turn **Displays have separate Spaces** on.
   - Turn **Automatically rearrange Spaces based on most recent use** off.
2. (Optional) Create the same number of desktops on each display in Mission Control for 1-to-1 pairs. If one display has fewer desktops, it stays on its last desktop.
3. Grant **Accessibility** permission to **Pendoli** (or your terminal app when running via `swift run`) in **System Settings > Privacy & Security > Accessibility**.

## Usage

```bash
swift run                        # start syncing (Ctrl+C to stop)
swift run pendoli snapshot       # print current displays and Spaces
swift test                       # run pairing tests
```

## Release

```bash
./scripts/release.sh 0.2.0
```

Builds `dist/Pendoli.dmg` (ad-hoc signed), commits the cask update, creates the tag and GitHub release with the DMG, and pushes the cask to `kristiandrex/homebrew-tap`.

To only build without releasing: `./scripts/package.sh 0.2.0`.
