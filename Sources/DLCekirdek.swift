import Foundation
import Network
import UIKit

struct DLCihaz: Identifiable {
    let id: String
    let isim: String
    let rol: String
    let platform: String
    let cihazId: String
    let surum: String
    let ip: String
}

final class DLMotor: ObservableObject {
    static let ortak = DLMotor()
    static let servisTuru = "_darklink._tcp"
    static let tumRoller = ["genel", "dosya", "komut"]
    static let protokolSurumu = "1"

    @Published var cihazlar: [DLCihaz] = []
    @Published var olaylar: [String] = []
    @Published var durum = "Kapalı"
    @Published var yayinDurum = "Kapalı"
    @Published var roller: Set<String> = []

    let benimId: String
    private let kuyruk = DispatchQueue(label: "darklink.motor")
    private var browser: NWBrowser?
    private var dinleyiciler: [String: NWListener] = [:]
    private var rolDurum: [String: String] = [:]
    private var calisiyor = false

    // Sadece "kuyruk" üzerinde kullanılır
    private var sonSonuclar: Set<NWBrowser.Result> = []
    private var ipler: [String: String] = [:]
    private var oncekiListe: [String: DLCihaz] = [:]

    private init() {
        let d = UserDefaults.standard
        if let k = d.string(forKey: "dl_id") {
            benimId = k
        } else {
            let y = String(UUID().uuidString.prefix(8))
            d.set(y, forKey: "dl_id")
            benimId = y
        }
        let kayit = d.string(forKey: "dl_roller") ?? "genel"
        let liste = kayit.split(separator: ",").map { String($0) }
        roller = liste.isEmpty ? ["genel"] : Set(liste)
    }

    func baslatEgerGerekirse() {
        if !calisiyor { baslat() }
    }

    func baslat() {
        calisiyor = true
        taramaBaslat()
        yayinBaslat()
    }

    func durdur() {
        calisiyor = false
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

    // MARK: Yayın (bu cihazı ağda görünür yapar, her rol ayrı servis)
    func yayinBaslat() {
        dinleyiciler.values.forEach { $0.cancel() }
        dinleyiciler = [:]
        rolDurum = [:]
        yayinDurum = "Başlatılıyor"
        let cihazAdi = UIDevice.current.name
        for rol in roller.sorted() {
            do {
                let l = try NWListener(using: .tcp)
                var txt = NWTXTRecord()
                txt["role"] = rol
                txt["id"] = benimId
                txt["ver"] = Self.protokolSurumu
                txt["plat"] = "ios"
                txt["name"] = cihazAdi
                l.service = NWListener.Service(
                    name: "\(cihazAdi)-\(benimId)-\(rol)",
                    type: Self.servisTuru,
                    domain: nil,
                    txtRecord: txt
                )
                l.newConnectionHandler = { baglanti in baglanti.cancel() }
                l.stateUpdateHandler = { [weak self] s in
                    let m: String
                    switch s {
                    case .ready: m = "yayında"
                    case .failed(let e): m = "hata: \(e)"
                    case .waiting(let e): m = "bekliyor: \(e)"
                    default: return
                    }
                    DispatchQueue.main.async {
                        guard let self = self else { return }
                        self.rolDurum[rol] = m
                        self.yayinDurum = self.rolDurum.sorted { $0.key < $1.key }
                            .map { "\($0.key): \($0.value)" }
                            .joined(separator: "\n")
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
        b.stateUpdateHandler = { [weak self] s in
            let m: String
            switch s {
            case .ready: m = "Taranıyor"
            case .failed(let e): m = "Hata: \(e)"
            case .waiting(let e): m = "Bekliyor: \(e)"
            case .cancelled: m = "Durdu"
            default: m = "Hazırlanıyor"
            }
            DispatchQueue.main.async { self?.durum = m }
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
            if txt["id"] == benimId { continue }
            var ad = "?"
            if case let .service(name, _, _, _) = r.endpoint { ad = name }
            let k = anahtar(r.endpoint)
            yeni[k] = DLCihaz(
                id: k,
                isim: txt["name"] ?? ad,
                rol: txt["role"] ?? "?",
                platform: txt["plat"] ?? "?",
                cihazId: txt["id"] ?? "?",
                surum: txt["ver"] ?? "?",
                ip: ipler[k] ?? "?"
            )
        }
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        let t = f.string(from: Date())
        var yeniOlaylar: [String] = []
        for (k, c) in yeni where oncekiListe[k] == nil {
            yeniOlaylar.append("\(t)  + \(c.isim) (\(c.rol))")
        }
        for (k, c) in oncekiListe where yeni[k] == nil {
            yeniOlaylar.append("\(t)  − \(c.isim) (\(c.rol))")
        }
        oncekiListe = yeni
        let sirali = yeni.values.sorted { ($0.isim, $0.rol) < ($1.isim, $1.rol) }
        DispatchQueue.main.async {
            self.cihazlar = sirali
            if !yeniOlaylar.isEmpty {
                self.olaylar.insert(contentsOf: yeniOlaylar.reversed(), at: 0)
                if self.olaylar.count > 100 {
                    self.olaylar = Array(self.olaylar.prefix(100))
                }
            }
        }
    }
}
