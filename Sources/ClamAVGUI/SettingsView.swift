import SwiftUI

struct SettingsView: View {
    @AppStorage(SettingsKey.scanArchives) private var scanArchives = true
    @AppStorage(SettingsKey.detectPUA) private var detectPUA = false
    @AppStorage(SettingsKey.includeHidden) private var includeHidden = true
    @AppStorage(SettingsKey.maxFileSizeMB) private var maxFileSizeMB = 0
    @AppStorage(SettingsKey.extraArguments) private var extraArguments = ""
    @AppStorage(ClamAV.binDirectoryKey) private var binDirectory = ""
    @AppStorage(AppGlass.preferenceKey) private var glassAppearance = GlassPreference.system.rawValue

    var body: some View {
        Form {
            Section("Scanning") {
                Toggle("Scan inside archives (zip, tar, dmg, pkg…)", isOn: $scanArchives)
                Toggle("Include hidden files and folders", isOn: $includeHidden)
                Toggle("Detect potentially unwanted applications (PUA)", isOn: $detectPUA)
                LabeledContent("Max file size") {
                    HStack {
                        TextField("", value: $maxFileSizeMB, format: .number)
                            .frame(width: 70)
                        Text("MB  (0 = ClamAV default, 100 MB)")
                            .foregroundStyle(.secondary)
                    }
                }
                TextField("Extra clamscan arguments", text: $extraArguments,
                          prompt: Text("e.g. --exclude-dir=node_modules"))
            }
            Section("Appearance") {
                Picker("Liquid Glass", selection: $glassAppearance) {
                    ForEach(GlassPreference.allCases, id: \.rawValue) { pref in
                        Text(pref.label).tag(pref.rawValue)
                    }
                }
                .pickerStyle(.segmented)
            }
            Section("ClamAV location") {
                TextField("Folder containing clamscan", text: $binDirectory,
                          prompt: Text("Auto-detect (/opt/homebrew/bin, /usr/local/bin…)"))
                LabeledContent("clamscan") {
                    Text(ClamAV.clamscan?.path ?? "Not found").foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
                LabeledContent("freshclam") {
                    Text(ClamAV.freshclam?.path ?? "Not found").foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 540)
        .fixedSize(horizontal: false, vertical: true)
    }
}
