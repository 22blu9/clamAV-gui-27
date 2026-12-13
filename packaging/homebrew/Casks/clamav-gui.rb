# Template for your personal tap: github.com/22blu9/homebrew-tap
# Live path in the tap repo: Casks/clamav-gui.rb
#
# 1. Tag v1.1, attach dist/ClamAV-GUI-1.1.dmg to the GitHub release
# 2. Compute: shasum -a 256 ClamAV-GUI-1.1.dmg
# 3. Fill version/sha256/url below, commit & push the tap
# 4. Test:  brew install --cask 22blu9/tap/clamav-gui

cask "clamav-gui" do
  arch arm: "arm64", intel: "x86_64"  # informational; dmg ships both

  version "1.1.1"
  sha256 "cb5528e3fa1ac2f2bd25e86f48cb24ed3e2762399f5e71608f900a10557cffb0"

  url "https://github.com/22blu9/clamAV-gui-27/releases/download/v#{version}/ClamAV-GUI-#{version}.dmg",
      verified: "github.com/22blu9/clamAV-gui-27/"
  name "ClamAV GUI"
  desc "Native macOS GUI for the ClamAV antivirus engine"
  homepage "https://github.com/22blu9/clamAV-gui-27"

  depends_on macos: ">= :ventura"   # app floor is macOS 15 (Sonoma successor-era); tune per brew nomenclature

  app "ClamAV GUI.app"

  zap trash: [
    "~/Library/Application Support/ClamAV GUI",
  ]
end
