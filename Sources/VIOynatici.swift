import SwiftUI
import AVKit
import Combine

final class VIPlayerLayerView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
}

// Tek AVPlayer + tek katman: PiP ve arka planda çalma için gerekli
@MainActor
final class VIOynatici: NSObject, ObservableObject, AVPictureInPictureControllerDelegate {
    static let ortak = VIOynatici()

    let oynatici = AVPlayer()
    let gorunum = VIPlayerLayerView()

    @Published private(set) var liste: [VIKayit] = []
    @Published private(set) var indeks = 0
    @Published private(set) var caliyor = false
    @Published private(set) var ilerleme: Double = 0
    @Published private(set) var pipAktif = false
    @Published var tamEkran = false

    private var pip: AVPictureInPictureController?
    private var bitisAbonelik: AnyCancellable?
    private var zamanGozcu: Any?
    private var durumGozcu: NSKeyValueObservation?

    var pipDestekli: Bool { pip != nil }

    var simdiki: VIKayit? {
        liste.indices.contains(indeks) ? liste[indeks] : nil
    }

    private override init() {
        super.init()
        gorunum.playerLayer.player = oynatici
        gorunum.playerLayer.videoGravity = .resizeAspect
        gorunum.backgroundColor = .black

        if AVPictureInPictureController.isPictureInPictureSupported() {
            let kontrol = AVPictureInPictureController(playerLayer: gorunum.playerLayer)
            kontrol?.delegate = self
            kontrol?.canStartPictureInPictureAutomaticallyFromInline = true
            pip = kontrol
        }

        durumGozcu = oynatici.observe(\.timeControlStatus, options: [.initial, .new]) { [weak self] p, _ in
            let durum = p.timeControlStatus
            Task { @MainActor in
                self?.caliyor = durum != .paused
            }
        }

        zamanGozcu = oynatici.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.5, preferredTimescale: 600),
            queue: .main
        ) { [weak self] zaman in
            let simdi = zaman.seconds
            Task { @MainActor in
                guard let self else { return }
                let toplam = self.oynatici.currentItem?.duration.seconds ?? 0
                if toplam.isFinite, toplam > 0, simdi.isFinite {
                    self.ilerleme = min(max(simdi / toplam, 0), 1)
                }
            }
        }

        bitisAbonelik = NotificationCenter.default
            .publisher(for: .AVPlayerItemDidPlayToEndTime)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] bildirim in
                let kimlik = (bildirim.object as? AVPlayerItem).map { ObjectIdentifier($0) }
                Task { @MainActor in
                    guard let self, let kimlik,
                          let mevcut = self.oynatici.currentItem,
                          ObjectIdentifier(mevcut) == kimlik else { return }
                    self.sonraki(otomatik: true)
                }
            }
    }

    // MARK: - Kontrol
    func baslat(liste: [VIKayit], index: Int) {
        guard !liste.isEmpty else { return }
        self.liste = liste
        sesOturumuAc()
        yukle(index)
    }

    private func sesOturumuAc() {
        let oturum = AVAudioSession.sharedInstance()
        try? oturum.setCategory(.playback, mode: .moviePlayback)
        try? oturum.setActive(true)
    }

    private func yukle(_ i: Int) {
        guard !liste.isEmpty else { return }
        let n = liste.count
        indeks = ((i % n) + n) % n
        let url = VIKutuphane.ortak.videoURL(liste[indeks])
        oynatici.replaceCurrentItem(with: AVPlayerItem(url: url))
        ilerleme = 0
        oynatici.play()
    }

    func sonraki(otomatik: Bool = false) {
        if otomatik && liste.count == 1 {
            oynatici.seek(to: .zero)
            oynatici.play()
            return
        }
        yukle(indeks + 1)
    }

    func onceki() {
        yukle(indeks - 1)
    }

    func oynatDuraklat() {
        if oynatici.timeControlStatus == .paused {
            oynatici.play()
        } else {
            oynatici.pause()
        }
    }

    func git(_ oran: Double) {
        let toplam = oynatici.currentItem?.duration.seconds ?? 0
        guard toplam.isFinite, toplam > 0 else { return }
        ilerleme = oran
        oynatici.seek(to: CMTime(seconds: oran * toplam, preferredTimescale: 600),
                      toleranceBefore: .zero, toleranceAfter: .zero)
    }

    func pipDegistir() {
        guard let pip else { return }
        if pip.isPictureInPictureActive {
            pip.stopPictureInPicture()
        } else if pip.isPictureInPicturePossible {
            pip.startPictureInPicture()
            tamEkran = false
        }
    }

    func kapat() {
        tamEkran = false
        if !pipAktif { durdur() }
    }

    private func durdur() {
        oynatici.pause()
        oynatici.replaceCurrentItem(with: nil)
        liste = []
        indeks = 0
        ilerleme = 0
    }

    func kayitSilindi(_ id: UUID) {
        if liste.contains(where: { $0.id == id }) {
            tamEkran = false
            durdur()
        }
    }

    // MARK: - PiP delegesi
    nonisolated func pictureInPictureControllerDidStartPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        Task { @MainActor in
            self.pipAktif = true
        }
    }

    nonisolated func pictureInPictureControllerDidStopPictureInPicture(_ pictureInPictureController: AVPictureInPictureController) {
        Task { @MainActor in
            self.pipAktif = false
            if !self.tamEkran { self.oynatici.pause() }
        }
    }

    nonisolated func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController,
                                                restoreUserInterfaceForPictureInPictureStopWithCompletionHandler completionHandler: @escaping (Bool) -> Void) {
        completionHandler(true)
        Task { @MainActor in
            self.tamEkran = true
        }
    }

    nonisolated func pictureInPictureController(_ pictureInPictureController: AVPictureInPictureController,
                                                failedToStartPictureInPictureWithError error: Error) {
        Task { @MainActor in
            self.pipAktif = false
            self.tamEkran = true
        }
    }
}

struct VIOynaticiGorunum: UIViewRepresentable {
    let gorunum: VIPlayerLayerView
    func makeUIView(context: Context) -> VIPlayerLayerView { gorunum }
    func updateUIView(_ uiView: VIPlayerLayerView, context: Context) {}
}

// Tam ekran reels ekranı: yukarı kaydır = sonraki, aşağı kaydır = önceki
struct VIOynaticiEkran: View {
    @ObservedObject private var o = VIOynatici.ortak

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VIOynaticiGorunum(gorunum: o.gorunum)
                .ignoresSafeArea()

            Color.clear
                .contentShape(Rectangle())
                .ignoresSafeArea()
                .onTapGesture { o.oynatDuraklat() }
                .gesture(
                    DragGesture(minimumDistance: 30).onEnded { d in
                        if d.translation.height < -80 {
                            o.sonraki()
                        } else if d.translation.height > 80 {
                            o.onceki()
                        }
                    }
                )

            if !o.caliyor {
                Image(systemName: "play.fill")
                    .font(.system(size: 54))
                    .foregroundColor(.white.opacity(0.8))
                    .allowsHitTesting(false)
            }

            VStack {
                HStack {
                    Button { o.kapat() } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.title)
                            .foregroundColor(.white.opacity(0.85))
                    }
                    Spacer()
                    if o.pipDestekli {
                        Button { o.pipDegistir() } label: {
                            Image(systemName: "pip.enter")
                                .font(.title2)
                                .foregroundColor(.white.opacity(0.85))
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)

                Spacer()

                VStack(alignment: .leading, spacing: 6) {
                    if let k = o.simdiki {
                        Text(k.baslik)
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(.white)
                            .lineLimit(2)
                        Text("\(o.indeks + 1)/\(o.liste.count) · \(k.platform) · \(k.kalite)")
                            .font(.caption)
                            .foregroundColor(.white.opacity(0.7))
                    }
                    Slider(value: Binding(get: { o.ilerleme }, set: { o.git($0) }), in: 0...1)
                        .tint(.white)
                    HStack(spacing: 40) {
                        Spacer()
                        Button { o.onceki() } label: {
                            Image(systemName: "backward.fill").font(.title2)
                        }
                        Button { o.oynatDuraklat() } label: {
                            Image(systemName: o.caliyor ? "pause.fill" : "play.fill").font(.title)
                        }
                        Button { o.sonraki() } label: {
                            Image(systemName: "forward.fill").font(.title2)
                        }
                        Spacer()
                    }
                    .foregroundColor(.white)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 16)
                .background(
                    LinearGradient(colors: [.clear, .black.opacity(0.6)],
                                   startPoint: .top, endPoint: .bottom)
                        .ignoresSafeArea()
                )
                .animation(.easeInOut(duration: 0.25), value: o.indeks)
            }
        }
        .statusBarHidden()
        .preferredColorScheme(.dark)
    }
}
