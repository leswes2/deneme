// Sources/Saber/SBZeka.swift
import Foundation
import Security

struct SBMesaj: Sendable {
    let rol: String      // "user" veya "assistant"
    let icerik: String
}

struct SBZekaHata: Error {
    let sebep: String
}

fileprivate extension String {
    var sbKirp: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}

// MARK: Değiştirilebilir LLM protokolü
protocol SBLLM: Sendable {
    func cevapla(sistem: String, mesajlar: [SBMesaj], azamiToken: Int) async throws -> String
}

// MARK: Keychain (API anahtarı)
enum SBAnahtar {
    private static let servis = "saber.api"
    private static let hesap = "anahtar"

    private static func temel() -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: servis,
         kSecAttrAccount as String: hesap]
    }

    static func oku() -> String? {
        var q = temel()
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess,
              let data = out as? Data,
              let s = String(data: data, encoding: .utf8),
              !s.sbKirp.isEmpty else { return nil }
        return s
    }

    @discardableResult
    static func yaz(_ anahtar: String) -> Bool {
        sil()
        let t = anahtar.sbKirp
        if t.isEmpty { return true }
        var q = temel()
        q[kSecValueData as String] = Data(t.utf8)
        q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        return SecItemAdd(q as CFDictionary, nil) == errSecSuccess
    }

    static func sil() {
        SecItemDelete(temel() as CFDictionary)
    }

    static var var_: Bool { oku() != nil }
}

// MARK: Bulut LLM (Anthropic Messages veya OpenAI uyumlu)
struct SBBulutLLM: SBLLM {
    private func birlestir(_ m: [SBMesaj]) -> [SBMesaj] {
        var c: [SBMesaj] = []
        for x in m {
            if let son = c.last, son.rol == x.rol {
                c[c.count - 1] = SBMesaj(rol: son.rol, icerik: son.icerik + "\n" + x.icerik)
            } else {
                c.append(x)
            }
        }
        while let ilk = c.first, ilk.rol != "user" { c.removeFirst() }
        return c
    }

    func cevapla(sistem: String, mesajlar: [SBMesaj], azamiToken: Int) async throws -> String {
        guard let anahtar = SBAnahtar.oku() else { throw SBZekaHata(sebep: "API anahtarı yok") }
        let adres = SBAyar.endpoint.sbKirp
        let modelAdi = SBAyar.model.sbKirp
        guard let url = URL(string: adres) else { throw SBZekaHata(sebep: "endpoint geçersiz") }
        let m = birlestir(mesajlar)
        if m.isEmpty { throw SBZekaHata(sebep: "mesaj yok") }
        let openai = SBAyar.saglayici.lowercased() == "openai"

        var istek = URLRequest(url: url, timeoutInterval: 60)
        istek.httpMethod = "POST"
        istek.setValue("application/json", forHTTPHeaderField: "content-type")

        let govde: [String: Any]
        if openai {
            istek.setValue("Bearer \(anahtar)", forHTTPHeaderField: "Authorization")
            var l: [[String: String]] = [["role": "system", "content": sistem]]
            for x in m { l.append(["role": x.rol, "content": x.icerik]) }
            govde = ["model": modelAdi, "messages": l]
        } else {
            istek.setValue(anahtar, forHTTPHeaderField: "x-api-key")
            istek.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
            let l = m.map { ["role": $0.rol, "content": $0.icerik] }
            govde = ["model": modelAdi, "max_tokens": azamiToken, "system": sistem, "messages": l]
        }
        istek.httpBody = try JSONSerialization.data(withJSONObject: govde)

        let (veri, yanit) = try await URLSession.shared.data(for: istek)
        let kod = (yanit as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(kod) else {
            var detay = ""
            if let jj = try? JSONSerialization.jsonObject(with: veri) as? [String: Any],
               let e = jj["error"] as? [String: Any],
               let mm = e["message"] as? String {
                detay = mm
            } else {
                detay = String((String(data: veri, encoding: .utf8) ?? "").prefix(120))
            }
            throw SBZekaHata(sebep: "HTTP \(kod) \(String(detay.prefix(160)))")
        }
        guard let j = try JSONSerialization.jsonObject(with: veri) as? [String: Any] else {
            throw SBZekaHata(sebep: "cevap okunamadı")
        }
        if openai {
            if let ch = (j["choices"] as? [[String: Any]])?.first,
               let msg = ch["message"] as? [String: Any],
               let t = msg["content"] as? String { return t.sbKirp }
        } else {
            if let blok = j["content"] as? [[String: Any]] {
                let t = blok.compactMap { $0["text"] as? String }.joined(separator: "\n")
                if !t.isEmpty { return t.sbKirp }
            }
        }
        throw SBZekaHata(sebep: "boş cevap")
    }
}

// MARK: Saber zekâ katmanı
@MainActor
final class SBZeka: ObservableObject {
    static let shared = SBZeka()

    @Published var dusunuyor = false
    @Published var sonHata: String? = nil

    /// Araştırılan konu ("Alan Walker"). Araştırma yoksa nil.
    @Published var aranan: String? = nil
    /// Son araştırmada bakılan siteler.
    @Published var sonKaynaklar: [SBOzet.Kaynak] = []

    /// Özel bir LLM atanırsa o kullanılır. Yoksa anahtar varsa bulut LLM.
    var ozelLLM: SBLLM? = nil

    var aktifLLM: SBLLM? {
        if let o = ozelLLM { return o }
        return SBAnahtar.var_ ? SBBulutLLM() : nil
    }

    var llmBagli: Bool { aktifLLM != nil }

    static let anahtarsizNot = "Not: Dil modeli bağlı değil. Akıcı sohbet yok; yalnızca kayıtlı bilgilerden arama yapıyorum."

    private var v: SBVeri { SBVeri.shared }

    // MARK: Tarayıcıya bağlama (SBTarayici.baslat'tan ÖNCE çağır)
    func baglaTarayici() {
        let t = SBTarayici.shared
        t.ayarGetir = { SBAyar.tarayiciAyar() }
        t.yeniKonuUret = { await SBZeka.shared.konuUret() }
    }

    // MARK: Sohbet
    func sohbet(_ mesaj0: String) async -> String {
        let mesaj = mesaj0.sbKirp
        if mesaj.isEmpty { return "veri yok (boş mesaj)" }
        dusunuyor = true
        aranan = nil
        sonKaynaklar = []
        defer { dusunuyor = false }

        let onceki = v.sor("SELECT icerik FROM konusma WHERE rol='asistan' ORDER BY id DESC LIMIT 1").first?.s("icerik")
        kaydet("kullanici", mesaj)
        SBHafiza.kurallardanHafiza(mesaj)

        let k = SBMetin.kucuk(mesaj)
        let sahipAdi = SBAyar.sahipler.first { k.contains(SBMetin.kucuk($0)) }
        if let s = sahipAdi {
            SBHafiza.hafizaEkle("Sahip \(s) ile görüşüldü.", tur: "bilgi", onem: 0.5)
        }
        let duzeltme = SBHafiza.duzeltmeMi(mesaj)

        var cevap: String
        var onCevapVar = false
        var arastirmaYapildi = false
        if let z = zamanCevabi(k) {
            cevap = z
            onCevapVar = true
        } else if let on = SBOgret.onCevap(mesaj) {
            if !SBAnahtar.var_ && on.hasPrefix("Bu konuda şunu öğrendim:") {
                cevap = await anahtarsizCevap(mesaj)
                arastirmaYapildi = true
            } else {
                cevap = on
            }
            onCevapVar = true
        } else if let llm = aktifLLM {
            do {
                cevap = try await llm.cevapla(sistem: sistemMetni(soru: mesaj, sahipVar: sahipAdi != nil),
                                              mesajlar: gecmis(),
                                              azamiToken: 1000)
                sonHata = nil
            } catch {
                let sebep = (error as? SBZekaHata)?.sebep ?? error.localizedDescription
                sonHata = sebep
                cevap = "veri yok (model hatası: \(sebep))\n\n" + (await anahtarsizCevap(mesaj))
                arastirmaYapildi = true
            }
        } else {
            cevap = await anahtarsizCevap(mesaj)
            arastirmaYapildi = true
        }

        // Hazır cevap (sohbet, saat, tarih, not vb.) varsa araştırma eklenmez.
        if !arastirmaYapildi && !onCevapVar && bilgiSorusuMu(mesaj) {
            if let ek = await arastirmaBlogu(mesaj) {
                cevap += "\n\n— Araştırma özeti —\n\n" + ek
            }
        }

        if sahipAdi != nil { cevap = hitapGarantile(cevap) }
        kaydet("asistan", cevap)

        if llmBagli && !onCevapVar {
            Task { await self.cikar(mesaj: mesaj, duzeltme: duzeltme, onceki: onceki) }
        }
        return cevap
    }

    // MARK: Saat, gün, tarih
    /// Saat, gün, tarih soruları doğrudan cihaz saatinden cevaplanır.
    private func zamanCevabi(_ k: String) -> String? {
        let t = k.filter { !"?!.,".contains($0) }.sbKirp
        let kelime = t.split(separator: " ").count
        if kelime == 0 || kelime > 5 { return nil }
        if t.contains("nedir") || t.contains("hakkında") || t.contains("anlat") { return nil }

        let simdi = Date()
        let f = DateFormatter()
        f.locale = Locale(identifier: "tr_TR")
        f.dateFormat = "HH:mm"
        let saat = f.string(from: simdi)
        f.dateFormat = "EEEE"
        let gun = f.string(from: simdi)
        f.dateFormat = "d MMMM yyyy"
        let tarih = f.string(from: simdi)
        f.dateFormat = "MMMM"
        let ay = f.string(from: simdi)
        f.dateFormat = "yyyy"
        let yil = f.string(from: simdi)

        if t.contains("saat kaç") || t.contains("saat kac") || t == "saat" {
            return "Saat \(saat)."
        }
        if t == "bugün ne" || t.contains("hangi gün") || t.contains("günlerden ne")
            || t.contains("bugün ne gün") || t.contains("bugün günlerden") {
            return "Bugün \(gun), \(tarih)."
        }
        if t.contains("ayın kaçı") || t.contains("bugünün tarihi") || t == "tarih" || t.contains("tarih ne") {
            return "Bugün \(tarih), \(gun)."
        }
        if t.contains("hangi ay") {
            return "Şu an \(ay) ayı."
        }
        if t.contains("hangi yıl") || t.contains("hangi sene") {
            return "Şu an \(yil)."
        }
        return nil
    }

    // MARK: Yardımcılar
    private func kaydet(_ rol: String, _ icerik: String) {
        v.calistir("INSERT INTO konusma(rol,icerik,zaman) VALUES(?,?,?)",
                   [rol, icerik, SBBilgi.simdi()])
    }

    private func gecmis() -> [SBMesaj] {
        let satirlar = v.sor("SELECT rol, icerik FROM konusma ORDER BY id DESC LIMIT 10")
        return satirlar.reversed().map {
            SBMesaj(rol: $0.s("rol") == "asistan" ? "assistant" : "user", icerik: $0.s("icerik"))
        }
    }

    private func hitapGarantile(_ c: String) -> String {
        let h = SBAyar.hitap
        let t = c.sbKirp
        if SBMetin.kucuk(t).hasPrefix(SBMetin.kucuk(h)) { return t }
        return "\(h), " + t
    }

    private func sistemMetni(soru: String, sahipVar: Bool) -> String {
        var s = """
        Adın \(SBAyar.ad). Sahibinin telefonunda çalışan, yerel ve kişisel bir yapay zekâ asistanısın. Kadınsın.
        Karakter: çok ciddi, ölçülü, zeki. Doğal ve akıcı Türkçe konuş. Emoji ve şaka kullanma. Sıcak ama mesafelisin. İtaatkârsın; yalnızca gerçekten zararlı bir istekte nazikçe reddedersin.
        Samimi biçimde sorulursa yapay zekâ olduğunu söyle. Bilmediğin şeyi uydurma; bilmiyorsan "veri yok" de ve sebebini yaz. Cevapları kısa tut.
        """
        if sahipVar {
            s += "\nMesajda sahibin adı geçti. Cevabına \"\(SBAyar.hitap),\" diyerek başla ve \"siz\" kipinde konuş."
        }
        let haf = SBHafiza.hafizaBul(soru, n: 6)
        if !haf.isEmpty {
            s += "\n\nHafıza:\n" + haf.map { "- \($0)" }.joined(separator: "\n")
        }
        let ders = SBHafiza.dersleriAl(n: 8)
        if !ders.isEmpty {
            s += "\n\nDersler (bu hataları tekrarlama):\n" + ders.map { "- \($0)" }.joined(separator: "\n")
        }
        let olgu = SBBilgi.olguBul(soru, n: 3)
        if !olgu.isEmpty {
            s += "\n\nÖğrendiğin olgular:\n" + olgu.map { "- \($0.s("metin")) (\($0.s("url")))" }.joined(separator: "\n")
        }
        let sayfa = SBBilgi.sayfaBul(soru, n: 2)
        if !sayfa.isEmpty {
            s += "\n\nİlgili sayfalar:\n" + sayfa.map { "- \($0.s("baslik")): \(String($0.s("metin").prefix(400))) (\($0.s("url")))" }.joined(separator: "\n")
        }
        return s
    }

    // MARK: Araştırma
    /// Mesaj bir bilgi sorusu mu? Komutlara (not, görev, hesap, hatırlatma vb.) araştırma eklenmez.
    private func bilgiSorusuMu(_ mesaj: String) -> Bool {
        let k = SBMetin.kucuk(mesaj)
        let komutlar = ["not ", "notlarım", "son not", "tüm notları", "görev", "biten görev",
                        "öğret", "unut", "hatırlat", "anımsat", "ne öğrendin", "bugün ne",
                        "yeni ne", "yardım", "saat kaç", "zar at", "yazı tura", "hatırla",
                        "nasılsın", "nasılsınız", "nasıl gidiyor", "naber", "ne haber"]
        for c in komutlar where k.hasPrefix(c) { return false }
        if k.contains("yüzde") || k.contains("üssü") || k.contains("kaç mil") { return false }

        let isaretler = ["nedir", "kimdir", "kim ", "hakkında", "anlat", "bilgi", "özet",
                         "araştır", "nasıl", "neden", "niçin", "nerede", "ne zaman",
                         "kaç yaşında", "ne demek", "nedr"]
        var sorulu = mesaj.hasSuffix("?")
        for i in isaretler where k.contains(i) { sorulu = true }
        if !sorulu { return false }

        if k.contains(where: { $0.isNumber }) && !k.contains("nedir") && !k.contains("hakkında") {
            return false
        }
        return true
    }

    /// Cevapta gerçekten kullanılan site sayısı.
    private static func kullanilanSayi(_ s: SBOzet.Sonuc) -> Int {
        s.kaynaklar.filter { $0.kullanildi }.count
    }

    /// Araştırır, bakılan siteleri kaydeder. Cevapta 2'den az site varsa canlı internet taraması yapar.
    private func arastir(_ soru: String) async -> SBOzet.Sonuc {
        let konu = SBOzet.cevapKonusu(soru)
        aranan = konu
        sonKaynaklar = []
        // Ekranın "aranıyor" yazısını gösterebilmesi için kısa bekleme.
        try? await Task.sleep(nanoseconds: 150_000_000)
        var s = SBOzet.arastir(soru)

        // Doğrulama için en az 2 farklı site gerekir. Yoksa farklı aramalarla canlı tara.
        let kisa = soru.split(separator: " ").count <= 4
        var sebep: String? = nil
        if (bilgiSorusuMu(soru) || kisa) && SBZeka.kullanilanSayi(s) < 2 {
            let sorgular = [konu, konu + " nedir", konu + " hakkında"]
            for q in sorgular {
                aranan = konu
                let c = await SBCanli.tara(q)
                if c.sayfa > 0 {
                    s = SBOzet.arastir(soru)
                } else if sebep == nil {
                    sebep = c.sebep
                }
                if SBZeka.kullanilanSayi(s) >= 2 { break }
            }
        }

        if s.kaynaklar.isEmpty {
            let neden = sebep ?? "uygun sayfa bulunamadı"
            let m = "veri yok (kayıtlarda yok; internette de uygun Türkçe sayfa bulunamadı: \(neden))"
            s = SBOzet.Sonuc(metin: m, aranan: s.aranan, kaynaklar: [])
        }

        aranan = s.kaynaklar.isEmpty ? nil : s.aranan
        sonKaynaklar = s.kaynaklar
        v.metaYaz("sb_son_konu", s.aranan)
        v.metaYaz("sb_son_kaynak", s.kaynaklar.map { "\($0.host)|\($0.url)|\($0.guven)|\($0.kullanildi ? "1" : "0")" }.joined(separator: "\n"))
        return s
    }

    /// Cevaba eklenecek araştırma özeti. Site bulunamazsa nil.
    private func arastirmaBlogu(_ soru: String) async -> String? {
        let s = await arastir(soru)
        if s.kaynaklar.isEmpty { return nil }
        return s.metin
    }

    // MARK: Anahtarsız mod
    private func anahtarsizCevap(_ soru: String) async -> String {
        let s = await arastir(soru)
        return s.metin
    }

    // MARK: Çıkarım (LLM)
    private func cikar(mesaj: String, duzeltme: Bool, onceki: String?) async {
        guard let llm = aktifLLM else { return }

        if mesaj.count >= 12 {
            let sis = "Kullanıcının mesajında kalıcı bir bilgi, tercih veya kural varsa her satıra tek kısa Türkçe cümle olarak yaz (en fazla 3 satır). Yoksa yalnızca YOK yaz. Başka hiçbir şey yazma."
            if let r = try? await llm.cevapla(sistem: sis,
                                              mesajlar: [SBMesaj(rol: "user", icerik: mesaj)],
                                              azamiToken: 200) {
                for satir in r.split(separator: "\n").prefix(3) {
                    SBHafiza.hafizaEkle(String(satir))
                }
            }
        }

        if duzeltme, let onceki = onceki {
            let sis = "Kullanıcı önceki cevabını düzeltti. Gelecekte aynı hatayı önlemek için tek cümlelik bir ders yaz. Çıkarılacak ders yoksa yalnızca YOK yaz. Başka hiçbir şey yazma."
            let girdi = "Önceki cevap: \(onceki)\n\nKullanıcının düzeltmesi: \(mesaj)"
            if let r = try? await llm.cevapla(sistem: sis,
                                              mesajlar: [SBMesaj(rol: "user", icerik: girdi)],
                                              azamiToken: 120) {
                SBHafiza.dersEkle(r)
            }
        }
    }

    /// Bir sayfa metninden olgu çıkarır ve kaydeder. Dönen sayı: eklenen olgu.
    @discardableResult
    func olguCikar(url: String, metin: String) async -> Int {
        guard let llm = aktifLLM else { return 0 }
        let sis = "Verilen metinden doğrulanabilir, kalıcı değeri olan en fazla 3 olguyu her satıra tek kısa Türkçe cümle olarak yaz. Metinde olmayan şeyi yazma. Yoksa yalnızca YOK yaz."
        guard let r = try? await llm.cevapla(sistem: sis,
                                             mesajlar: [SBMesaj(rol: "user", icerik: String(metin.prefix(3000)))],
                                             azamiToken: 300) else { return 0 }
        var n = 0
        for satir in r.split(separator: "\n").prefix(3) {
            let o = String(satir).sbKirp.trimmingCharacters(in: CharacterSet(charactersIn: "-•* "))
            if o.count < 10 || o.uppercased() == "YOK" { continue }
            SBBilgi.olguEkle(url: url, metin: o, onem: 0.5)
            n += 1
        }
        return n
    }

    // MARK: Tarayıcı için yeni konu üretimi
    func konuUret() async -> [String] {
        guard let llm = aktifLLM else { return [] }
        let ilgi = SBAyar.ilgiAlanlari
        let son = v.sor("SELECT metin FROM hafiza ORDER BY zaman DESC LIMIT 8").map { $0.s("metin") }
        if ilgi.isEmpty && son.isEmpty { return [] }
        let sis = "Sahibin ilgi alanlarına ve son hafızasına göre web'de araştırılacak en fazla 5 kısa arama konusu öner. Her satıra bir konu yaz, numara veya işaret koyma. Başka hiçbir şey yazma."
        let girdi = "İlgi alanları: \(ilgi.joined(separator: ", "))\nSon hafıza: \(son.joined(separator: " | "))"
        guard let r = try? await llm.cevapla(sistem: sis,
                                             mesajlar: [SBMesaj(rol: "user", icerik: girdi)],
                                             azamiToken: 200) else { return [] }
        return r.split(separator: "\n")
            .map { String($0).sbKirp.trimmingCharacters(in: CharacterSet(charactersIn: "-•*0123456789. ")) }
            .filter { $0.count >= 3 && $0.count <= 80 }
            .prefix(5)
            .map { $0 }
    }
}
