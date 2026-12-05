import SwiftUI
import AVKit
import AVFoundation

enum VIDuzenleHata: LocalizedError {
    case izYok
    case aralik
    case aktarim(String)

    var errorDescription: String? {
        switch self {
        case .izYok: return "Videoda görüntü izi bulunamadı."
        case .aralik: return "Bitiş, başlangıçtan en az 0,5 sn sonra olmalı."
        case .aktarim(let m): return "Düzenlenen video oluşturulamadı: \(m)"
        }
    }
}

@MainActor
final class VIDuzenleModel: ObservableObject {
    let kayit: VIKayit
    let url: URL
    let oynatici: AVPlayer

    @Published var sure: Double
    @Published var baslangic: Double = 0
    @Published var bitis: Double
    @Published var sesKapali = false
    @Published var hiz: Double = 1
    @Published var mesgul = false
    @Published var mesaj = ""
    @Published var hata: String?
    @Published var bilgiMetni = ""
    @Published private(set) var icerikSuresi: Double?

    private var zamanGozcu: Any?
    private var onizleme = false
    private var gorev: Task<Void, Never>?

    init(kayit: VIKayit) {
        self.kayit = kayit
        let adres = VIKutuphane.ortak.videoURL(kayit)
        url = adres
        oynatici = AVPlayer(url: adres)
        let ilk = kayit.sure.isFinite && kayit.sure > 0 ? kayit.sure : 1
        sure = ilk
        bitis = ilk

        zamanGozcu = oynatici.addPeriodicTimeObserver(
            forInterval: CMTime(seconds: 0.1, preferredTimescale: 600),
            queue: .main
        ) { [weak self] zaman in
            let simdi = zaman.seconds
            Task { @MainActor in
                guard let self else { return }
                if self.onizleme, simdi.isFinite, simdi >= self.bitis {
                    self.oynatici.pause()
                    self.onizleme = false
                }
            }
        }
    }

    static func sureYazi(_ s: Double) -> String {
        guard s.isFinite, s >= 0 else { return "?" }
        let dakika = Int(s) / 60
        let saniye = s - Double(dakika * 60)
        return String(format: "%d:%04.1f", dakika, saniye)
    }

    // MARK: - Dosya bilgisi
    func bilgiYukle() async {
        let varlik = AVURLAsset(url: url)
        let dosya = (try? await varlik.load(.duration).seconds) ?? 0

        var gSure: Double?
        var sSure: Double?
        if let v = (try? await varlik.loadTracks(withMediaType: .video))?.first,
           let r = try? await v.load(.timeRange) {
            let g = r.duration.seconds
            if g.isFinite { gSure = g }
        }
        if let s = (try? await varlik.loadTracks(withMediaType: .audio))?.first,
           let r = try? await s.load(.timeRange) {
            let g = r.duration.seconds
            if g.isFinite { sSure = g }
        }

        if dosya.isFinite, dosya > 0 { sure = dosya }
        icerikSuresi = [gSure, sSure].compactMap { $0 }.min()
        if let icerik = icerikSuresi, icerik > 0 {
            bitis = min(sure, icerik)
        } else {
            bitis = sure
        }
        baslangic = 0

        var parcalar = ["Dosya süresi \(Self.sureYazi(dosya))"]
        if let g = gSure { parcalar.append("görüntü izi \(Self.sureYazi(g))") }
        if let s = sSure { parcalar.append("ses izi \(Self.sureYazi(s))") }
        bilgiMetni = parcalar.joined(separator: " · ")
    }

    // MARK: - Ayarlar
    func baslangicAyarla(_ deger: Double) {
        baslangic = min(max(deger, 0), max(bitis - 0.5, 0))
        gitBaslangica()
    }

    func bitisAyarla(_ deger: Double) {
        bitis = min(max(deger, min(baslangic + 0.5, sure)), sure)
    }

    func otomatikSure() {
        guard let icerik = icerikSuresi, icerik > 0 else { return }
        baslangic = 0
        bitis = min(sure, icerik)
        gitBaslangica()
    }

    private func gitBaslangica() {
        oynatici.seek(to: CMTime(seconds: baslangic, preferredTimescale: 600),
                      toleranceBefore: .zero, toleranceAfter: .zero)
    }

    // MARK: - Önizleme
    private func sesOturumuAc() {
        let oturum = AVAudioSession.sharedInstance()
        try? oturum.setCategory(.playback, mode: .moviePlayback)
        try? oturum.setActive(true)
    }

    func onizle() {
        sesOturumuAc()
        oynatici.isMuted = sesKapali
        onizleme = true
        Task {
            _ = await oynatici.seek(to: CMTime(seconds: baslangic, preferredTimescale: 600),
                                    toleranceBefore: .zero, toleranceAfter: .zero)
            guard onizleme else { return }
            oynatici.playImmediately(atRate: Float(hiz))
        }
    }

    func durdur() {
        onizleme = false
        oynatici.pause()
    }

    // MARK: - Kaydet
    func kaydet() {
        guard !mesgul else { return }
        durdur()
        mesgul = true
        hata = nil
        mesaj = "Düzenlenen video hazırlanıyor"
        let b = baslangic
        let e = bitis
        let kapali = sesKapali
        let h = hiz
        gorev = Task {
            do {
                let yeni = try await uret(baslangic: b, bitis: e, sesKapali: kapali, hiz: h)
                mesaj = "✅ Yeni kayıt eklendi (\(yeni.sureMetni)). Orijinal duruyor."
            } catch {
                mesaj = ""
                hata = error.localizedDescription
            }
            mesgul = false
        }
    }

    private func uret(baslangic: Double, bitis: Double,
                      sesKapali: Bool, hiz: Double) async throws -> VIKayit {
        guard bitis - baslangic >= 0.5, hiz > 0 else { throw VIDuzenleHata.aralik }

        let varlik = AVURLAsset(url: url)
        let karisim = AVMutableComposition()
        let bas = CMTime(seconds: baslangic, preferredTimescale: 600)
        let uzunluk = CMTime(seconds: bitis - baslangic, preferredTimescale: 600)
        let aralik = CMTimeRange(start: bas, duration: uzunluk)

        guard let v = try await varlik.loadTracks(withMediaType: .video).first,
              let vIz = karisim.addMutableTrack(withMediaType: .video,
                                                preferredTrackID: kCMPersistentTrackID_Invalid)
        else { throw VIDuzenleHata.izYok }
        try vIz.insertTimeRange(aralik, of: v, at: .zero)
        vIz.preferredTransform = try await v.load(.preferredTransform)

        if !sesKapali,
           let s = try await varlik.loadTracks(withMediaType: .audio).first,
           let sIz = karisim.addMutableTrack(withMediaType: .audio,
                                             preferredTrackID: kCMPersistentTrackID_Invalid) {
            try sIz.insertTimeRange(aralik, of: s, at: .zero)
        }

        if abs(hiz - 1) > 0.001 {
            let hedefSure = CMTimeMultiplyByFloat64(uzunluk, multiplier: 1 / hiz)
            karisim.scaleTimeRange(CMTimeRange(start: .zero, duration: uzunluk),
                                   toDuration: hedefSure)
        }

        let cikti = FileManager.default.temporaryDirectory
            .appendingPathComponent("VI-duzenle-\(UUID().uuidString).mp4")
        guard let aktarim = AVAssetExportSession(asset: karisim,
                                                 presetName: AVAssetExportPresetHighestQuality)
        else { throw VIDuzenleHata.aktarim("dışa aktarma başlatılamadı") }
        aktarim.outputURL = cikti
        aktarim.outputFileType = .mp4
        aktarim.audioTimePitchAlgorithm = .spectral
        await aktarim.export()
        guard aktarim.status == .completed else {
            try? FileManager.default.removeItem(at: cikti)
            throw aktarim.error ?? VIDuzenleHata.aktarim("bilinmeyen hata")
        }

        do {
            return try await VIKutuphane.ortak.ekle(dosya: cikti,
                                                    baslik: kayit.baslik + " (düzenlendi)",
                                                    platform: kayit.platform,
                                                    kalite: kayit.kalite)
        } catch {
            try? FileManager.default.removeItem(at: cikti)
            throw VIHata.kayit(error.localizedDescription)
        }
    }
}

@MainActor
struct VIDuzenleView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var m: VIDuzenleModel
    private let accent: Color

    init(kayit: VIKayit, accent: Color) {
        _m = StateObject(wrappedValue: VIDuzenleModel(kayit: kayit))
        self.accent = accent
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("Düzenle").font(.headline)
                    Spacer()
                    Button("Kapat") {
                        m.durdur()
                        dismiss()
                    }
                    .disabled(m.mesgul)
                }

                Text(m.kayit.baslik)
                    .font(.footnote)
                    .lineLimit(2)

                VideoPlayer(player: m.oynatici)
                    .frame(height: 340)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))

                if !m.bilgiMetni.isEmpty {
                    Text(m.bilgiMetni)
                        .font(.caption)
                        .foregroundColor(.gray)
                }

                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Başlangıç: \(VIDuzenleModel.sureYazi(m.baslangic))")
                            .font(.footnote)
                        Slider(value: Binding(get: { m.baslangic },
                                              set: { m.baslangicAyarla($0) }),
                               in: 0...max(m.sure, 1))
                            .tint(accent)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Bitiş: \(VIDuzenleModel.sureYazi(m.bitis))")
                            .font(.footnote)
                        Slider(value: Binding(get: { m.bitis },
                                              set: { m.bitisAyarla($0) }),
                               in: 0...max(m.sure, 1))
                            .tint(accent)
                    }

                    if let icerik = m.icerikSuresi {
                        Button {
                            m.otomatikSure()
                        } label: {
                            Label("Gerçek içerik süresine kısalt (\(VIDuzenleModel.sureYazi(icerik)))",
                                  systemImage: "scissors")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .tint(accent)
                    }

                    Toggle("Sesi kapat", isOn: $m.sesKapali)
                        .tint(accent)

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Hız").font(.footnote)
                        Picker("Hız", selection: $m.hiz) {
                            ForEach([0.5, 1.0, 1.5, 2.0], id: \.self) { h in
                                Text(String(format: "%gx", h)).tag(h)
                            }
                        }
                        .pickerStyle(.segmented)
                    }

                    HStack {
                        Button {
                            m.onizle()
                        } label: {
                            Label("Önizle", systemImage: "play.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        .tint(accent)

                        Button {
                            m.kaydet()
                        } label: {
                            Label("Yeni kayıt olarak kaydet", systemImage: "square.and.arrow.down")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(accent)
                    }
                }
                .disabled(m.mesgul)

                if m.mesgul {
                    HStack(spacing: 8) {
                        ProgressView()
                        Text(m.mesaj).font(.footnote)
                    }
                } else if !m.mesaj.isEmpty {
                    Text(m.mesaj).font(.footnote)
                }

                if let hata = m.hata {
                    Text(hata)
                        .font(.footnote)
                        .foregroundColor(.red)
                }

                Text("Kaydedilen video yeniden kodlanır. Orijinal kayıt silinmez.")
                    .font(.caption2)
                    .foregroundColor(.gray)
            }
            .padding(16)
        }
        .interactiveDismissDisabled(m.mesgul)
        .task { await m.bilgiYukle() }
        .onDisappear { m.durdur() }
    }
}
