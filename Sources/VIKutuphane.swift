import SwiftUI
import AVFoundation

struct VIKayit: Identifiable, Codable, Equatable {
    let id: UUID
    var baslik: String
    var platform: String
    var kalite: String
    var dosyaAdi: String
    var kapakAdi: String?
    var sure: Double
    var boyut: Int64
    var eklenme: Date
    var sabit: Bool

    var sureMetni: String {
        let toplam = Int(sure.rounded())
        let saat = toplam / 3600
        let dakika = (toplam % 3600) / 60
        let saniye = toplam % 60
        if saat > 0 { return String(format: "%d:%02d:%02d", saat, dakika, saniye) }
        return String(format: "%d:%02d", dakika, saniye)
    }

    var boyutMetni: String {
        ByteCountFormatter.string(fromByteCount: boyut, countStyle: .file)
    }
}

@MainActor
final class VIKutuphane: ObservableObject {
    static let ortak = VIKutuphane()

    @Published private(set) var kayitlar: [VIKayit] = []

    private let klasor: URL
    private var indeksURL: URL { klasor.appendingPathComponent("indeks.json") }

    private init() {
        let belgeler = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        klasor = belgeler.appendingPathComponent("VideoKutuphane", isDirectory: true)
        try? FileManager.default.createDirectory(at: klasor, withIntermediateDirectories: true)
        yukle()
    }

    // MARK: - Yollar
    func videoURL(_ kayit: VIKayit) -> URL {
        klasor.appendingPathComponent(kayit.dosyaAdi)
    }

    func kapakURL(_ kayit: VIKayit) -> URL? {
        guard let ad = kayit.kapakAdi else { return nil }
        return klasor.appendingPathComponent(ad)
    }

    // MARK: - Yükle / kaydet
    private func yukle() {
        guard let veri = try? Data(contentsOf: indeksURL),
              let liste = try? JSONDecoder().decode([VIKayit].self, from: veri) else { return }
        kayitlar = liste.filter {
            FileManager.default.fileExists(atPath: klasor.appendingPathComponent($0.dosyaAdi).path)
        }
        siraDuzelt()
    }

    private func kaydet() {
        guard let veri = try? JSONEncoder().encode(kayitlar) else { return }
        try? veri.write(to: indeksURL, options: .atomic)
    }

    // Sabitlenenler her zaman üstte, kendi aralarındaki sıra korunur
    private func siraDuzelt() {
        kayitlar = kayitlar.filter { $0.sabit } + kayitlar.filter { !$0.sabit }
    }

    // MARK: - Ekle
    func ekle(dosya: URL, baslik: String, platform: String, kalite: String) async throws -> VIKayit {
        let id = UUID()
        let dosyaAdi = "\(id.uuidString).mp4"
        let hedef = klasor.appendingPathComponent(dosyaAdi)
        if FileManager.default.fileExists(atPath: hedef.path) {
            try FileManager.default.removeItem(at: hedef)
        }
        try FileManager.default.moveItem(at: dosya, to: hedef)

        let ozellik = try? FileManager.default.attributesOfItem(atPath: hedef.path)
        let boyut = (ozellik?[.size] as? NSNumber)?.int64Value ?? 0

        let varlik = AVURLAsset(url: hedef)
        let sure = (try? await varlik.load(.duration).seconds) ?? 0

        let kapakAdi = "\(id.uuidString).jpg"
        let kapakVar = await kapakUret(varlik: varlik, sure: sure,
                                       hedef: klasor.appendingPathComponent(kapakAdi))

        let kayit = VIKayit(id: id,
                            baslik: baslik,
                            platform: platform,
                            kalite: kalite,
                            dosyaAdi: dosyaAdi,
                            kapakAdi: kapakVar ? kapakAdi : nil,
                            sure: sure.isFinite ? sure : 0,
                            boyut: boyut,
                            eklenme: Date(),
                            sabit: false)
        let sabitSayisi = kayitlar.filter { $0.sabit }.count
        kayitlar.insert(kayit, at: sabitSayisi)
        kaydet()
        return kayit
    }

    private func kapakUret(varlik: AVURLAsset, sure: Double, hedef: URL) async -> Bool {
        let uretici = AVAssetImageGenerator(asset: varlik)
        uretici.appliesPreferredTrackTransform = true
        uretici.maximumSize = CGSize(width: 720, height: 720)
        let an = CMTime(seconds: sure > 2 ? 1 : 0, preferredTimescale: 600)
        guard let sonuc = try? await uretici.image(at: an),
              let veri = UIImage(cgImage: sonuc.image).jpegData(compressionQuality: 0.8) else {
            return false
        }
        return (try? veri.write(to: hedef, options: .atomic)) != nil
    }

    // MARK: - Sabitle / sil / yeniden adlandır
    func sabitDegistir(_ id: UUID) {
        guard let i = kayitlar.firstIndex(where: { $0.id == id }) else { return }
        kayitlar[i].sabit.toggle()
        // Sabitlenen en üste, sabiti kalkan sabitlilerin hemen altına
        let kayit = kayitlar.remove(at: i)
        let sabitSayisi = kayitlar.filter { $0.sabit }.count
        kayitlar.insert(kayit, at: kayit.sabit ? 0 : sabitSayisi)
        kaydet()
    }

    func sil(_ id: UUID) {
        guard let i = kayitlar.firstIndex(where: { $0.id == id }) else { return }
        let kayit = kayitlar.remove(at: i)
        try? FileManager.default.removeItem(at: videoURL(kayit))
        if let kapak = kapakURL(kayit) {
            try? FileManager.default.removeItem(at: kapak)
        }
        kaydet()
    }

    func adDegistir(_ id: UUID, yeni: String) {
        let temiz = yeni.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !temiz.isEmpty, let i = kayitlar.firstIndex(where: { $0.id == id }) else { return }
        kayitlar[i].baslik = temiz
        kaydet()
    }

    // MARK: - Sıralama
    func tasi(from kaynak: IndexSet, to hedef: Int) {
        kayitlar.move(fromOffsets: kaynak, toOffset: hedef)
        siraDuzelt()
        kaydet()
    }

    func yukariTasi(_ id: UUID) {
        guard let i = kayitlar.firstIndex(where: { $0.id == id }), i > 0,
              kayitlar[i - 1].sabit == kayitlar[i].sabit else { return }
        kayitlar.swapAt(i, i - 1)
        kaydet()
    }

    func asagiTasi(_ id: UUID) {
        guard let i = kayitlar.firstIndex(where: { $0.id == id }), i < kayitlar.count - 1,
              kayitlar[i + 1].sabit == kayitlar[i].sabit else { return }
        kayitlar.swapAt(i, i + 1)
        kaydet()
    }
}
