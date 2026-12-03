import AVFoundation
import SynthiaCore

/// Loads the recorded piano (public-domain VCSL Steinway B) from the app bundle.
///
/// Files are named like `C4-v3.mp3` or `Gs2-v4.mp3`: note, octave and dynamic
/// layer (v2 soft, v3 medium, v4 loud). C4 is MIDI note 60.
enum PianoLoader {
    static func load() -> PianoBank? {
        guard let dir = Bundle.main.url(forResource: "piano", withExtension: nil),
              let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)
        else { return nil }
        let bank = PianoBank()
        var loaded = 0
        for url in files where url.pathExtension.lowercased() == "mp3" {
            guard let id = parse(url.deletingPathExtension().lastPathComponent),
                  let audio = decode(url) else { continue }
            bank.add(root: id.0, layer: id.1, left: audio.0, right: audio.1, sampleRate: audio.2)
            loaded += 1
        }
        return loaded > 0 ? bank : nil
    }

    static func parse(_ name: String) -> (Int, Int)? {
        let parts = name.split(separator: "-")
        guard parts.count == 2, let v = Int(parts[1].dropFirst()) else { return nil }
        var noteText = String(parts[0])
        let sharp = noteText.contains("s")
        noteText = noteText.replacingOccurrences(of: "s", with: "")
        guard let letter = noteText.first, let octave = Int(noteText.dropFirst()) else { return nil }
        let base: [Character: Int] = ["C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11]
        guard let pc = base[letter] else { return nil }
        let note = (octave + 1) * 12 + pc + (sharp ? 1 : 0)
        return (note, max(0, v - 2))
    }

    static func decode(_ url: URL) -> ([Float], [Float], Float)? {
        guard let file = try? AVAudioFile(forReading: url) else { return nil }
        let format = file.processingFormat
        let frames = AVAudioFrameCount(file.length)
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames),
              (try? file.read(into: buffer)) != nil,
              let data = buffer.floatChannelData else { return nil }
        let n = Int(buffer.frameLength)
        let left = Array(UnsafeBufferPointer(start: data[0], count: n))
        let right = format.channelCount > 1 ? Array(UnsafeBufferPointer(start: data[1], count: n)) : left
        return (left, right, Float(format.sampleRate))
    }
}
