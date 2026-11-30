import Foundation
import Network
import UIKit
import CryptoKit

struct DLCihaz: Identifiable {
    let id: String
    let isim: String
    let rol: String
    let platform: String
    let cihazId: String
    let surum: String
    let ip: String
}

struct DLMesaj: Codable {
    var tur: String
    var gonderen: String
    var isim: String
    var govde: String
    var ek: [String: String]?
    var veri: Data?
}

struct DLAktarim: Identifiable {
    let id: String
    let ad: String
    let hedef: String
    let toplam: Int64
    var gonderilen: Int64
    var durum: String
}

struct DLIs {
    let aktId: String
    let yol: URL
    let ad: String
    let hedef: String
    let toplam: Int64
}

final class DLBayrak {
    var basladi = false
    var bitti = false
}

final class DLOturum {
    var fh: FileHandle?
    var yol: URL?
    var ad = ""
    var gonderen = ""
    var toplam: Int64 = 0
    var alinan: Int64 = 0
    func kapat() {
        try? fh?.close()
        fh = nil
    }
}

final class DLMotor: ObservableObject {
    static let ortak = DLMotor()
    static let servisTuru = "_darklink._tcp"
    static let tumRoller = ["genel", "dosya", "komut"]
    static let protokolSurumu = "1"
    static let izinliKomutlar = "titret,bilgi,uyari"
    static let tekrarGecikmeleri: [Double] = [1, 2, 4]
    static let retryDelay: Double = 3

    @Published var cihazlar: [DLCihaz] = []
    @Published var log: [String] = []
    @Published var izinli: Set<String> = []
    @Published var engelli: Set<String> = []
    @Published var gecikme: [String: Int] = [:]
    @Published var durum = "Kapalı"
    @Published var yayinDurum = "Kapalı"
    @Published var roller: Set<String> = []
    @Published var mesajlar: [String] = []
    @Published var sonSinyal = ""
    @Published var aktarimlar: [DLAktarim] = []
    @Published var alinanlar: [String] = []
    @Published var ortakAyarlar: [String: String] = [:]
    @Published var farkRaporu = "Henüz karşılaştırma yapılmadı"
    @Published var sifre = "darklink"

    let benimId: String
    private var cihazAdi = "iPhone"
    private let kuyruk = DispatchQueue(label: "darklink.motor")
    private var browser: NWBrowser?
    private var dinleyiciler: [String: NWListener] = [:]
    private var rolDurum: [String: String] = [:]
    private var calisiyor = false
    private var zamanlayici: Timer?
    private var yolIzleyici: NWPathMonitor?
    private var sonYol: String?
    private var ayarZamani: [String: Double] = [:]

    private let kilit = NSLock()
    private var _anahtar = SymmetricKey(size: .bits256)

    // Sadece "kuyruk" üzerinde kullanılır
    private var sonSonuclar: Set<NWBrowser.Result> = []
    private var ipler: [String: String] = [:]
    private var kIzinli: Set<String> = []

    // Sadece ana kanalda kullanılır
    private var oncekiListe: [String: DLCihaz] = [:]
    private var dosyaBekleyen: [DLIs] = []
    private var dosyaMesgul = false

    private init() {
        let d = UserDefaults.standard
        if let k = d.string(forKey: "dl_id") {
            benimId = k
        } else {
            let y = String(UUID().uuidString.prefix(8))
            d.set(y, forKey: "dl_id")
            benimId = y
        }
        cihazAdi = UIDevice.current.name
        let kayit = d.string(forKey: "dl_roller") ?? "genel"
        let liste = kayit.split(separator: ",").map { String($0) }
        roller = liste.isEmpty ? ["genel"] : Set(liste)
        izinli = Set(d.stringArray(forKey: "dl_izinli") ?? [])
        engelli = Set(d.stringArray(forKey: "dl_engelli") ?? [])
        kIzinli = izinli
        log = d.stringArray(forKey: "dl_log") ?? []
        sifre = d.string(forKey: "dl_sifre") ?? "darklink"
        _anahtar = Self.anahtarUret(sifre)
        ortakAyarlar = d.dictionary(forKey: "dl_ayarlar") as? [String: String] ?? [:]
        ayarZamani = d.dictionary(forKey: "dl_ayar_t") as? [String: Double] ?? [:]
    }

    static func anahtarUret(_ s: String) -> SymmetricKey {
        SymmetricKey(data: SHA256.hash(data: Data(s.utf8)))
    }

    static func dosyaKlasoru() -> URL {
        let k = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("DarkLink")
        try? FileManager.default.createDirectory(at: k, withIntermediateDirectories: true)
        return k
    }

    func baslatEgerGerekirse() {
        if !calisiyor { baslat() }
    }

    func baslat() {
        calisiyor = true
        taramaBaslat()
        yayinBaslat()
        yolIzlemeBaslat()
        zamanlayici?.invalidate()
        zamanlayici = Timer.scheduledTimer(withTimeInterval: 10, repeats: true) { [weak self] _ in
            self?.pingTumu()
        }
    }

    func durdur() {
        calisiyor = false
        zamanlayici?.invalidate()
        zamanlayici = nil
        yolIzleyici?.cancel()
        yolIzleyici = nil
        browser?.cancel()
        browser = nil
        dinleyiciler.values.forEach { $0.cancel() }
        dinleyiciler = [:]
        durum = "Kapalı"
        yayinDurum = "Kapalı"
    }

    func rolDegistir(_ rol: String, _ acik: Bool) {
        if acik {
            roller.insert(rol)
        } else if roller.count > 1 {
            roller.remove(rol)
        }
        UserDefaults.standard.set(roller.sorted().joined(separator: ","), forKey: "dl_roller")
        yayinBaslat()
    }

    // MARK: Ağ değişimi (WiFi değişince yeniden tarama)
    private func yolIzlemeBaslat() {
        yolIzleyici?.cancel()
        sonYol = nil
        let m = NWPathMonitor()
        m.pathUpdateHandler = { [weak self] p in
            guard let self = self else { return }
            let imza = "\(p.status)|" + p.availableInterfaces.map { $0.name }.sorted().joined(separator: ",")
            let onceki = self.sonYol
            self.sonYol = imza
            if let onceki = onceki, onceki != imza, p.status == .satisfied {
                DispatchQueue.main.async {
                    guard self.calisiyor else { return }
                    self.logEkle("\(self.zaman())  ⟳ ağ değişti, yeniden taranıyor")
                    self.taramaBaslat()
                    self.yayinBaslat()
                }
            }
        }
        yolIzleyici = m
        m.start(queue: kuyruk)
    }

    // MARK: Şifre
    func sifreKaydet(_ s: String) {
        let t = s.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty else { return }
        sifre = t
        UserDefaults.standard.set(t, forKey: "dl_sifre")
        kilit.lock()
        _anahtar = Self.anahtarUret(t)
        kilit.unlock()
        logEkle("\(zaman())  🔑 ortak şifre değiştirildi")
    }

    // MARK: Whitelist ve onay
    func izinVer(_ id: String) {
        engelli.remove(id)
        izinli.insert(id)
        listeleriKaydet()
        logEkle("\(zaman())  ✓ izin verildi: \(id)")
        pingTumu()
    }

    func reddet(_ id: String) {
        izinli.remove(id)
        engelli.insert(id)
        listeleriKaydet()
        logEkle("\(zaman())  ✗ reddedildi: \(id)")
    }

    func unut(_ id: String) {
        izinli.remove(id)
        engelli.remove(id)
        listeleriKaydet()
        logEkle("\(zaman())  • listeden çıkarıldı: \(id)")
    }

    private func listeleriKaydet() {
        let d = UserDefaults.standard
        d.set(Array(izinli), forKey: "dl_izinli")
        d.set(Array(engelli), forKey: "dl_engelli")
        let i = izinli
        kuyruk.async { [weak self] in self?.kIzinli = i }
    }

    func durumEtiketi(_ id: String) -> String {
        if izinli.contains(id) { return "izinli" }
        if engelli.contains(id) { return "reddedilmiş" }
        return "onay bekliyor"
    }

    // MARK: Log
    private func zaman() -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return f.string(from: Date())
    }

    func logEkle(_ satir: String) {
        log.insert(satir, at: 0)
        if log.count > 500 { log = Array(log.prefix(500)) }
        UserDefaults.standard.set(log, forKey: "dl_log")
    }

    func logTemizle() {
        log = []
        UserDefaults.standard.set([String](), forKey: "dl_log")
    }

    func disaAktar(json: Bool) -> URL? {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent(json ? "darklink-log.json" : "darklink-log.txt")
        var veri: Data?
        if json {
            let liste: [[String: String]] = cihazlar.map {
                ["isim": $0.isim, "id": $0.cihazId, "rol": $0.rol, "platform": $0.platform, "ip": $0.ip]
            }
            let obj: [String: Any] = [
                "cihaz": benimId, "ad": cihazAdi, "tarih": zaman(),
                "olaylar": log, "cihazlar": liste
            ]
            veri = try? JSONSerialization.data(withJSONObject: obj, options: [.prettyPrinted, .sortedKeys])
        } else {
            veri = log.reversed().joined(separator: "\n").data(using: .utf8)
        }
        guard let v = veri else { return nil }
        do { try v.write(to: url) } catch { return nil }
        return url
    }

    // MARK: Geçmiş karşılaştırma
    func taramaKarsilastir() {
        let d = UserDefaults.standard
        var simdi: [String: String] = [:]
        for c in cihazlar { simdi[c.cihazId] = c.isim }
        let eski = d.dictionary(forKey: "dl_snapshot") as? [String: String] ?? [:]
        let eskiZaman = d.string(forKey: "dl_snapshot_t") ?? "yok"
        let yeniler = simdi.filter { eski[$0.key] == nil }.map { $0.value }.sorted()
        let kayiplar = eski.filter { simdi[$0.key] == nil }.map { $0.value }.sorted()
        let ayni = simdi.filter { eski[$0.key] != nil }.count
        var r = "Önceki tarama: \(eskiZaman)"
        r += "\n+ yeni (\(yeniler.count)): " + (yeniler.isEmpty ? "-" : yeniler.joined(separator: ", "))
        r += "\n− kayıp (\(kayiplar.count)): " + (kayiplar.isEmpty ? "-" : kayiplar.joined(separator: ", "))
        r += "\n= aynı: \(ayni)"
        farkRaporu = r
        d.set(simdi, forKey: "dl_snapshot")
        d.set(zaman(), forKey: "dl_snapshot_t")
        logEkle("\(zaman())  Σ tarama karşılaştırıldı (+\(yeniler.count) −\(kayiplar.count))")
    }

    // MARK: Yayın (bu cihazı ağda görünür yapar, her rol ayrı servis)
    func yayinBaslat() {
        dinleyiciler.values.forEach { $0.cancel() }
        dinleyiciler = [:]
        rolDurum = [:]
        yayinDurum = "Başlatılıyor"
        for rol in roller.sorted() {
            do {
                let l = try NWListener(using: .tcp)
                var txt = NWTXTRecord()
                txt["role"] = rol
                txt["id"] = benimId
                txt["ver"] = Self.protokolSurumu
                txt["plat"] = "ios"
                txt["name"] = cihazAdi
                txt["cap"] = Self.izinliKomutlar
                l.service = NWListener.Service(
                    name: "\(cihazAdi)-\(benimId)-\(rol)",
                    type: Self.servisTuru,
                    domain: nil,
                    txtRecord: txt
                )
                l.newConnectionHandler = { [weak self] c in self?.gelenBaglanti(c) }
                l.stateUpdateHandler = { [weak self, weak l] s in
                    var m = ""
                    switch s {
                    case .ready: m = "yayında"
                    case .failed(let e): m = "hata: \(e)"
                    case .waiting(let e): m = "bekliyor: \(e)"
                    default: return
                    }
                    var hata = false
                    if case .failed = s { hata = true }
                    DispatchQueue.main.async {
                        guard let self = self else { return }
                        self.rolDurum[rol] = m
                        self.yayinDurum = self.rolDurum.sorted { $0.key < $1.key }
                            .map { "\($0.key): \($0.value)" }
                            .joined(separator: "\n")
                        if hata {
                            DispatchQueue.main.asyncAfter(deadline: .now() + Self.retryDelay) {
                                if self.calisiyor && self.dinleyiciler[rol] === l {
                                    self.yayinBaslat()
                                }
                            }
                        }
                    }
                }
                dinleyiciler[rol] = l
                l.start(queue: kuyruk)
            } catch {
                rolDurum[rol] = "açılamadı: \(error)"
            }
        }
    }

    // MARK: Keşif (ağdaki diğer cihazları bulur)
    func taramaBaslat() {
        browser?.cancel()
        let b = NWBrowser(
            for: .bonjourWithTXTRecord(type: Self.servisTuru, domain: nil),
            using: .tcp
        )
        b.stateUpdateHandler = { [weak self, weak b] s in
            var m = ""
            switch s {
            case .ready: m = "Taranıyor"
            case .failed(let e): m = "Hata: \(e)"
            case .waiting(let e): m = "Bekliyor: \(e)"
            case .cancelled: m = "Durdu"
            default: m = "Hazırlanıyor"
            }
            var hata = false
            if case .failed = s { hata = true }
            DispatchQueue.main.async {
                guard let self = self, self.browser === b else { return }
                self.durum = m
                if hata {
                    DispatchQueue.main.asyncAfter(deadline: .now() + Self.retryDelay) {
                        if self.calisiyor && self.browser === b { self.taramaBaslat() }
                    }
                }
            }
        }
        b.browseResultsChangedHandler = { [weak self] sonuclar, _ in
            self?.sonuclariIsle(sonuclar)
        }
        browser = b
        b.start(queue: kuyruk)
    }

    private func anahtar(_ e: NWEndpoint) -> String {
        if case let .service(name, type, domain, _) = e {
            return "\(name).\(type)\(domain)"
        }
        return "\(e)"
    }

    private func sonuclariIsle(_ s: Set<NWBrowser.Result>) {
        sonSonuclar = s
        let simdikiler = Set(s.map { anahtar($0.endpoint) })
        ipler = ipler.filter { simdikiler.contains($0.key) }
        for r in s {
            let k = anahtar(r.endpoint)
            if ipler[k] == nil {
                ipler[k] = "çözülüyor…"
                ipBul(r.endpoint) { [weak self] ip in
                    self?.kuyruk.async {
                        self?.ipler[k] = ip
                        self?.listeyiGuncelle()
                    }
                }
            }
        }
        listeyiGuncelle()
    }

    private func ipBul(_ ep: NWEndpoint, _ bitti: @escaping (String) -> Void) {
        let c = NWConnection(to: ep, using: .tcp)
        var verildi = false
        c.stateUpdateHandler = { s in
            switch s {
            case .ready:
                if !verildi {
                    verildi = true
                    if case let .hostPort(host, _)? = c.currentPath?.remoteEndpoint {
                        var t = "\(host)"
                        if let i = t.firstIndex(of: "%") { t = String(t[..<i]) }
                        bitti(t)
                    } else {
                        bitti("?")
                    }
                }
                c.cancel()
            case .failed, .waiting:
                if !verildi { verildi = true; bitti("?") }
                c.cancel()
            default:
                break
            }
        }
        c.start(queue: kuyruk)
    }

    private func listeyiGuncelle() {
        var yeni: [String: DLCihaz] = [:]
        for r in sonSonuclar {
            var txt: [String: String] = [:]
            if case let .bonjour(kayit) = r.metadata { txt = kayit.dictionary }
            guard let id = txt["id"], id != benimId else { continue }
            var ad = "?"
            if case let .service(name, _, _, _) = r.endpoint { ad = name }
            let k = anahtar(r.endpoint)
            yeni[k] = DLCihaz(
                id: k,
                isim: txt["name"] ?? ad,
                rol: txt["role"] ?? "?",
                platform: txt["plat"] ?? "?",
                cihazId: id,
                surum: txt["ver"] ?? "?",
                ip: ipler[k] ?? "?"
            )
        }
        DispatchQueue.main.async { self.farkiIsle(yeni) }
    }

    private func farkiIsle(_ yeni: [String: DLCihaz]) {
        let t = zaman()
        var titret = false
        var yeniIzinli = false
        for (k, c) in yeni where oncekiListe[k] == nil {
            let d = durumEtiketi(c.cihazId)
            logEkle("\(t)  + \(c.isim) [\(c.rol)] \(d)")
            if d == "onay bekliyor" { titret = true }
            if d == "izinli" { yeniIzinli = true }
        }
        for (k, c) in oncekiListe where yeni[k] == nil {
            logEkle("\(t)  − \(c.isim) [\(c.rol)] kayboldu")
            gecikme.removeValue(forKey: k)
        }
        oncekiListe = yeni
        cihazlar = yeni.values.sorted { ($0.isim, $0.rol) < ($1.isim, $1.rol) }
        if titret { Haptics.light() }
        if yeniIzinli {
            pingTumu()
            ayarlariYay()
        }
    }

    // MARK: Ping
    func pingTumu() {
        let izin = izinli
        kuyruk.async { [weak self] in
            guard let self = self else { return }
            for r in self.sonSonuclar {
                var txt: [String: String] = [:]
                if case let .bonjour(kayit) = r.metadata { txt = kayit.dictionary }
                guard let id = txt["id"], izin.contains(id) else { continue }
                let k = self.anahtar(r.endpoint)
                self.pingYap(r.endpoint) { ms in
                    DispatchQueue.main.async {
                        if let ms = ms {
                            self.gecikme[k] = ms
                        } else {
                            self.gecikme.removeValue(forKey: k)
                        }
                    }
                }
            }
        }
    }

    private func pingYap(_ ep: NWEndpoint, _ bitti: @escaping (Int?) -> Void) {
        let c = NWConnection(to: ep, using: .tcp)
        let bas = DispatchTime.now().uptimeNanoseconds
        var verildi = false
        c.stateUpdateHandler = { s in
            switch s {
            case .ready:
                if !verildi {
                    verildi = true
                    let fark = DispatchTime.now().uptimeNanoseconds - bas
                    bitti(Int(Double(fark) / 1_000_000))
                }
                c.cancel()
            case .failed, .waiting:
                if !verildi { verildi = true; bitti(nil) }
                c.cancel()
            default:
                break
            }
        }
        c.start(queue: kuyruk)
        kuyruk.asyncAfter(deadline: .now() + 3) {
            if !verildi { verildi = true; bitti(nil); c.cancel() }
        }
    }

    // MARK: Şifreli paket (4 bayt uzunluk + AES-GCM)
    private func cerceve(_ d: Data) -> Data {
        let n = UInt32(d.count)
        var o = Data([UInt8((n >> 24) & 255), UInt8((n >> 16) & 255), UInt8((n >> 8) & 255), UInt8(n & 255)])
        o.append(d)
        return o
    }

    private func paketle(_ m: DLMesaj) -> Data? {
        guard let j = try? JSONEncoder().encode(m) else { return nil }
        kilit.lock()
        let k = _anahtar
        kilit.unlock()
        guard let kutu = try? AES.GCM.seal(j, using: k), let c = kutu.combined else { return nil }
        return cerceve(c)
    }

    private func coz(_ g: Data) -> DLMesaj? {
        kilit.lock()
        let k = _anahtar
        kilit.unlock()
        guard let kutu = try? AES.GCM.SealedBox(combined: g),
              let acik = try? AES.GCM.open(kutu, using: k) else { return nil }
        return try? JSONDecoder().decode(DLMesaj.self, from: acik)
    }

    private func yeniMesaj(_ tur: String, _ govde: String, _ ek: [String: String]? = nil) -> DLMesaj {
        DLMesaj(tur: tur, gonderen: benimId, isim: cihazAdi, govde: govde, ek: ek, veri: nil)
    }

    private func yolla(_ c: NWConnection, _ m: DLMesaj, _ bitti: @escaping (Bool) -> Void) {
        guard let p = paketle(m) else { bitti(false); return }
        c.send(content: p, completion: .contentProcessed { e in bitti(e == nil) })
    }

    // MARK: Gelen bağlantılar
    private func gelenBaglanti(_ c: NWConnection) {
        let s = DLOturum()
        c.stateUpdateHandler = { st in
            switch st {
            case .failed, .cancelled: s.kapat()
            default: break
            }
        }
        c.start(queue: kuyruk)
        oku(c, s)
    }

    private func oku(_ c: NWConnection, _ s: DLOturum) {
        c.receive(minimumIncompleteLength: 4, maximumLength: 4) { [weak self] d, _, _, hata in
            guard let self = self, let d = d, d.count == 4, hata == nil else {
                s.kapat(); c.cancel(); return
            }
            let n = d.reduce(0) { ($0 << 8) | Int($1) }
            guard n > 0, n < 4_000_000 else { s.kapat(); c.cancel(); return }
            c.receive(minimumIncompleteLength: n, maximumLength: n) { g, _, _, h in
                guard let g = g, g.count == n, h == nil else { s.kapat(); c.cancel(); return }
                self.paketIsle(g, s)
                self.oku(c, s)
            }
        }
    }

    private func paketIsle(_ g: Data, _ s: DLOturum) {
        guard let m = coz(g) else {
            DispatchQueue.main.async {
                self.logEkle("\(self.zaman())  ⚠︎ paket çözülemedi (şifre uyuşmuyor olabilir)")
            }
            return
        }
        guard kIzinli.contains(m.gonderen) else {
            DispatchQueue.main.async {
                self.logEkle("\(self.zaman())  ⛔ izinsiz cihazdan paket engellendi: \(m.gonderen)")
            }
            return
        }
        switch m.tur {
        case "dosyaBas": dosyaAlBasla(m, s)
        case "dosyaParca":
            if let v = m.veri {
                try? s.fh?.write(contentsOf: v)
                s.alinan += Int64(v.count)
            }
        case "dosyaBit": dosyaAlBitir(s)
        default:
            DispatchQueue.main.async { self.gelenIsle(m) }
        }
    }

    private func dosyaAlBasla(_ m: DLMesaj, _ s: DLOturum) {
        s.kapat()
        var guvenli = (m.govde as NSString).lastPathComponent
        if guvenli.isEmpty { guvenli = "dosya" }
        let ad = "\(Int(Date().timeIntervalSince1970))_\(guvenli)"
        let yol = Self.dosyaKlasoru().appendingPathComponent(ad)
        FileManager.default.createFile(atPath: yol.path, contents: nil)
        s.fh = try? FileHandle(forWritingTo: yol)
        s.yol = yol
        s.ad = ad
        s.gonderen = m.isim
        s.toplam = Int64(m.ek?["boyut"] ?? "0") ?? 0
        s.alinan = 0
    }

    private func dosyaAlBitir(_ s: DLOturum) {
        guard s.yol != nil else { return }
        s.kapat()
        let ad = s.ad
        let kim = s.gonderen
        let boyut = s.alinan
        s.yol = nil
        DispatchQueue.main.async {
            self.logEkle("\(self.zaman())  ⬇︎ dosya alındı: \(ad) (\(boyut) bayt) ← \(kim)")
            self.alinanlar.insert(ad, at: 0)
            self.bildirimTitresimi()
        }
    }

    // MARK: Gelen mesaj / komut / durum (ana kanal)
    private func bildirimTitresimi() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    private func gelenIsle(_ m: DLMesaj) {
        let t = zaman()
        switch m.tur {
        case "mesaj", "grup":
            let et = m.tur == "grup" ? " (grup)" : ""
            mesajlar.insert("\(t)  \(m.isim)\(et): \(m.govde)", at: 0)
            if mesajlar.count > 100 { mesajlar = Array(mesajlar.prefix(100)) }
            logEkle("\(t)  ✉︎ \(m.isim): \(m.govde)")
            Haptics.light()
        case "sinyal":
            sonSinyal = "\(m.isim): \(m.govde)"
            logEkle("\(t)  🔔 sinyal \(m.isim): \(m.govde)")
            bildirimTitresimi()
        case "komut":
            komutCalistir(m)
        case "durum":
            durumUygula(m)
        default:
            logEkle("\(t)  ? bilinmeyen paket türü: \(m.tur)")
        }
    }

    private func komutCalistir(_ m: DLMesaj) {
        let t = zaman()
        switch m.govde {
        case "titret":
            logEkle("\(t)  ⚙︎ komut: titret ← \(m.isim)")
            bildirimTitresimi()
        case "uyari":
            logEkle("\(t)  ⚙︎ komut: uyarı ← \(m.isim)")
            sonSinyal = "⚠️ \(m.isim) uyardı"
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
        case "bilgi":
            logEkle("\(t)  ⚙︎ komut: bilgi ← \(m.isim)")
            let b = "\(cihazAdi) | iOS \(UIDevice.current.systemVersion) | rol: \(roller.sorted().joined(separator: ","))"
            mesajGonder("mesaj", govde: b, to: m.gonderen)
        default:
            logEkle("\(t)  ⛔ tanınmayan komut reddedildi: \(m.govde)")
        }
    }

    // MARK: Mesaj gönderme (tek cihaz veya grup)
    func hedefler() -> [String] {
        var g = Set<String>()
        var sonuc: [String] = []
        for c in cihazlar where izinli.contains(c.cihazId) {
            if g.insert(c.cihazId).inserted { sonuc.append(c.cihazId) }
        }
        return sonuc
    }

    private func yay(_ m: DLMesaj, hedef: String?) -> Int {
        let grup = hedef == nil || hedef == "tum"
        let idler: [String] = grup ? hedefler() : [hedef ?? ""]
        for id in idler { gonder(m, id, 0) }
        return idler.count
    }

    func mesajGonder(_ tur: String, govde: String, to hedef: String?) {
        let grup = hedef == nil || hedef == "tum"
        let tur2 = (grup && tur == "mesaj") ? "grup" : tur
        let m = yeniMesaj(tur2, govde)
        let n = yay(m, hedef: hedef)
        if n == 0 {
            logEkle("\(zaman())  ⚠︎ gönderilecek izinli ve çevrimiçi cihaz yok")
            return
        }
        logEkle("\(zaman())  → \(tur2) (\(n) cihaz): \(govde)")
        if tur == "mesaj" {
            mesajlar.insert("\(zaman())  ben → \(govde)", at: 0)
        }
    }

    private func uc(_ id: String) -> NWEndpoint? {
        for r in sonSonuclar {
            if case let .bonjour(k) = r.metadata, k.dictionary["id"] == id { return r.endpoint }
        }
        return nil
    }

    private func gonder(_ m: DLMesaj, _ id: String, _ deneme: Int) {
        guard let p = paketle(m) else { return }
        kuyruk.async {
            guard let ep = self.uc(id) else {
                self.tekrar(m, id, deneme, "cihaz bulunamadı")
                return
            }
            let c = NWConnection(to: ep, using: .tcp)
            let b = DLBayrak()
            let basarisiz = { (neden: String) in
                if b.bitti { return }
                b.bitti = true
                c.cancel()
                self.tekrar(m, id, deneme, neden)
            }
            c.stateUpdateHandler = { st in
                switch st {
                case .ready:
                    if b.basladi { return }
                    b.basladi = true
                    c.send(content: p, completion: .contentProcessed { e in
                        if e != nil { basarisiz("gönderilemedi"); return }
                        b.bitti = true
                        self.kuyruk.asyncAfter(deadline: .now() + 1) { c.cancel() }
                    })
                case .failed, .waiting:
                    basarisiz("bağlanamadı")
                default:
                    break
                }
            }
            c.start(queue: self.kuyruk)
            self.kuyruk.asyncAfter(deadline: .now() + 6) {
                if !b.basladi { basarisiz("zaman aşımı") }
            }
        }
    }

    private func tekrar(_ m: DLMesaj, _ id: String, _ deneme: Int, _ neden: String) {
        if deneme < Self.tekrarGecikmeleri.count {
            let d = Self.tekrarGecikmeleri[deneme]
            kuyruk.asyncAfter(deadline: .now() + d) { self.gonder(m, id, deneme + 1) }
        } else {
            DispatchQueue.main.async {
                self.logEkle("\(self.zaman())  ✗ teslim edilemedi (\(id)): \(neden)")
            }
        }
    }

    // MARK: Durum senkronizasyonu
    func ayarDegistir(_ k: String, _ v: String) {
        let t = Date().timeIntervalSince1970
        ortakAyarlar[k] = v
        ayarZamani[k] = t
        ayarKaydet()
        let m = yeniMesaj("durum", "", ["k": k, "v": v, "t": String(t)])
        let n = yay(m, hedef: "tum")
        logEkle("\(zaman())  ↻ ayar yayıldı: \(k) = \(v) (\(n) cihaz)")
    }

    private func ayarlariYay() {
        for (k, v) in ortakAyarlar {
            let m = yeniMesaj("durum", "", ["k": k, "v": v, "t": String(ayarZamani[k] ?? 0)])
            _ = yay(m, hedef: "tum")
        }
    }

    private func durumUygula(_ m: DLMesaj) {
        guard let k = m.ek?["k"], let v = m.ek?["v"], let t = Double(m.ek?["t"] ?? "") else { return }
        if t > (ayarZamani[k] ?? 0) {
            ortakAyarlar[k] = v
            ayarZamani[k] = t
            ayarKaydet()
            logEkle("\(zaman())  ↻ ayar eşitlendi: \(k) = \(v)")
        }
    }

    private func ayarKaydet() {
        let d = UserDefaults.standard
        d.set(ortakAyarlar, forKey: "dl_ayarlar")
        d.set(ayarZamani, forKey: "dl_ayar_t")
    }

    // MARK: Dosya transferi (kuyruk, ilerleme, yeniden deneme)
    func dosyaEkle(_ urller: [URL], hedef: String) {
        let idler: [String] = hedef == "tum" ? hedefler() : [hedef]
        if idler.isEmpty {
            logEkle("\(zaman())  ⚠︎ dosya için izinli ve çevrimiçi cihaz yok")
            return
        }
        for url in urller {
            let erisim = url.startAccessingSecurityScopedResource()
            defer { if erisim { url.stopAccessingSecurityScopedResource() } }
            let ad = url.lastPathComponent
            for id in idler {
                let gecici = FileManager.default.temporaryDirectory
                    .appendingPathComponent("\(UUID().uuidString)_\(ad)")
                do {
                    try FileManager.default.copyItem(at: url, to: gecici)
                } catch {
                    logEkle("\(zaman())  ✗ dosya okunamadı: \(ad)")
                    continue
                }
                let attr = try? FileManager.default.attributesOfItem(atPath: gecici.path)
                let boyut = (attr?[.size] as? NSNumber)?.int64Value ?? 0
                let aktId = UUID().uuidString
                aktarimlar.append(DLAktarim(id: aktId, ad: ad, hedef: id, toplam: boyut, gonderilen: 0, durum: "sırada"))
                dosyaBekleyen.append(DLIs(aktId: aktId, yol: gecici, ad: ad, hedef: id, toplam: boyut))
            }
        }
        dosyaIsle()
    }

    func aktarimTemizle() {
        aktarimlar.removeAll { $0.durum == "tamamlandı" || $0.durum.hasPrefix("başarısız") }
    }

    private func dosyaIsle() {
        guard !dosyaMesgul, !dosyaBekleyen.isEmpty else { return }
        dosyaMesgul = true
        let j = dosyaBekleyen.removeFirst()
        aktGuncelle(j.aktId, nil, "gönderiliyor")
        dosyaYolla(j, 0)
    }

    private func aktGuncelle(_ id: String, _ g: Int64?, _ d: String?) {
        guard let i = aktarimlar.firstIndex(where: { $0.id == id }) else { return }
        if let g = g { aktarimlar[i].gonderilen = g }
        if let d = d { aktarimlar[i].durum = d }
    }

    private func dosyaYolla(_ j: DLIs, _ deneme: Int) {
        kuyruk.async {
            guard let ep = self.uc(j.hedef) else {
                self.dosyaDene(j, deneme, "cihaz bulunamadı")
                return
            }
            guard let fh = try? FileHandle(forReadingFrom: j.yol) else {
                self.dosyaBitir(j, true, false, "dosya açılamadı")
                return
            }
            let c = NWConnection(to: ep, using: .tcp)
            let b = DLBayrak()
            let basarisiz = { (neden: String) in
                if b.bitti { return }
                b.bitti = true
                try? fh.close()
                c.cancel()
                self.dosyaDene(j, deneme, neden)
            }
            c.stateUpdateHandler = { st in
                switch st {
                case .ready:
                    if b.basladi { return }
                    b.basladi = true
                    let bas = self.yeniMesaj("dosyaBas", j.ad, ["boyut": String(j.toplam)])
                    self.yolla(c, bas) { ok in
                        if !ok { basarisiz("gönderilemedi"); return }
                        self.parcaGonder(c, fh, j, 0) { ok2 in
                            if b.bitti { return }
                            if !ok2 { basarisiz("gönderim kesildi"); return }
                            b.bitti = true
                            try? fh.close()
                            self.kuyruk.asyncAfter(deadline: .now() + 1) { c.cancel() }
                            self.dosyaBitir(j, true, true, "tamamlandı")
                        }
                    }
                case .failed, .waiting:
                    basarisiz("bağlanamadı")
                default:
                    break
                }
            }
            c.start(queue: self.kuyruk)
            self.kuyruk.asyncAfter(deadline: .now() + 8) {
                if !b.basladi { basarisiz("zaman aşımı") }
            }
        }
    }

    private func parcaGonder(_ c: NWConnection, _ fh: FileHandle, _ j: DLIs, _ gonderilen: Int64,
                             _ bitti: @escaping (Bool) -> Void) {
        let parca = try? fh.read(upToCount: 49152)
        guard let p = parca, !p.isEmpty else {
            yolla(c, yeniMesaj("dosyaBit", j.ad)) { ok in bitti(ok) }
            return
        }
        var m = yeniMesaj("dosyaParca", "")
        m.veri = p
        yolla(c, m) { ok in
            if !ok { bitti(false); return }
            let g = gonderilen + Int64(p.count)
            DispatchQueue.main.async { self.aktGuncelle(j.aktId, g, nil) }
            self.kuyruk.async { self.parcaGonder(c, fh, j, g, bitti) }
        }
    }

    private func dosyaDene(_ j: DLIs, _ deneme: Int, _ neden: String) {
        if deneme < Self.tekrarGecikmeleri.count {
            let d = Self.tekrarGecikmeleri[deneme]
            DispatchQueue.main.async {
                self.aktGuncelle(j.aktId, 0, "yeniden deneniyor (\(deneme + 1)): \(neden)")
            }
            kuyruk.asyncAfter(deadline: .now() + d) { self.dosyaYolla(j, deneme + 1) }
        } else {
            dosyaBitir(j, true, false, neden)
        }
    }

    private func dosyaBitir(_ j: DLIs, _ temizle: Bool, _ ok: Bool, _ neden: String) {
        try? FileManager.default.removeItem(at: j.yol)
        DispatchQueue.main.async {
            if ok {
                self.aktGuncelle(j.aktId, j.toplam, "tamamlandı")
                self.logEkle("\(self.zaman())  ⬆︎ dosya gönderildi: \(j.ad) → \(j.hedef)")
            } else {
                self.aktGuncelle(j.aktId, nil, "başarısız: \(neden)")
                self.logEkle("\(self.zaman())  ✗ dosya gönderilemedi: \(j.ad) (\(neden))")
            }
            self.dosyaMesgul = false
            self.dosyaIsle()
        }
    }
}
