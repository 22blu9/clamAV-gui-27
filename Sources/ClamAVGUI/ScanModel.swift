import AppKit
import Foundation
import Observation
@preconcurrency import UserNotifications

enum ScanPhase: Equatable {
    case idle
    case counting
    case loadingDatabase
    case scanning
    case finished
    case cancelled
    case failed(String)

    var isActive: Bool {
        switch self {
        case .counting, .loadingDatabase, .scanning: return true
        default: return false
        }
    }
}

enum ThreatStatus: String {
    case detected = "Detected"
    case quarantined = "Quarantined"
    case trashed = "Moved to Trash"
    case deleted = "Deleted"
}

struct Threat: Identifiable, Hashable {
    let id = UUID()
    var path: String
    let signature: String
    var status: ThreatStatus = .detected
    var fileName: String { (path as NSString).lastPathComponent }
}

enum SettingsKey {
    static let scanArchives = "scanArchives"
    static let detectPUA = "detectPUA"
    static let includeHidden = "includeHidden"
    static let maxFileSizeMB = "maxFileSizeMB"
    static let extraArguments = "extraArguments"
}

@MainActor
@Observable
final class ScanModel {
    static let shared = ScanModel()

    // Inputs
    var targets: [URL] = []

    // State
    var phase: ScanPhase = .idle
    var totalFiles = 0
    var scannedFiles = 0
    var errorCount = 0
    var skippedDirectories = 0
    var currentFile = ""
    var threats: [Threat] = []
    var log: [String] = []
    var summary: [(key: String, value: String)] = []
    var scanStart: Date?
    var filesStart: Date?
    var scanEnd: Date?

    private var process: Process?
    private var token = CancelToken()
    private var inSummary = false
    private static let maxLogLines = 5000

    var progress: Double {
        guard totalFiles > 0 else { return 0 }
        return min(1, Double(scannedFiles) / Double(totalFiles))
    }

    var eta: TimeInterval? {
        guard phase == .scanning, let filesStart, scannedFiles > 20 else { return nil }
        let elapsed = Date().timeIntervalSince(filesStart)
        let rate = Double(scannedFiles) / elapsed
        guard rate > 0 else { return nil }
        return Double(totalFiles - scannedFiles) / rate
    }

    // MARK: Targets

    func addTargets(_ urls: [URL]) {
        for url in urls.map(\.standardizedFileURL) where !targets.contains(url) {
            targets.append(url)
        }
    }

    func removeTarget(_ url: URL) { targets.removeAll { $0 == url } }

    /// Used by Dock drops / "Open With": add and scan immediately.
    func scanNow(_ urls: [URL]) {
        guard !phase.isActive else { addTargets(urls); return }
        targets = []
        addTargets(urls)
        start()
    }

    // MARK: Scan

    func start() {
        guard !phase.isActive, !targets.isEmpty else { return }
        guard let clamscan = ClamAV.clamscan else {
            phase = .failed("clamscan not found. Install with `brew install clamav`, or set its folder in Settings.")
            return
        }

        reset()
        phase = .counting
        scanStart = Date()
        let token = CancelToken()
        self.token = token

        let defaults = UserDefaults.standard
        let includeHidden = defaults.object(forKey: SettingsKey.includeHidden) as? Bool ?? true
        let targets = self.targets
        let listURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("clamav-gui-\(UUID().uuidString).txt")

        Task.detached(priority: .userInitiated) {
            let result = Self.enumerate(targets: targets, includeHidden: includeHidden,
                                        listURL: listURL, token: token) { count in
                DispatchQueue.main.async {
                    MainActor.assumeIsolated { ScanModel.shared.totalFiles = count }
                }
            }
            await MainActor.run {
                let model = ScanModel.shared
                guard !token.isCancelled else {
                    try? FileManager.default.removeItem(at: listURL)
                    return
                }
                model.totalFiles = result.files
                model.skippedDirectories = result.unreadable
                if result.files == 0 {
                    try? FileManager.default.removeItem(at: listURL)
                    model.appendLog("No readable files found in the selected locations.")
                    model.finish(exitCode: 0)
                } else {
                    model.runClamscan(clamscan, listURL: listURL, token: token)
                }
            }
        }
    }

    func cancel() {
        guard phase.isActive else { return }
        token.cancel()
        process?.terminate()
        phase = .cancelled
        scanEnd = Date()
        currentFile = ""
        appendLog("Scan cancelled.")
    }

    private func reset() {
        totalFiles = 0
        scannedFiles = 0
        errorCount = 0
        skippedDirectories = 0
        currentFile = ""
        threats = []
        log = []
        summary = []
        inSummary = false
        scanStart = nil
        filesStart = nil
        scanEnd = nil
        NSApp.dockTile.badgeLabel = nil
    }

    private func arguments(listURL: URL) -> [String] {
        let d = UserDefaults.standard
        var args = ["--stdout", "--file-list=\(listURL.path)"]
        if !(d.object(forKey: SettingsKey.scanArchives) as? Bool ?? true) {
            args.append("--scan-archive=no")
        }
        if d.bool(forKey: SettingsKey.detectPUA) { args.append("--detect-pua=yes") }
        let maxMB = d.integer(forKey: SettingsKey.maxFileSizeMB)
        if maxMB > 0 {
            args.append("--max-filesize=\(maxMB)M")
            args.append("--max-scansize=\(max(maxMB * 4, 400))M")
        }
        if let extra = d.string(forKey: SettingsKey.extraArguments) {
            args += extra.split(separator: " ").map(String.init)
        }
        return args
    }

    private func runClamscan(_ clamscan: URL, listURL: URL, token: CancelToken) {
        phase = .loadingDatabase
        let p = Process()
        p.executableURL = clamscan
        p.arguments = arguments(listURL: listURL)
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = pipe
        appendLog("$ clamscan " + (p.arguments ?? []).joined(separator: " "))

        // Finish only after both process exit AND the pipe hits EOF, so no output is lost.
        let group = DispatchGroup()
        group.enter()
        group.enter()
        _ = LineReader(handle: pipe.fileHandleForReading, onLines: { lines in
            DispatchQueue.main.async {
                MainActor.assumeIsolated { ScanModel.shared.ingest(lines, token: token) }
            }
        }, onEOF: { group.leave() })
        p.terminationHandler = { _ in group.leave() }
        group.notify(queue: .main) {
            MainActor.assumeIsolated {
                try? FileManager.default.removeItem(at: listURL)
                let model = ScanModel.shared
                guard !token.isCancelled else { return }
                model.finish(exitCode: p.terminationStatus)
            }
        }

        do {
            try p.run()
            process = p
        } catch {
            phase = .failed("Could not launch clamscan: \(error.localizedDescription)")
        }
    }

    private func ingest(_ lines: [String], token: CancelToken) {
        guard !token.isCancelled else { return }
        for line in lines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty { continue }

            if trimmed.hasPrefix("----------- SCAN SUMMARY") { inSummary = true; appendLog(trimmed); continue }
            if inSummary {
                if let r = trimmed.range(of: ": ") {
                    summary.append((String(trimmed[..<r.lowerBound]),
                                    String(trimmed[r.upperBound...]).trimmingCharacters(in: .whitespaces)))
                }
                appendLog(trimmed)
                continue
            }

            // Result lines look like "<path>: <status>". Paths may contain ": ", so split on the last one.
            guard trimmed.hasPrefix("/"), let sep = trimmed.range(of: ": ", options: .backwards) else {
                appendLog(trimmed)
                continue
            }
            let path = String(trimmed[..<sep.lowerBound])
            let status = String(trimmed[sep.upperBound...])

            if phase == .loadingDatabase {
                phase = .scanning
                filesStart = Date()
            }
            currentFile = path

            if status.hasSuffix(" FOUND") {
                let sig = String(status.dropLast(" FOUND".count))
                threats.append(Threat(path: path, signature: sig))
                scannedFiles += 1
                appendLog(trimmed)
                NSApp.dockTile.badgeLabel = "\(threats.count)"
            } else if status.hasSuffix("ERROR") || status.contains("Access denied") || status.contains("Can't") {
                errorCount += 1
                scannedFiles += 1
                appendLog(trimmed)
            } else {
                // OK, Empty file, Symbolic link, Excluded, etc.
                scannedFiles += 1
            }
        }
    }

    private func finish(exitCode: Int32) {
        process = nil
        scanEnd = Date()
        currentFile = ""
        // clamscan: 0 = clean, 1 = virus found, 2 = some error(s)
        if exitCode == 2 && scannedFiles == 0 {
            let reason = log.last(where: { $0.localizedCaseInsensitiveContains("error") })
                ?? "clamscan exited with an error. See the log."
            phase = .failed(reason)
        } else {
            phase = .finished
            scannedFiles = max(scannedFiles, totalFiles)
        }
        notifyFinished()
    }

    private func appendLog(_ line: String) {
        log.append(line)
        if log.count > Self.maxLogLines { log.removeFirst(log.count - Self.maxLogLines) }
    }

    // MARK: Enumeration (background)

    struct EnumerationResult: Sendable { var files: Int; var unreadable: Int }

    /// Walks the targets, writes every regular file path to `listURL` (one per line),
    /// and returns the count. Doing this up front gives clamscan an exact total for the progress bar.
    nonisolated static func enumerate(targets: [URL], includeHidden: Bool, listURL: URL,
                                      token: CancelToken,
                                      progress: @escaping @Sendable (Int) -> Void) -> EnumerationResult {
        let fm = FileManager.default
        fm.createFile(atPath: listURL.path, contents: nil)
        guard let out = try? FileHandle(forWritingTo: listURL) else { return .init(files: 0, unreadable: 0) }
        defer { try? out.close() }

        var count = 0
        var unreadable = 0
        var buffer = Data()
        var seen = Set<String>()

        func add(_ path: String) {
            guard !path.contains("\n"), seen.insert(path).inserted else { return }
            buffer.append(contentsOf: Array(path.utf8))
            buffer.append(0x0A)
            count += 1
            if count % 2000 == 0 { progress(count) }
            if buffer.count > 256_000 { out.write(buffer); buffer.removeAll(keepingCapacity: true) }
        }

        // Paths that would double-count (firmlinks) or aren't real files.
        let skipPrefixes = ["/System/Volumes", "/dev", "/private/var/vm", "/Volumes/.timemachine"]
        let keys: [URLResourceKey] = [.isRegularFileKey, .isSymbolicLinkKey, .isDirectoryKey]

        for target in targets {
            if token.isCancelled { break }
            let rv = try? target.resourceValues(forKeys: Set(keys))
            if rv?.isRegularFile == true { add(target.path); continue }
            guard rv?.isDirectory == true else { continue }

            let scanningVolumes = target.path.hasPrefix("/Volumes")
            let options: FileManager.DirectoryEnumerationOptions = includeHidden ? [] : [.skipsHiddenFiles]
            guard let e = fm.enumerator(at: target, includingPropertiesForKeys: keys, options: options,
                                        errorHandler: { _, _ in unreadable += 1; return true }) else { continue }
            while let item = e.nextObject() as? URL {
                if token.isCancelled { break }
                let path = item.path
                guard let v = try? item.resourceValues(forKeys: Set(keys)) else { continue }
                if v.isSymbolicLink == true { continue }
                if v.isDirectory == true {
                    if skipPrefixes.contains(where: { path.hasPrefix($0) })
                        || (!scanningVolumes && path == "/Volumes") {
                        e.skipDescendants()
                    }
                    continue
                }
                if v.isRegularFile == true { add(path) }
            }
        }
        if !buffer.isEmpty { out.write(buffer) }
        progress(count)
        return .init(files: count, unreadable: unreadable)
    }

    // MARK: Threat actions

    static var quarantineDirectory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("ClamAV GUI/Quarantine", isDirectory: true)
    }

    func quarantine(_ ids: Set<Threat.ID>) {
        let fm = FileManager.default
        let dir = Self.quarantineDirectory
        try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
        for i in threats.indices where ids.contains(threats[i].id) && threats[i].status == .detected {
            let src = URL(fileURLWithPath: threats[i].path)
            let dest = dir.appendingPathComponent("\(stamp)_\(UUID().uuidString.prefix(8))_\(src.lastPathComponent).quarantine")
            do {
                try fm.moveItem(at: src, to: dest)
                // Strip execute/write permissions from the quarantined copy.
                try? fm.setAttributes([.posixPermissions: 0o400], ofItemAtPath: dest.path)
                let entry = "\(stamp)\t\(threats[i].signature)\t\(src.path)\t->\t\(dest.lastPathComponent)\n"
                appendQuarantineManifest(entry, in: dir)
                threats[i].status = .quarantined
                appendLog("Quarantined: \(src.path)")
            } catch {
                presentError("Couldn't quarantine \(src.lastPathComponent)", error)
            }
        }
    }

    func trash(_ ids: Set<Threat.ID>) {
        for i in threats.indices where ids.contains(threats[i].id) && threats[i].status == .detected {
            let url = URL(fileURLWithPath: threats[i].path)
            do {
                try FileManager.default.trashItem(at: url, resultingItemURL: nil)
                threats[i].status = .trashed
                appendLog("Moved to Trash: \(url.path)")
            } catch {
                presentError("Couldn't move \(url.lastPathComponent) to the Trash", error)
            }
        }
    }

    func reveal(_ ids: Set<Threat.ID>) {
        let urls = threats.filter { ids.contains($0.id) && $0.status == .detected }
            .map { URL(fileURLWithPath: $0.path) }
        if !urls.isEmpty { NSWorkspace.shared.activateFileViewerSelecting(urls) }
    }

    private func appendQuarantineManifest(_ entry: String, in dir: URL) {
        let manifest = dir.appendingPathComponent("quarantine-log.tsv")
        if let h = try? FileHandle(forWritingTo: manifest) {
            h.seekToEndOfFile()
            h.write(Data(entry.utf8))
            try? h.close()
        } else {
            try? Data(entry.utf8).write(to: manifest)
        }
    }

    private func presentError(_ title: String, _ error: Error) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = error.localizedDescription
        alert.alertStyle = .warning
        alert.runModal()
    }

    // MARK: Notification

    private func notifyFinished() {
        guard Bundle.main.bundleIdentifier != nil, !NSApp.isActive else { return }
        let center = UNUserNotificationCenter.current()
        let infected = threats.count
        center.requestAuthorization(options: [.alert, .sound]) { granted, _ in
            guard granted else { return }
            let content = UNMutableNotificationContent()
            content.title = infected > 0 ? "Threats found: \(infected)" : "Scan complete"
            content.body = infected > 0 ? "Open ClamAV GUI to review the infected files."
                                        : "No threats were found."
            content.sound = .default
            UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
        }
    }
}
