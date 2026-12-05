# ClamAV GUI

A small native macOS app (SwiftUI) for the free [ClamAV](https://www.clamav.net) antivirus engine. It's a free stand-in for ClamXav.

It runs the Homebrew `clamscan` and `freshclam` tools and adds:

- **Real progress bar.** The app counts the files first, so it can show *scanned X of Y*, the current file, elapsed time and time left. When one file takes a while (a big archive), it shows how long it has spent on that file, so you can tell the scan isn't stuck.
- **Keeps your Mac awake** while a scan runs, and lets it sleep again when the scan finishes or you stop it.
- **Scan reports.** Each finished or stopped scan saves a text report (options, counts, every threat and error, and the clamscan summary) to `~/Library/Application Support/ClamAV GUI/Reports/`. Open it with **Open Report** or **Scan → Show Scan Reports**. The report updates when you quarantine or trash a threat.
- **Drag and drop.** Drop files or folders on the window or the Dock icon, or use *Open With → ClamAV GUI* in Finder.
- **Quick Add** for Downloads, Desktop, Documents, Home, Applications and Mail Downloads.
- **Threat list** with *Reveal in Finder*, *Quarantine* and *Move to Trash*.
- **One-click signature updates** (`freshclam`), with the engine and signature version shown in the header.
- **Options:** scan inside archives, include hidden files, detect PUA (potentially unwanted apps), max file size, and extra `clamscan` arguments.
- **Extras:** a Dock badge with the threat count, a notification when a scan finishes in the background, and the full scan log.

## Requirements

- macOS 14 Sonoma or later
- ClamAV from Homebrew: `brew install clamav`
- Xcode or the Command Line Tools, to build the app

If you haven't set up ClamAV yet:

```bash
cd /opt/homebrew/etc/clamav && cp -n freshclam.conf.sample freshclam.conf && sed -i '' 's/^Example/#Example/' freshclam.conf && freshclam
```

## Build and install

```bash
scripts/build-app.sh            # builds build/ClamAV GUI.app (universal: Apple Silicon + Intel)
scripts/build-app.sh --install  # also copies it to /Applications
```

For development: `swift run`.

## Notes

- **Full Disk Access.** macOS blocks apps from reading protected folders (Mail, Messages, Safari, other apps' containers). To scan those, add *ClamAV GUI* in **System Settings → Privacy & Security → Full Disk Access**. The app tells you when it couldn't read some folders.
- **Quarantine** moves files to `~/Library/Application Support/ClamAV GUI/Quarantine/` and makes them read-only. `quarantine-log.tsv` in that folder records where each file came from. Open it with **Scan → Show Quarantine Folder**.
- **Max file size.** ClamAV skips files over 100 MB by default and doesn't tell you. For drives full of downloads (DMGs, ISOs, big zips), set **Settings → Max file size** to `2000`. 2 GB per file is ClamAV's hard limit.
- **Temp files.** Each scan gets its own temp folder for archives that clamscan unpacks, and the app deletes it when the scan ends or is stopped.
- **Startup delay.** `clamscan` loads about 3.6 million signatures every time it starts, so every scan has a delay of a few seconds ("Loading virus signatures…") before any files are scanned.
- **Signing.** The app is ad-hoc signed and only meant to run on this Mac. To run it on another Mac, sign it with your Developer ID.
- **Automatic updates.** To keep signatures current without opening the app, run `brew services start clamav`. That runs `freshclam` as a background service.

## Layout

```
Package.swift                     Swift package (no .xcodeproj needed)
Sources/ClamAVGUI/
  ClamAVGUIApp.swift              App entry, menus, Dock/Open With handling
  ContentView.swift               Main window UI
  SettingsView.swift              Preferences (⌘,)
  ScanModel.swift                 File counting, clamscan process, output parsing, quarantine
  UpdateModel.swift               freshclam updates and version info
  ClamAV.swift                    Finds the tools, line-based pipe reader
scripts/build-app.sh              Builds the .app bundle (Info.plist, icon, codesign)
scripts/make-icon.swift           Draws the app icon
```
