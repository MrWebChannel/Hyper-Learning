import Foundation

/// The sound behind a drawn wave: reading and writing WAV data, and picking the slice that is being heard now.
/// Plain arithmetic, so the wave on screen is the real sound and not an animation.
struct SoundClip {
    var samples: [Float]
    var rate: Double

    private(set) var peak: Float

    init(samples: [Float], rate: Double) {
        self.samples = samples
        self.rate = rate
        self.peak = samples.reduce(0) { max($0, abs($1)) }
    }

    /// Reads 16-bit or 32-bit float PCM WAV data; several channels are read as the first one.
    init?(wav: Data) {
        let b = [UInt8](wav)
        func u16(_ i: Int) -> Int { Int(b[i]) | Int(b[i + 1]) << 8 }
        func u32(_ i: Int) -> Int { u16(i) | u16(i + 2) << 16 }
        func tag(_ i: Int) -> String { String(decoding: b[i..<i + 4], as: UTF8.self) }
        guard b.count > 44, tag(0) == "RIFF", tag(8) == "WAVE" else { return nil }
        var format = 0, channels = 1, rate = 0, bits = 0
        var i = 12
        while i + 8 <= b.count {
            let name = tag(i), start = i + 8
            // A length that runs past the end (streamed files write 0 or a huge number) means "to the end".
            var size = u32(i + 4)
            if name == "data", size == 0 || start + size > b.count { size = b.count - start }
            if name == "fmt ", start + 16 <= b.count {
                format = u16(start)
                channels = max(1, u16(start + 2))
                rate = u32(start + 4)
                bits = u16(start + 14)
                if format == 0xFFFE, start + 26 <= b.count { format = u16(start + 24) }   // extensible: the real format
            } else if name == "data" {
                guard rate > 0 else { return nil }
                let step = channels * bits / 8
                guard step > 0 else { return nil }
                var out: [Float] = []
                out.reserveCapacity(size / step)
                var at = start
                while at + step <= start + size {
                    if format == 1, bits == 16 {
                        out.append(Float(Int16(bitPattern: UInt16(u16(at)))) / 32768)
                    } else if format == 3, bits == 32 {
                        out.append(Float(bitPattern: UInt32(u32(at))))
                    } else {
                        return nil
                    }
                    at += step
                }
                self.init(samples: out, rate: Double(rate))
                return
            }
            i = start + size + (size & 1)
        }
        return nil
    }

    /// The clip as 16-bit mono WAV data, for the audio player.
    var wav: Data {
        var d = Data()
        func put(_ s: String) { d.append(contentsOf: Array(s.utf8)) }
        func put32(_ v: Int) { for k in 0..<4 { d.append(UInt8((v >> (8 * k)) & 0xFF)) } }
        func put16(_ v: Int) { for k in 0..<2 { d.append(UInt8((v >> (8 * k)) & 0xFF)) } }
        let bytes = samples.count * 2, hz = Int(rate)
        put("RIFF"); put32(36 + bytes); put("WAVE")
        put("fmt "); put32(16); put16(1); put16(1); put32(hz); put32(hz * 2); put16(2); put16(16)
        put("data"); put32(bytes)
        for s in samples { put16(Int(UInt16(bitPattern: Int16(max(-1, min(1, s)) * 32767)))) }
        return d
    }

    /// What is being heard at `time`: `points` values between -1 and 1 across a slice of the sound.
    func window(at time: Double, seconds: Double = 0.045, points: Int = 180) -> [Float] {
        let middle = Int(time * rate), half = Int(seconds * rate / 2)
        return Self.pick(samples, from: middle - half, to: middle + half, points: points, peak: peak)
    }

    static func pick(_ s: [Float], from: Int, to: Int, points: Int, peak: Float) -> [Float] {
        guard points > 1, to > from, !s.isEmpty else { return [] }
        let gain = 1 / max(peak, 0.02)
        return (0..<points).map { k in
            let i = from + (to - from) * k / (points - 1)
            return s.indices.contains(i) ? max(-1, min(1, s[i] * gain)) : 0
        }
    }
}

/// The last moment of the learner's microphone, for their own wave. Nothing is kept beyond a fifth of a second.
/// The microphone writes from its own thread and the screen reads, so a lock guards it.
final class MicWave: @unchecked Sendable {
    static let shared = MicWave()
    private let lock = NSLock()
    private var recent: [Float] = []
    private var rate = 48_000.0

    func push(_ samples: [Float], rate: Double) {
        lock.lock()
        defer { lock.unlock() }
        self.rate = rate
        recent.append(contentsOf: samples)
        let keep = Int(rate / 5)
        if recent.count > keep { recent.removeFirst(recent.count - keep) }
    }

    func clear() {
        lock.lock()
        recent = []
        lock.unlock()
    }

    func window(points: Int = 180) -> [Float] {
        lock.lock()
        let s = recent, hz = rate
        lock.unlock()
        let peak = s.reduce(Float(0)) { max($0, abs($1)) }
        return SoundClip.pick(s, from: s.count - Int(hz * 0.045), to: s.count, points: points, peak: max(peak, 0.05))
    }
}
