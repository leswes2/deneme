import SwiftUI
import UIKit
import Security
import LocalAuthentication

// MARK: - Modeller
enum SifXAlanTur: String, Codable, CaseIterable {
    case metin, gizli, link, uzunNot

    var ad: String {
        switch self {
        case .metin: return "Metin"
        case .gizli: return "Gizli"
        case .link: return "Link"
        case .uzunNot: return "Uzun not"
        }
    }
}

struct SifXOzelAlan: Codable, Identifiable, Equatable {
    var id = UUID()
    var ad = ""
    var deger = ""
    var tur = SifXAlanTur.metin
}

struct SifXHesap: Codable, Identifiable, Equatable {
    var id = UUID()
    var platform = ""
    var kullanici = ""
    var sifre = ""
    var site = ""
    var etiket = ""
    var notlar = ""
    var favori = false
    var tarih = Date()
    // İsteğe bağlı: eski kayıtlarda bu anahtar yok, nil olarak çözülür
    var alanlar: [SifXOzelAlan]? = nil
}

extension SifXHesap {
    // Yeni kayıtta alanlar, eski kayıtta dolu sabit bilgiler
    var tumAlanlar: [SifXOzelAlan] {
        if let a = alanlar { return a }
        var l: [SifXOzelAlan] = []
        if !kullanici.isEmpty { l.append(SifXOzelAlan(ad: "Kullanıcı adı / e-posta", deger: kullanici, tur: .metin)) }
        if !sifre.isEmpty { l.append(SifXOzelAlan(ad: "Şifre", deger: sifre, tur: .gizli)) }
        if !site.isEmpty { l.append(SifXOzelAlan(ad: "Site adresi", deger: site, tur: .link)) }
        if !notlar.isEmpty { l.append(SifXOzelAlan(ad: "Not", deger: notlar, tur: .uzunNot)) }
        return l
    }

    var ilkGizli: String? {
        tumAlanlar.first(where: { $0.tur == .gizli && !$0.deger.isEmpty })?.deger
    }

    var altBilgi: String? {
        tumAlanlar.first(where: { $0.tur == .metin && !$0.deger.isEmpty })?.deger
    }

    // Gizli değerler aramaya dahil edilmez
    func eslesir(_ q: String) -> Bool {
        if q.isEmpty { return true }
        if platform.localizedCaseInsensitiveContains(q) || etiket.localizedCaseInsensitiveContains(q) { return true }
        return tumAlanlar.contains { $0.tur != .gizli && $0.deger.localizedCaseInsensitiveContains(q) }
    }
}

struct SifXKart: Codable, Identifiable, Equatable {
    var id = UUID()
    var ad = ""
    var sahip = ""
    var numara = ""
    var skt = ""
    var cvv = ""
    var banka = ""
    var notlar = ""
    var favori = false
    var tarih = Date()
}

struct SifXVeri: Codable {
    var hesaplar: [SifXHesap]
    var kartlar: [SifXKart]
}

struct SifXSecenek: Identifiable {
    let id = UUID()
    let baslik: String
    let aciklama: String
    let deger: String
}

struct SifXGucSonuc {
    var oran: Double
    var etiket: String
    var renk: Color
}

// MARK: - Güvenli rastgelelik
enum SifXRastgele {
    static func bayt() -> UInt8 {
        var b: UInt8 = 0
        let r = SecRandomCopyBytes(kSecRandomDefault, 1, &b)
        if r != errSecSuccess { b = UInt8.random(in: 0...255) }
        return b
    }
    static func sayi(_ n: Int) -> Int {
        if n <= 1 { return 0 }
        if n > 256 { return Int.random(in: 0..<n) }
        let limit = 256 - (256 % n)
        while true {
            let b = Int(bayt())
            if b < limit { return b % n }
        }
    }
    static func sec<T>(_ a: [T]) -> T { a[sayi(a.count)] }
    static func karistir<T>(_ a: [T]) -> [T] {
        var x = a
        if x.count > 1 {
            for i in stride(from: x.count - 1, to: 0, by: -1) {
                let j = sayi(i + 1)
                x.swapAt(i, j)
            }
        }
        return x
    }
}

// MARK: - Şifre üretici
enum SifXUret {
    static let kucukSet = Array("abcdefghijklmnopqrstuvwxyz")
    static let buyukSet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ")
    static let rakamSet = Array("0123456789")
    static let sembolSet = Array("!@#$%^&*-_+=?.:;")

    static func rastgele(uzunluk: Int, kucuk: Bool = true, buyuk: Bool = true, rakam: Bool = true, sembol: Bool = true) -> String {
        var sets: [[Character]] = []
        if kucuk { sets.append(kucukSet) }
        if buyuk { sets.append(buyukSet) }
        if rakam { sets.append(rakamSet) }
        if sembol { sets.append(sembolSet) }
        if sets.isEmpty { sets = [kucukSet] }
        let n = max(uzunluk, sets.count)
        var out: [Character] = sets.map { SifXRastgele.sec($0) }
        let hepsi = sets.flatMap { $0 }
        while out.count < n { out.append(SifXRastgele.sec(hepsi)) }
        return String(SifXRastgele.karistir(out))
    }

    static func guclendir(_ girdi: String) -> [SifXSecenek] {
        let g = girdi.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !g.isEmpty else { return [] }
        let harita: [Character: String] = ["a": "@", "e": "3", "i": "!", "o": "0", "s": "$", "l": "1", "t": "7"]
        var s = ""
        for c in g {
            let low = String(c).lowercased()
            if low.count == 1, let lc = low.first, let r = harita[lc], SifXRastgele.sayi(2) == 0 {
                s += r
            } else if c.isLetter && SifXRastgele.sayi(3) == 0 {
                s += String(c).uppercased()
            } else {
                s.append(c)
            }
        }
        var arr = Array(s)
        let ekler: [Character] = [SifXRastgele.sec(sembolSet), SifXRastgele.sec(rakamSet), SifXRastgele.sec(rakamSet), SifXRastgele.sec(sembolSet)]
        for e in ekler { arr.insert(e, at: SifXRastgele.sayi(arr.count + 1)) }
        let birinci = String(arr)
        let ikinci = birinci + "-" + rastgele(uzunluk: 8, sembol: false) + "-" + rastgele(uzunluk: 10)
        let ucuncu = rastgele(uzunluk: 24)
        return [
            SifXSecenek(baslik: "1 · GÜÇLENDİRİLMİŞ", aciklama: "Senin şifren: bazı harfler değişti, 4 karakter eklendi. Hatırlaması kolay.", deger: birinci),
            SifXSecenek(baslik: "2 · UZUN HÂL", aciklama: "Senin şifren + rastgele bloklar. Daha güçlü, yine de kısmen hatırlanır.", deger: ikinci),
            SifXSecenek(baslik: "3 · TAMAMEN RASTGELE", aciklama: "Şifrenle bağı yok, en güçlüsü. Kaydetmen gerekir.", deger: ucuncu)
        ]
    }
}

// MARK: - Güç ölçer (tahmini)
enum SifXGuc {
    static func olc(_ s: String) -> SifXGucSonuc {
        if s.isEmpty { return SifXGucSonuc(oran: 0, etiket: "—", renk: Color(hex: "7C8794")) }
        var havuz = 0
        if s.contains(where: { $0.isASCII && $0.isLowercase }) { havuz += 26 }
        if s.contains(where: { $0.isASCII && $0.isUppercase }) { havuz += 26 }
        if s.contains(where: { $0.isASCII && $0.isNumber }) { havuz += 10 }
        if s.contains(where: { $0.isASCII && !$0.isLetter && !$0.isNumber }) { havuz += 33 }
        if s.contains(where: { !$0.isASCII }) { havuz += 30 }
        var bit = Double(s.count) * log2(Double(max(havuz, 2)))
        let low = s.lowercased()
        if Set(low).count * 2 < s.count { bit *= 0.6 }
        let yaygin = ["123", "abc", "qwe", "pass", "sifre", "şifre", "admin", "parola", "0000", "1111", "qaz", "asd", "love", "test"]
        if yaygin.contains(where: { low.contains($0) }) { bit *= 0.7 }
        let oran = min(max(bit / 100.0, 0), 1)
        if bit < 40 { return SifXGucSonuc(oran: oran, etiket: "ZAYIF", renk: Color(hex: "E5484D")) }
        if bit < 60 { return SifXGucSonuc(oran: oran, etiket: "ORTA", renk: Color(hex: "F5A524")) }
        if bit < 80 { return SifXGucSonuc(oran: oran, etiket: "GÜÇLÜ", renk: Color(hex: "30A46C")) }
        return SifXGucSonuc(oran: oran, etiket: "ÇOK GÜÇLÜ", renk: Color(hex: "00D1B2"))
    }
}

// MARK: - Biçim / doğrulama
enum SifXFmt {
    static func rakamlar(_ s: String) -> String { String(s.filter { $0.isASCII && $0.isNumber }) }

    static func grupla(_ s: String) -> String {
        let d = Array(rakamlar(s).prefix(19))
        var out = ""
        for (i, c) in d.enumerated() {
            if i > 0 && i % 4 == 0 { out += " " }
            out.append(c)
        }
        return out
    }
    static func sktBicim(_ s: String) -> String {
        let d = String(rakamlar(s).prefix(4))
        if d.count > 2 { return String(d.prefix(2)) + "/" + String(d.dropFirst(2)) }
        return d
    }
    static func cvvBicim(_ s: String) -> String { String(rakamlar(s).prefix(4)) }

    static func maske(_ n: String) -> String {
        let d = rakamlar(n)
        if d.isEmpty { return "—" }
        if d.count < 4 { return String(repeating: "•", count: d.count) }
        return "•••• •••• •••• " + String(d.suffix(4))
    }
    static func luhn(_ n: String) -> Bool {
        let d = rakamlar(n).compactMap { $0.wholeNumberValue }
        guard d.count >= 12 else { return false }
        var toplam = 0
        for (i, v) in d.reversed().enumerated() {
            var x = v
            if i % 2 == 1 { x *= 2; if x > 9 { x -= 9 } }
            toplam += x
        }
        return toplam % 10 == 0
    }
    static func sktUyari(_ s: String) -> String? {
        let d = rakamlar(s)
        if d.isEmpty { return nil }
        guard d.count == 4, let ay = Int(d.prefix(2)), let yy = Int(d.suffix(2)), (1...12).contains(ay) else {
            return "Tarih hatalı (AA/YY)"
        }
        let c = Calendar.current.dateComponents([.year, .month], from: Date())
        let yil = 2000 + yy
        let cy = c.year ?? 0
        let cm = c.month ?? 0
        if yil < cy || (yil == cy && ay < cm) { return "Kartın süresi dolmuş" }
        return nil
    }
}

// MARK: - Keychain
enum SifXKeychain {
    private static func temel() -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: "darktools.sifx",
         kSecAttrAccount as String: "veri.v1"]
    }
    static func oku() -> (Data?, OSStatus) {
        var q = temel()
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: AnyObject?
        let st = SecItemCopyMatching(q as CFDictionary, &out)
        if st == errSecSuccess { return (out as? Data, st) }
        return (nil, st)
    }
    static func yaz(_ d: Data) -> OSStatus {
        let q = temel()
        let upd: [String: Any] = [kSecValueData as String: d]
        var st = SecItemUpdate(q as CFDictionary, upd as CFDictionary)
        if st == errSecItemNotFound {
            var a = q
            a[kSecValueData as String] = d
            a[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            st = SecItemAdd(a as CFDictionary, nil)
        }
        return st
    }
}

// MARK: - Depo
final class SifXStore: ObservableObject {
    static let shared = SifXStore()
    @Published private(set) var hesaplar: [SifXHesap] = []
    @Published private(set) var kartlar: [SifXKart] = []
    @Published var hata: String? = nil
    private var yuklendi = false

    func yukle() {
        let (veri, st) = SifXKeychain.oku()
        if st == errSecItemNotFound {
            hesaplar = []; kartlar = []; yuklendi = true; hata = nil
            return
        }
        guard st == errSecSuccess, let d = veri else {
            hata = "Keychain okunamadı (kod \(st))"; yuklendi = false
            return
        }
        guard let v = try? JSONDecoder().decode(SifXVeri.self, from: d) else {
            hata = "Kayıt çözülemedi, üzerine yazılmadı"; yuklendi = false
            return
        }
        hesaplar = v.hesaplar; kartlar = v.kartlar; yuklendi = true; hata = nil
    }

    func temizle() {
        hesaplar = []; kartlar = []; yuklendi = false
    }

    private func kaydet() {
        guard yuklendi else { hata = "Veri yüklenmedi, kaydedilmedi"; return }
        guard let d = try? JSONEncoder().encode(SifXVeri(hesaplar: hesaplar, kartlar: kartlar)) else {
            hata = "Veri kodlanamadı"; return
        }
        let st = SifXKeychain.yaz(d)
        hata = (st == errSecSuccess) ? nil : "Keychain'e yazılamadı (kod \(st))"
    }

    func ekleHesap(_ h: SifXHesap) {
        if let i = hesaplar.firstIndex(where: { $0.id == h.id }) { hesaplar[i] = h } else { hesaplar.append(h) }
        kaydet()
    }
    func ekleKart(_ k: SifXKart) {
        if let i = kartlar.firstIndex(where: { $0.id == k.id }) { kartlar[i] = k } else { kartlar.append(k) }
        kaydet()
    }
    func silHesap(_ id: UUID) { hesaplar.removeAll { $0.id == id }; kaydet() }
    func silKart(_ id: UUID) { kartlar.removeAll { $0.id == id }; kaydet() }
}

// MARK: - Face ID / parola
enum SifXKilit {
    static func dogrula(_ bitti: @escaping (Bool, String) -> Void) {
        let ctx = LAContext()
        var err: NSError?
        guard ctx.canEvaluatePolicy(.deviceOwnerAuthentication, error: &err) else {
            bitti(false, "Cihazda parola/Face ID yok, açılamaz.")
            return
        }
        ctx.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Şifreler bölümünü aç") { ok, _ in
            DispatchQueue.main.async { bitti(ok, ok ? "" : "Doğrulama olmadı.") }
        }
    }
}

// MARK: - Bildirim (toast)
final class SifXToast: ObservableObject {
    static let shared = SifXToast()
    @Published var mesaj: String? = nil
    private var sayac = 0
    func goster(_ s: String) {
        mesaj = s
        sayac += 1
        let c = sayac
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { [weak self] in
            if let self = self, self.sayac == c { self.mesaj = nil }
        }
    }
}

// MARK: - Pano (30 sn sonra silinir)
enum SifXPano {
    static func kopyala(_ s: String, saniye: TimeInterval = 30) {
        UIPasteboard.general.setItems([["public.utf8-plain-text": s]],
                                      options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(saniye)])
        Haptics.light()
        SifXToast.shared.goster("Kopyalandı · \(Int(saniye)) sn sonra silinir")
        DispatchQueue.main.asyncAfter(deadline: .now() + saniye) {
            if UIPasteboard.general.string == s { UIPasteboard.general.string = "" }
        }
    }
}
