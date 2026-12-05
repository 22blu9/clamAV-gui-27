import Foundation

/// Locates the ClamAV command-line tools and reads version / signature info.
enum ClamAV {
    /// GUI apps don't inherit the shell's PATH, so search the usual install locations.
    static let searchDirectories = [
        "/opt/homebrew/bin",   // Homebrew, Apple Silicon
        "/usr/local/bin",      // Homebrew, Intel
        "/opt/local/bin",      // MacPorts
        "/usr/bin",
    ]

    static let binDirectoryKey = "clamBinDirectory"

    static func tool(_ name: String) -> URL? {
        var dirs = searchDirectories
        if let custom = UserDefaults.standard.string(forKey: binDirectoryKey),
           !custom.trimmingCharacters(in: .whitespaces).isEmpty {
            dirs.insert((custom as NSString).expandingTildeInPath, at: 0)
        }
        for dir in dirs {
            let url = URL(fileURLWithPath: dir).appendingPathComponent(name)
            if FileManager.default.isExecutableFile(atPath: url.path) { return url }
        }
        return nil
    }

    static var clamscan: URL? { tool("clamscan") }
    static var freshclam: URL? { tool("freshclam") }

    struct VersionInfo: Equatable {
        var engine: String
        var signatureVersion: String?
        var signatureDate: String?
    }

    /// Parses `clamscan --version`, e.g. "ClamAV 1.5.5/28202/Sat Dec  5 01:24:21 2026".
    static func versionInfo() -> VersionInfo? {
        guard let clamscan else { return nil }
        let p = Process()
        p.executableURL = clamscan
        p.arguments = ["--version"]
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = Pipe()
        do { try p.run() } catch { return nil }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        p.waitUntilExit()
        guard var line = String(data: data, encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines), !line.isEmpty else { return nil }
        if line.hasPrefix("ClamAV ") { line.removeFirst("ClamAV ".count) }
        let parts = line.split(separator: "/", maxSplits: 2).map(String.init)
        return VersionInfo(
            engine: parts.first ?? line,
            signatureVersion: parts.count > 1 ? parts[1] : nil,
            signatureDate: parts.count > 2
                ? parts[2].replacingOccurrences(of: "  ", with: " ") : nil
        )
    }
}

/// Thread-safe cancellation flag shared with background work.
final class CancelToken: @unchecked Sendable {
    private let lock = NSLock()
    private var _cancelled = false
    var isCancelled: Bool { lock.withLock { _cancelled } }
    func cancel() { lock.withLock { _cancelled = true } }
}

/// Reads a pipe and delivers complete lines (split on \n or \r) in batches.
final class LineReader: @unchecked Sendable {
    private var buffer = Data()
    private let onLines: @Sendable ([String]) -> Void
    private let onEOF: @Sendable () -> Void

    init(handle: FileHandle,
         onLines: @escaping @Sendable ([String]) -> Void,
         onEOF: @escaping @Sendable () -> Void) {
        self.onLines = onLines
        self.onEOF = onEOF
        // readabilityHandler callbacks are serialized, so `buffer` needs no lock.
        handle.readabilityHandler = { [self] h in
            let data = h.availableData
            if data.isEmpty {
                h.readabilityHandler = nil
                flush()
                self.onEOF()
            } else {
                append(data)
            }
        }
    }

    private func append(_ data: Data) {
        buffer.append(data)
        var lines: [String] = []
        var start = buffer.startIndex
        for i in buffer.indices where buffer[i] == 0x0A || buffer[i] == 0x0D {
            if i > start {
                lines.append(String(decoding: buffer[start..<i], as: UTF8.self))
            }
            start = buffer.index(after: i)
        }
        buffer.removeSubrange(buffer.startIndex..<start)
        if !lines.isEmpty { onLines(lines) }
    }

    private func flush() {
        if !buffer.isEmpty {
            onLines([String(decoding: buffer, as: UTF8.self)])
            buffer.removeAll()
        }
    }
}

func formatDuration(_ seconds: TimeInterval) -> String {
    let s = max(0, Int(seconds.rounded()))
    if s >= 3600 { return String(format: "%d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60) }
    return String(format: "%d:%02d", s / 60, s % 60)
}
