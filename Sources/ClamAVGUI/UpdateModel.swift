import Foundation
import Observation

/// Runs `freshclam` to update virus signatures and tracks engine/database version.
@MainActor
@Observable
final class UpdateModel {
    static let shared = UpdateModel()

    var version: ClamAV.VersionInfo?
    var isRunning = false
    var log: [String] = []
    var lastResult: String?
    var lastSucceeded = true
    var clamscanMissing = false

    private var process: Process?

    func refreshVersion() {
        Task.detached {
            let info = ClamAV.versionInfo()
            let missing = ClamAV.clamscan == nil
            await MainActor.run {
                UpdateModel.shared.version = info
                UpdateModel.shared.clamscanMissing = missing
            }
        }
    }

    func update() {
        guard !isRunning else { return }
        guard let freshclam = ClamAV.freshclam else {
            lastSucceeded = false
            lastResult = "freshclam not found. Install with `brew install clamav`."
            return
        }
        isRunning = true
        log = []
        lastResult = nil

        let p = Process()
        p.executableURL = freshclam
        p.arguments = ["--stdout", "--no-warnings"]
        let pipe = Pipe()
        p.standardOutput = pipe
        p.standardError = pipe
        log.append("$ freshclam " + (p.arguments ?? []).joined(separator: " "))

        let group = DispatchGroup()
        group.enter()
        group.enter()
        _ = LineReader(handle: pipe.fileHandleForReading, onLines: { lines in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    let m = UpdateModel.shared
                    for l in lines {
                        let t = l.trimmingCharacters(in: .whitespaces)
                        // freshclam redraws progress bars with \r; keep only the latest one.
                        if t.isEmpty { continue }
                        if t.contains("[") && t.contains("]") && t.contains("%"),
                           let last = m.log.last, last.contains("%") && last.contains("[") {
                            m.log[m.log.count - 1] = t
                        } else {
                            m.log.append(t)
                        }
                    }
                }
            }
        }, onEOF: { group.leave() })
        p.terminationHandler = { _ in group.leave() }
        group.notify(queue: .main) {
            MainActor.assumeIsolated {
                let m = UpdateModel.shared
                m.isRunning = false
                m.process = nil
                let status = p.terminationStatus
                m.lastSucceeded = status == 0
                if status == 0 {
                    let upToDate = m.log.contains { $0.contains("is up-to-date") }
                    let updated = m.log.contains { $0.contains("updated (version") }
                    m.lastResult = updated ? "Signatures updated." :
                        (upToDate ? "Signatures are already up to date." : "freshclam finished.")
                } else {
                    let err = m.log.last { $0.localizedCaseInsensitiveContains("error") }
                    m.lastResult = err ?? "freshclam exited with status \(status). See the log."
                }
                m.refreshVersion()
            }
        }
        do {
            try p.run()
            process = p
        } catch {
            isRunning = false
            lastSucceeded = false
            lastResult = "Could not launch freshclam: \(error.localizedDescription)"
        }
    }

    func cancel() { process?.terminate() }
}
