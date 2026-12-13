# ClamAV GUI

A small native macOS app (SwiftUI) for the free [ClamAV](https://www.clamav.net)
antivirus engine. A free stand-in for ClamXAV.
<p align="center">
  <img src="docs/window-pair.webp" alt="ClamAV GUI – light and dark appearance" width="1000">
</p>
It runs the Homebrew `clamscan` and `freshclam` tools and adds:

- **Real progress bar.** The app counts the files first, so it can show *scanned X of Y*, the current file, elapsed time and time left. When one file takes a while (a big archive), it shows how long it has spent on that file, so you can tell the scan isn't stuck.
- **Keeps your Mac awake** while a scan runs, and lets it sleep again when the scan finishes or you stop it.
- **Scan reports.** Each finished or stopped scan saves a text report (options, counts, every threat and error, and the clamscan summary) to `~/Library/Application Support/ClamAV GUI/Reports/`. Open it with **Open Report** or **Scan → Show Scan Reports**. The report updates when you quarantine or trash a threat.
- **Drag and drop.** Drop files or folders on the window or the Dock icon, or use *Open With → ClamAV GUI* in Finder.
- **Quick Add** for Downloads, Desktop, Documents, Home, Applications and Mail Downloads.
- **Threat list** with *Reveal in Finder*, *Quarantine* and *Move to Trash*.
- **One-click signature updates** (`freshclam`), with the engine and signature version shown in the header.
- **Options:** scan inside archives, include hidden files, detect PUA (potentially unwanted apps), max file size, and extra `clamscan` arguments.
- **Liquid Glass chrome.** The header, drop target, chips and buttons ride Apple's newest glass material (macOS 27), with a System/Dark/Light appearance override in Settings.
- **Layered app icon.** Ships an Icon Composer `.icon` whose layers render live on macOS 27; a flattened `.icns` fallback is generated automatically.
- **Extras:** a Dock badge with the threat count, a notification when a scan finishes in the background, and the full scan log.

## Requirements

- macOS 27 or later
- ClamAV from Homebrew: `brew install clamav`
- Xcode or the Command Line Tools, to build the app

If you haven't set up ClamAV yet:

```bash
cd /opt/homebrew/etc/clamav && cp -n freshclam.conf.sample freshclam.conf && sed -i '' 's/^Example/#Example/' freshclam.conf && freshclam
```
## Install

```zsh 
brew trust 22blu9/tap
brew tap 22blu9/tap
brew install --cask clamav-gui
```

## Build and install

Works from any checkout location; paths below use `~/…` placeholders only.

```bash
scripts/build-app.sh            # builds build/ClamAV GUI.app (universal: Apple Silicon + Intel)
scripts/build-app.sh --install  # also copies it to /Applications
```
<small>(add `setopt interactivecomments` to your .zshrc or .bashrc to use comments in commands)</small> <br>
For development: `swift run`.

## Icons

| File | Role |
|---|---|
| `Resources/AppIcon.icon` | Layered Icon Composer document; copied verbatim into the bundle and rendered live by macOS 27 |
| `Resources/AppIcon Exports/*.png` | Flat renders from Icon Composer ▸ File ▸ Export; the largest `Default` image seeds `AppIcon.icns` |
| `scripts/make-icon.swift` | Drawn fallback used only when neither artifact exists |

The bundle always carries the layered icon when found, plus the best-available flattened `.icns` so Launch Services resolves unambiguously.

## Notes

- **Full Disk Access.** macOS blocks apps from reading protected folders (Mail, Messages, Safari, other apps' containers). To scan those, add *ClamAV GUI* in **System Settings → Privacy & Security → Full Disk Access**. The app tells you when it couldn't read some folders.
- **Quarantine** moves files to `~/Library/Application Support/ClamAV GUI/Quarantine/` and makes them read-only. `quarantine-log.tsv` in that folder records where each file came from. Open it with **Scan → Show Quarantine Folder**.
- **Max file size.** ClamAV skips files over 100 MB by default and doesn't tell you. For drives full of downloads (DMGs, ISOs, big zips), set **Settings → Max file size** to `2000`. 2 GB per file is ClamAV's hard limit.
- **Temp files.** Each scan gets its own temp folder for archives that clamscan unpacks, and the app deletes it when the scan ends or is stopped.
- **Startup delay.** `clamscan` loads millions of signatures every time it starts, so every scan has a short delay ("Loading virus signatures…") before files are scanned.
- **Signing.** The app is ad-hoc signed and meant to run on this Mac. To distribute it, sign with your Developer ID.
- **Automatic updates.** To keep signatures current without opening the app: `brew services start clamav`.

## Layout

```
Package.swift                      Swift package (no .xcodeproj needed)
Sources/ClamAVGUI/
  ClamAVGUIApp.swift               App entry, menus, Dock/Open With handling
  ContentView.swift                Main window UI
  SettingsView.swift               Preferences (⌘,) + glass appearance
  ScanModel.swift                  Enumeration, clamscan pipeline, parsing, quarantine
  UpdateModel.swift                freshclam updates and version info
  ClamAV.swift                     Tool locator, pipe reader, cancellation token
  LiquidGlass.swift                Glass chrome tokens + appearance enum
scripts/build-app.sh               Bundle assembly (plist, layered icon, codesign)
scripts/make-icon.swift            Draws the fallback icon
Resources/
  AppIcon.icon                     Optional layered icon source
  AppIcon Exports/                 Optional flat PNG exports
```
App icon made by a human using Icon Composer!
