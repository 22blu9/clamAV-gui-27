import AppKit
import SwiftUI

struct ContentView: View {
    @State private var scan = ScanModel.shared
    @State private var updater = UpdateModel.shared
    @State private var selection = Set<Threat.ID>()
    @State private var tab = ResultsTab.threats
    @State private var showUpdateLog = false
    @State private var isDropTargeted = false

    @AppStorage(SettingsKey.scanArchives) private var scanArchives = true
    @AppStorage(SettingsKey.detectPUA) private var detectPUA = false
    @AppStorage(SettingsKey.includeHidden) private var includeHidden = true
    // Observed so the glass chrome re-renders when the tint changes in Settings.
    @AppStorage(AppGlass.preferenceKey) private var glassAppearance = GlassPreference.system.rawValue

    enum ResultsTab: Hashable { case threats, log }

    var body: some View {
        VStack(spacing: 12) {
            header
                .glassEffect(AppGlass.glass, in: .rect(cornerRadius: 22))
                .padding(.horizontal, 12)
                .padding(.top, 10)

            VStack(alignment: .leading, spacing: 14) {
                targetsSection
                optionsRow
                progressSection
                resultsSection
            }
            .padding(16)
        }
        .frame(minWidth: 720, minHeight: 600)
        .onAppear { updater.refreshVersion() }
        .sheet(isPresented: $showUpdateLog) { UpdateLogView(updater: updater) }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 12) {
            Image(systemName: "shield.lefthalf.filled")
                .font(.system(size: 30))
                .foregroundStyle(.tint)
                .symbolEffect(.breathe, options: .repeating, isActive: scan.phase.isActive)
            VStack(alignment: .leading, spacing: 2) {
                Text("ClamAV GUI").font(.title2.bold())
                Group {
                    if updater.clamscanMissing {
                        Text("ClamAV not found — run `brew install clamav`")
                            .foregroundStyle(.red)
                    } else if let v = updater.version {
                        Text("Engine \(v.engine) · Signatures \(v.signatureVersion ?? "?")"
                             + (v.signatureDate.map { " · \($0)" } ?? ""))
                    } else {
                        Text("Checking ClamAV…")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Spacer()
            GlassEffectContainer(spacing: 12) {
                HStack(spacing: 12) {
                    if let result = updater.lastResult, !updater.isRunning {
                        Label(result, systemImage: updater.lastSucceeded ? "checkmark.circle" : "exclamationmark.triangle")
                            .font(.caption)
                            .foregroundStyle(updater.lastSucceeded ? Color.secondary : Color.orange)
                            .lineLimit(1)
                            .onTapGesture { showUpdateLog = true }
                            .help("Click to view the freshclam log")
                            .glassEffect()
                    }
                    Button {
                        updater.update()
                        showUpdateLog = true
                    } label: {
                        if updater.isRunning {
                            HStack(spacing: 6) { ProgressView().controlSize(.small); Text("Updating…") }
                        } else {
                            Label("Update Signatures", systemImage: "arrow.triangle.2.circlepath")
                        }
                    }
                    .buttonStyle(.glass)
                    .disabled(updater.isRunning)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    // MARK: Targets

    private var targetsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Scan locations").font(.headline)
                Spacer()
                Menu {
                    ForEach(QuickLocation.all, id: \.name) { loc in
                        Button(loc.name) { scan.addTargets([loc.url]) }
                    }
                } label: {
                    Label("Quick Add", systemImage: "star")
                }
                .fixedSize()
                .disabled(scan.phase.isActive)
                Button {
                    Self.chooseTargets()
                } label: {
                    Label("Add…", systemImage: "plus")
                }
                .buttonStyle(.glass)
                .disabled(scan.phase.isActive)
            }

            Group {
                if scan.targets.isEmpty {
                    VStack(spacing: 6) {
                        Image(systemName: "tray.and.arrow.down")
                            .font(.system(size: 24, weight: .medium))
                        Text("Drop files or folders here, or click Add…")
                            .multilineTextAlignment(.center)
                    }
                    .foregroundStyle(.secondary)
                } else {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(scan.targets, id: \.self) { url in
                                TargetRow(url: url, disabled: scan.phase.isActive) {
                                    scan.removeTarget(url)
                                }
                            }
                        }
                        .padding(8)
                    }
                }
            }
            .frame(maxWidth: .infinity, minHeight: 128)
            .glassEffect(AppGlass.glass, in: .rect(cornerRadius: 20))
            .overlay(
                RoundedRectangle(cornerRadius: 20)
                    .strokeBorder(isDropTargeted ? Color.accentColor : Color.secondary.opacity(0.3),
                                  style: StrokeStyle(lineWidth: isDropTargeted ? 2 : 1,
                                                     dash: scan.targets.isEmpty ? [5] : []))
            )
            .dropDestination(for: URL.self) { urls, _ in
                guard !scan.phase.isActive else { return false }
                scan.addTargets(urls.filter(\.isFileURL))
                return true
            } isTargeted: { isDropTargeted = $0 }
        }
    }

    // MARK: Options + action

    private var optionsRow: some View {
        HStack(spacing: 16) {
            Toggle("Archives", isOn: $scanArchives)
            Toggle("Hidden files", isOn: $includeHidden)
            Toggle("PUA", isOn: $detectPUA)
                .help("Detect potentially unwanted applications (adware, hacking tools, etc.)")
            Spacer()
            if scan.phase.isActive {
                Button(role: .cancel) { scan.cancel() } label: {
                    Label("Stop", systemImage: "stop.fill").frame(minWidth: 90)
                }
                .controlSize(.large)
                .buttonStyle(.glass)
                .tint(.red)
            } else {
                Button { scan.start() } label: {
                    Label("Scan", systemImage: "magnifyingglass").frame(minWidth: 90)
                }
                .controlSize(.large)
                .buttonStyle(.glassProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(scan.targets.isEmpty || updater.clamscanMissing)
            }
        }
        .toggleStyle(.switch)
    }

    // MARK: Progress

    private var progressSection: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            VStack(alignment: .leading, spacing: 6) {
                switch scan.phase {
                case .counting, .loadingDatabase:
                    ProgressView().progressViewStyle(.linear)
                case .idle:
                    ProgressView(value: 0)
                default:
                    ProgressView(value: scan.progress)
                }

                HStack {
                    Text(statusText).font(.callout.weight(.medium))
                    Spacer()
                    if let start = scan.scanStart {
                        let end = scan.scanEnd ?? context.date
                        Text("Elapsed \(formatDuration(end.timeIntervalSince(start)))"
                             + (scan.eta.map { " · ~\(formatDuration($0)) left" } ?? ""))
                            .font(.callout.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
                HStack(spacing: 8) {
                    Text(scan.currentFile.isEmpty ? " " : scan.currentFile)
                        .font(.caption.monospaced())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer(minLength: 0)
                    // Big archives can take minutes; show that the scan is busy, not stuck.
                    if let since = scan.currentFileStart, context.date.timeIntervalSince(since) >= 5 {
                        Text("on this file \(formatDuration(context.date.timeIntervalSince(since)))")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.orange)
                            .fixedSize()
                    }
                }

                if scan.phase.isActive {
                    Label("Your Mac won't go to sleep until the scan finishes.", systemImage: "moon.zzz")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else if let report = scan.reportURL {
                    HStack(spacing: 10) {
                        Button("Open Report") { NSWorkspace.shared.open(report) }
                            .buttonStyle(.glass)
                        Button("Show in Finder") { NSWorkspace.shared.activateFileViewerSelecting([report]) }
                            .buttonStyle(.link)
                    }
                    .controlSize(.small)
                }
            }
        }
    }

    private var statusText: String {
        let n = { (i: Int) in i.formatted() }
        switch scan.phase {
        case .idle:
            return "Ready"
        case .counting:
            return "Counting files… \(n(scan.totalFiles))"
        case .loadingDatabase:
            return "Loading virus signatures… (\(n(scan.totalFiles)) files queued)"
        case .scanning:
            return "Scanned \(n(scan.scannedFiles)) of \(n(scan.totalFiles))"
                + " · \(scan.threats.count) infected"
                + (scan.errorCount > 0 ? " · \(scan.errorCount) errors" : "")
        case .finished:
            let base = scan.threats.isEmpty
                ? "✅ Scan complete — no threats found"
                : "⚠️ Scan complete — \(scan.threats.count) threat\(scan.threats.count == 1 ? "" : "s") found"
            return base + " (\(n(scan.scannedFiles)) files"
                + (scan.errorCount > 0 ? ", \(scan.errorCount) errors" : "") + ")"
        case .cancelled:
            return "Scan stopped after \(n(scan.scannedFiles)) of \(n(scan.totalFiles)) files"
        case .failed(let msg):
            return "❌ \(msg)"
        }
    }

    // MARK: Results

    private var resultsSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Picker("", selection: $tab) {
                    Text("Threats (\(scan.threats.count))").tag(ResultsTab.threats)
                    Text("Log").tag(ResultsTab.log)
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize()
                Spacer()
                if tab == .threats {
                    let actionable = selection.contains { id in
                        scan.threats.first { $0.id == id }?.status == .detected
                    }
                    Button("Reveal") { scan.reveal(selection) }.disabled(!actionable)
                    Button("Quarantine") { scan.quarantine(selection) }.disabled(!actionable)
                        .buttonStyle(.glass)
                        .tint(.orange)
                        .help("Move to ~/Library/Application Support/ClamAV GUI/Quarantine")
                    Button("Move to Trash") { scan.trash(selection) }.disabled(!actionable)
                } else {
                    Button("Copy Log") {
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(scan.log.joined(separator: "\n"), forType: .string)
                    }
                    .buttonStyle(.glass)
                    .disabled(scan.log.isEmpty)
                }
            }

            switch tab {
            case .threats: threatsTable
            case .log: logView
            }

            if scan.skippedDirectories > 0 {
                Label("\(scan.skippedDirectories) folder(s) couldn't be read. Grant this app Full Disk Access in System Settings › Privacy & Security to scan protected locations.",
                      systemImage: "lock")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var threatsTable: some View {
        Table(scan.threats, selection: $selection) {
            TableColumn("File") { t in
                VStack(alignment: .leading, spacing: 1) {
                    Text(t.fileName).fontWeight(.medium)
                    Text(t.path).font(.caption).foregroundStyle(.secondary)
                        .lineLimit(1).truncationMode(.middle)
                }
                .opacity(t.status == .detected ? 1 : 0.5)
            }
            TableColumn("Signature") { t in
                Text(t.signature).foregroundStyle(.red).textSelection(.enabled)
            }
            .width(min: 140, ideal: 200)
            TableColumn("Status") { t in Text(t.status.rawValue) }
                .width(min: 90, ideal: 110)
        }
        .contextMenu(forSelectionType: Threat.ID.self) { ids in
            Button("Reveal in Finder") { scan.reveal(ids) }
            Button("Quarantine") { scan.quarantine(ids) }
            Button("Move to Trash") { scan.trash(ids) }
            Divider()
            Button("Copy Path") {
                let paths = scan.threats.filter { ids.contains($0.id) }.map(\.path)
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(paths.joined(separator: "\n"), forType: .string)
            }
        }
        .overlay {
            if scan.threats.isEmpty {
                Text(scan.phase == .finished ? "No threats found 🎉" : "Infected files will appear here")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private var logView: some View {
        LogView(lines: scan.log)
    }

    // MARK: Helpers

    @MainActor
    static func chooseTargets() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = true
        panel.treatsFilePackagesAsDirectories = false
        panel.prompt = "Add"
        panel.message = "Choose files or folders to scan"
        if panel.runModal() == .OK {
            ScanModel.shared.addTargets(panel.urls)
        }
    }
}

struct TargetRow: View {
    let url: URL
    let disabled: Bool
    let onRemove: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
                .resizable().frame(width: 18, height: 18)
            Text(url.path.replacingOccurrences(of: NSHomeDirectory(), with: "~"))
                .lineLimit(1).truncationMode(.middle)
            Spacer()
            Button(action: onRemove) {
                Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .disabled(disabled)
        }
    }
}

struct LogView: View {
    let lines: [String]

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 1) {
                    ForEach(Array(lines.enumerated()), id: \.offset) { i, line in
                        Text(line)
                            .font(.caption.monospaced())
                            .foregroundStyle(line.hasSuffix("FOUND") ? Color.red : Color.primary)
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .id(i)
                    }
                }
                .padding(8)
            }
            .background(.background.secondary, in: .rect(cornerRadius: 6))
            .onChange(of: lines.count) { _, count in
                if count > 0 { proxy.scrollTo(count - 1, anchor: .bottom) }
            }
        }
    }
}

struct UpdateLogView: View {
    let updater: UpdateModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Update Virus Signatures").font(.headline)
                Spacer()
                if updater.isRunning { ProgressView().controlSize(.small) }
            }
            LogView(lines: updater.log)
                .frame(minWidth: 560, minHeight: 280)
            if let result = updater.lastResult {
                Text(result).foregroundStyle(updater.lastSucceeded ? Color.secondary : Color.orange)
            }
            HStack {
                Spacer()
                if updater.isRunning {
                    Button("Stop") { updater.cancel() }
                }
                Button("Close") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(16)
    }
}

struct QuickLocation {
    let name: String
    let url: URL

    static var all: [QuickLocation] {
        let fm = FileManager.default
        let home = fm.homeDirectoryForCurrentUser
        func dir(_ d: FileManager.SearchPathDirectory) -> URL? { fm.urls(for: d, in: .userDomainMask).first }
        return [
            QuickLocation(name: "Downloads", url: dir(.downloadsDirectory) ?? home.appendingPathComponent("Downloads")),
            QuickLocation(name: "Desktop", url: dir(.desktopDirectory) ?? home.appendingPathComponent("Desktop")),
            QuickLocation(name: "Documents", url: dir(.documentDirectory) ?? home.appendingPathComponent("Documents")),
            QuickLocation(name: "Home Folder", url: home),
            QuickLocation(name: "Applications", url: URL(fileURLWithPath: "/Applications")),
            QuickLocation(name: "Mail Downloads", url: home.appendingPathComponent("Library/Containers/com.apple.mail/Data/Library/Mail Downloads")),
        ]
    }
}
