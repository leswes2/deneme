import AVFoundation

/// Sessiz ses döngüsü: site açıkken iOS uygulamayı askıya almasın diye.
@MainActor
final class SiteKeepAlive {
    private var player: AVAudioPlayer?
    private var watchdog: Task<Void, Never>?

    func start() {
        stop()
        play()
        // Arama veya başka bir ses kesintisinden sonra yeniden başlat
        watchdog = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 3_000_000_000)
                if Task.isCancelled { break }
                if self?.player?.isPlaying != true { self?.play() }
            }
        }
    }

    func stop() {
        watchdog?.cancel()
        watchdog = nil
        player?.stop()
        player = nil
    }

    private func play() {
        do {
            let audio = AVAudioSession.sharedInstance()
            try audio.setCategory(.playback, options: [.mixWithOthers])
            try audio.setActive(true)
            let p = try AVAudioPlayer(data: Self.silence())
            p.numberOfLoops = -1
            p.play()
            player = p
        } catch {
            player = nil
        }
    }

    // 1 saniyelik sessiz WAV (8 kHz, tek kanal, 16 bit)
    private static func silence() -> Data {
        let rate: UInt32 = 8000
        let size: UInt32 = rate * 2
        var data = Data()
        func text(_ s: String) { data.append(contentsOf: Array(s.utf8)) }
        func u32(_ v: UInt32) { withUnsafeBytes(of: v.littleEndian) { data.append(contentsOf: $0) } }
        func u16(_ v: UInt16) { withUnsafeBytes(of: v.littleEndian) { data.append(contentsOf: $0) } }
        text("RIFF"); u32(36 + size); text("WAVE")
        text("fmt "); u32(16); u16(1); u16(1); u32(rate); u32(rate * 2); u16(2); u16(16)
        text("data"); u32(size)
        data.append(Data(count: Int(size)))
        return data
    }
}
