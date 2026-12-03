import AVFoundation
import Foundation

struct Recording: Identifiable, Hashable {
    let url: URL
    let date: Date
    let duration: TimeInterval
    var id: URL { url }
    var name: String { url.deletingPathExtension().lastPathComponent }
}

/// Recordings live in Documents/Recordings, which the Files app can see.
struct RecordingStore {
    private(set) var items: [Recording] = []

    static var folder: URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = docs.appendingPathComponent("Recordings", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    init() { refresh() }

    mutating func refresh() {
        let fm = FileManager.default
        let files = (try? fm.contentsOfDirectory(at: RecordingStore.folder,
                                                  includingPropertiesForKeys: [.creationDateKey])) ?? []
        items = files.filter { $0.pathExtension == "m4a" }.map { url in
            let date = (try? url.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast
            let duration = (try? AVAudioFile(forReading: url)).map { Double($0.length) / $0.fileFormat.sampleRate } ?? 0
            return Recording(url: url, date: date, duration: duration)
        }
        .sorted { $0.date > $1.date }
    }

    func newURL() -> URL {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH.mm.ss"
        return RecordingStore.folder.appendingPathComponent("Synthia \(f.string(from: Date())).m4a")
    }

    mutating func delete(_ r: Recording) {
        try? FileManager.default.removeItem(at: r.url)
        refresh()
    }

    mutating func rename(_ r: Recording, to name: String) {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "/", with: "-")
        guard !clean.isEmpty else { return }
        let dest = RecordingStore.folder.appendingPathComponent(clean).appendingPathExtension("m4a")
        guard !FileManager.default.fileExists(atPath: dest.path) else { return }
        try? FileManager.default.moveItem(at: r.url, to: dest)
        refresh()
    }
}
