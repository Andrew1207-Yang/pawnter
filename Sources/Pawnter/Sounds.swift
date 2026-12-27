import AVFoundation

/// Original sounds, synthesised at launch. No audio files.
final class Sounds {
    var enabled = false, volume = 0.5
    private lazy var pat = Sounds.player(Sounds.patSamples())
    private lazy var meows = [1.0, 1.12, 0.9].map { Sounds.player(Sounds.meowSamples(pitch: $0)) }

    func play(_ cue: Cue, force: Bool = false) {
        guard enabled || force, let p = cue == .pat ? pat : meows.randomElement()! else { return }
        p.volume = Float(volume); p.currentTime = 0; p.play()
    }

    static let rate = 44100.0

    /// A buzzy voice sliding up then down in pitch, through three moving vowel filters: "mee-ah-oo".
    static func meowSamples(pitch: Double) -> [Double] {
        let n = Int(rate * 0.62)
        func glide(_ stops: [(Double, Double)], _ u: Double) -> Double {
            for (a, b) in zip(stops, stops.dropFirst()) where u <= b.0 { return a.1 + (b.1 - a.1) * (u - a.0) / (b.0 - a.0) }
            return stops.last!.1
        }
        var phase = 0.0, out = [Double](repeating: 0, count: n)
        var mem = [[Double]](repeating: [0, 0], count: 3)
        for i in 0..<n {
            let u = Double(i) / Double(n)
            let f0 = pitch * glide([(0, 480), (0.3, 720), (0.6, 640), (1, 400)], u) * (1 + 0.012 * sin(u * 0.62 * 2 * .pi * 6.5))
            phase = (phase + f0 / rate).truncatingRemainder(dividingBy: 1)
            var voice = 0.0
            for h in 1...12 where Double(h) * f0 < 12000 { voice += sin(2 * .pi * phase * Double(h)) / Double(h) }
            let formants = [(glide([(0, 420), (0.45, 1050), (1, 480)], u), 1.0), (glide([(0, 2500), (0.45, 1750), (1, 950)], u), 0.7), (3300.0, 0.25)]
            var s = 0.0
            for (j, f) in formants.enumerated() {
                let r = exp(-.pi * 160 / rate), c = 2 * r * cos(2 * .pi * f.0 / rate)
                let y = (1 - r) * voice + c * mem[j][0] - r * r * mem[j][1]
                mem[j] = [y, mem[j][0]]; s += y * f.1
            }
            out[i] = s * min(1, u / 0.12) * pow(min(1, (1 - u) / 0.45), 1.4)
        }
        return normalised(out, 0.7)
    }

    static func patSamples() -> [Double] {
        var phase = 0.0
        return normalised((0..<Int(rate * 0.09)).map { i in
            let t = Double(i) / rate
            phase += (150 + 260 * exp(-t * 60)) / rate
            return (sin(2 * .pi * phase) + Double.random(in: -1...1) * 0.25 * exp(-t * 220)) * exp(-t * 45) * min(1, t * 900)
        }, 0.5)
    }

    private static func normalised(_ x: [Double], _ peak: Double) -> [Double] {
        let m = x.map(abs).max() ?? 1
        return x.map { $0 / max(m, 1e-9) * peak }
    }

    static func wav(_ x: [Double]) -> Data {
        var d = Data()
        func u32(_ v: Int) { withUnsafeBytes(of: UInt32(v).littleEndian) { d.append(contentsOf: $0) } }
        func u16(_ v: Int) { withUnsafeBytes(of: UInt16(v).littleEndian) { d.append(contentsOf: $0) } }
        d.append(contentsOf: Array("RIFF".utf8)); u32(36 + x.count * 2); d.append(contentsOf: Array("WAVEfmt ".utf8))
        u32(16); u16(1); u16(1); u32(Int(rate)); u32(Int(rate) * 2); u16(2); u16(16)
        d.append(contentsOf: Array("data".utf8)); u32(x.count * 2)
        for s in x { withUnsafeBytes(of: Int16(max(-1, min(1, s)) * 32767).littleEndian) { d.append(contentsOf: $0) } }
        return d
    }

    private static func player(_ x: [Double]) -> AVAudioPlayer? {
        let p = try? AVAudioPlayer(data: wav(x)); p?.prepareToPlay(); return p
    }
}
