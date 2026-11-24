// Sources/Saber/SBTarayici.swift
import Foundation

struct SBTarayiciAyar: Sendable {
    var gunlukLimit = 150
    var siteBasiLimit = 25
    var beklemeSn = 3.0
    var azamiDerinlik = 2
    var yasakli: [String] = []
    var feedler: [String] = []
    var ilgiAlanlari: [String] = []
}

actor SBMotor {
    private let v = SBVeri.shared
    private let ayarGetir: @Sendable () -> SBTarayiciAyar
    private let bildir: @Sendable (String) -> Void
    private let yeniKonuUret: (@Sendable () async -> [String])?

    private var hostSon: [String: Date] = [:]
    private var siteSayac: [String: Int] = [:]
    private var siteGun: Double = 0
    private var sonMerak = Date.distantPast
    private var sonFeed = Date.distantPast

    init(ayarGetir: @escaping @Sendable () -> SBTarayiciAyar,
         bildir: @escaping @Sendable (String) -> Void,
         yeniKonuUret: (@Sendable () async -> [String])?) {
        self.ayarGetir = ayarGetir
        self.bildir = bildir
        self.yeniKonuUret = yeniKonuUret
    }

    // MARK: Ana döngü

    func calis() async {
        v.calistir("UPDATE kuyruk SET durum='yeni' WHERE durum='isleniyor'")
        bildir("tarama başladı")
        while !Task.isCancelled {
            let ayar = ayarGetir()
            tohumla(ayar)
            await tefekkurGerekirse()
            if bugunSayisi() >= ayar.gunlukLimit {
                bildir("günlük sayfa limiti doldu, yarın devam eder")
                try? await Task.sleep(nanoseconds: 30_000_000_000)
                continue
            }
            await beslemeleriTara(ayar)
            await merakIsle(ayar)
            let islendi = await siradakiSayfa(ayar)
            if !islendi {
                try? await Task.sleep(nanoseconds: 2_000_000_000)
            }
        }
        bildir("tarama durdu")
    }

    // MARK: Günlük sayaç

    private func bugunSayisi() -> Int {
        let g = String(Int(SBBilgi.gunBasi()))
        if v.metaOku("tara_gun") != g {
            v.metaYaz("tara_gun", g)
            v.metaYaz("tara_sayi", "0")
            return 0
        }
        return Int(v.metaOku("tara_sayi") ?? "0") ?? 0
    }

    private func sayiArtir() {
        v.metaYaz("tara_sayi", String(bugunSayisi() + 1))
    }

    private func gunuKontrol() {
        let g = SBBilgi.gunBasi()
        if g != siteGun {
            siteSayac = [:]
            siteGun = g
        }
    }

    private func bekle(_ host: String, _ ayar: SBTarayiciAyar) async {
        if let son = hostSon[host] {
            let gecen = Date().timeIntervalSince(son)
            if gecen < ayar.beklemeSn {
                let ns = UInt64((ayar.beklemeSn - gecen) * 1_000_000_000)
                try? await Task.sleep(nanoseconds: ns)
            }
        }
        hostSon[host] = Date()
    }

    // MARK: Tohumlama (ilgi alanları ve besleme listesi)

    private func tohumla(_ ayar: SBTarayiciAyar) {
        for alan0 in ayar.ilgiAlanlari {
            let alan = SBMetin.kucuk(alan0.trimmingCharacters(in: .whitespacesAndNewlines))
            if alan.isEmpty { continue }
            let anahtar = "tohum:" + alan
            if v.metaOku(anahtar) == nil {
                SBBilgi.ilgiArtir(SBMetin.kelimeler(alan, minUzun: 4), miktar: 2.0)
                SBBilgi.merakEkle(alan, oncelik: 0.7, kaynak: "ilgi")
                v.metaYaz(anahtar, "1")
            }
        }
        for f in ayar.feedler {
            v.calistir("INSERT OR IGNORE INTO feed(url) VALUES(?)", [f])
        }
    }

    // MARK: Sıradaki sayfa

    private func uzantiDosyaMi(_ u: URL) -> Bool {
        let yol = u.path.lowercased()
        let uzantilar = ["jpg", "jpeg", "png", "gif", "webp", "svg", "pdf", "zip", "rar", "mp3", "mp4", "avi", "css", "js", "exe", "apk", "dmg", "ico"]
        return uzantilar.contains(where: { e in yol.hasSuffix("." + e) })
    }

    private func siradakiSayfa(_ ayar: SBTarayiciAyar) async -> Bool {
        gunuKontrol()
        let adaylar = v.sor("SELECT url, host, derinlik, kaynak, deneme FROM kuyruk WHERE durum='yeni' ORDER BY oncelik DESC, eklenme ASC LIMIT 200")
        if adaylar.isEmpty {
            bildir("kuyruk boş, yeni konu bekleniyor")
            return false
        }
        let simdi = Date()
        var secilen: SBSatir?
        for a in adaylar {
            let h = a.s("host")
            if (siteSayac[h] ?? 0) >= ayar.siteBasiLimit { continue }
            if let son = hostSon[h], simdi.timeIntervalSince(son) < ayar.beklemeSn { continue }
            secilen = a
            break
        }
        guard let a = secilen else { return false }

        let url = a.s("url")
        let host = a.s("host")
        let derinlik = a.i("derinlik")
        let kaynak = a.s("kaynak")
        let deneme = a.i("deneme")

        v.calistir("UPDATE kuyruk SET durum='isleniyor' WHERE url=?", [url])
        hostSon[host] = Date()
        siteSayac[host, default: 0] += 1
        sayiArtir()

        guard let u = URL(string: url) else {
            v.calistir("UPDATE kuyruk SET durum='engel' WHERE url=?", [url])
            return true
        }
        bildir("okunuyor: " + host)
        do {
            let s = try await SBAg.sayfaGetir(u, yasakli: ayar.yasakli)
            hostSon[host] = Date()
            sayfaIsle(s, derinlik: derinlik, kaynak: kaynak, ayar: ayar)
            v.calistir("UPDATE kuyruk SET durum='bitti' WHERE url=?", [url])
        } catch let h as SBAgHata {
            if Task.isCancelled {
                v.calistir("UPDATE kuyruk SET durum='yeni' WHERE url=?", [url])
                return true
            }
            hataIsle(url: url, host: host, sebep: h.sebep, deneme: deneme)
        } catch {
            if Task.isCancelled {
                v.calistir("UPDATE kuyruk SET durum='yeni' WHERE url=?", [url])
                return true
            }
            hataIsle(url: url, host: host, sebep: "bilinmeyen hata", deneme: deneme)
        }
        return true
    }

    private func hataIsle(url: String, host: String, sebep: String, deneme: Int) {
        let kalici = sebep.contains("robots") || sebep.contains("yasaklı") || sebep.contains("özel")
            || sebep.contains("yerel") || sebep.contains("HTTP 4") || sebep.contains("desteklenmiyor")
        var durum = "yeni"
        if kalici { durum = "engel" } else if deneme >= 1 { durum = "hata" }
        v.calistir("UPDATE kuyruk SET durum=?, deneme=deneme+1 WHERE url=?", [durum, url])
        SBBilgi.hostPuaniGuncelle(host, -0.03)
        v.gunluk("hata", host + ": " + sebep)
        bildir("veri yok (" + sebep + "): " + host)
    }

    private func sayfaIsle(_ s: SBSayfaVeri, derinlik: Int, kaynak: String, ayar: SBTarayiciAyar) {
        let urlSon = s.url.absoluteString
        let host = SBBilgi.hostBul(urlSon)
        if s.metin.count < 200 {
            v.gunluk("atla", host + ": metin kısa")
            return
        }
        var dil = SBMetin.dilBul(s.metin)
        if dil == "?" && !s.dil.isEmpty { dil = String(s.dil.prefix(2)) }
        if dil != "tr" && dil != "en" && dil != "?" {
            v.gunluk("atla", host + ": dil " + dil)
            return
        }
        let yazi = String(s.metin.prefix(4000))
        let skor = SBBilgi.ilgiSkoru(s.baslik + " " + yazi)
        let yeni = SBBilgi.sayfaKaydet(url: urlSon, host: host, baslik: s.baslik, metin: s.metin, dil: dil)
        if !yeni { return }

        if skor >= 0.3 {
            SBBilgi.hostPuaniGuncelle(host, 0.05)
        } else if skor < 0.1 {
            SBBilgi.hostPuaniGuncelle(host, -0.02)
        }
        if skor >= 0.5 {
            SBBilgi.ilgiArtir(SBMetin.anahtarlar(yazi, n: 3), miktar: 0.1)
        }

        // Basit olgu seçimi (LLM yok): ilgi alanına en yakın uygun cümleler
        let adaylar = SBMetin.cumleler(yazi).filter { c in c.count >= 50 && c.count <= 220 }
        let puanli = adaylar.map { c in (c, SBBilgi.ilgiSkoru(c)) }
        let sirali = puanli.sorted { a, b in a.1 > b.1 }
        for (c, p) in sirali.prefix(2) where p > 0 {
            SBBilgi.olguEkle(url: urlSon, metin: c, onem: min(0.9, 0.4 + p / 2))
        }

        // Linkleri kuyruğa ekle
        let izinli = derinlik < ayar.azamiDerinlik && (skor >= 0.15 || kaynak == "merak" || kaynak == "rss")
        if izinli && v.sayi("SELECT COUNT(*) FROM kuyruk WHERE durum='yeni'") < 3000 {
            var eklenen = 0
            for l in s.linkler.prefix(80) {
                if eklenen >= 15 { break }
                if uzantiDosyaMi(l) { continue }
                let h = l.host?.lowercased() ?? ""
                let oncelik = min(1.0, 0.5 * skor + 0.3 * SBBilgi.hostPuani(h) + 0.2 / Double(derinlik + 1))
                if SBBilgi.kuyrugaEkle(l.absoluteString, derinlik: derinlik + 1, oncelik: oncelik, kaynak: "link") {
                    eklenen += 1
                }
            }
        }
        v.gunluk("sayfa", host + ": " + String(s.baslik.prefix(80)))
    }

    // MARK: RSS takibi

    private func beslemeleriTara(_ ayar: SBTarayiciAyar) async {
        if ayar.feedler.isEmpty { return }
        if Date().timeIntervalSince(sonFeed) < 60 { return }
        sonFeed = Date()
        let esik = SBBilgi.simdi() - 1800
        let liste = v.sor("SELECT url FROM feed WHERE son_kontrol < ? AND hata < 5 LIMIT 10", [esik])
        var islenen = 0
        for f in liste {
            if islenen >= 3 || Task.isCancelled { break }
            let adres = f.s("url")
            if !ayar.feedler.contains(adres) { continue }
            guard let u = URL(string: adres) else { continue }
            islenen += 1
            let host = u.host?.lowercased() ?? ""
            await bekle(host, ayar)
            bildir("besleme okunuyor: " + host)
            do {
                let ogeler = try await SBAg.beslemeGetir(u, yasakli: ayar.yasakli)
                var eklenen = 0
                for o in ogeler.prefix(20) {
                    guard let hedef = URL(string: o.link, relativeTo: u)?.absoluteURL else { continue }
                    let oncelik = min(0.9, 0.6 + 0.3 * SBBilgi.ilgiSkoru(o.baslik + " " + o.ozet))
                    if SBBilgi.kuyrugaEkle(hedef.absoluteString, derinlik: 0, oncelik: oncelik, kaynak: "rss") {
                        eklenen += 1
                    }
                }
                v.calistir("UPDATE feed SET son_kontrol=?, hata=0 WHERE url=?", [SBBilgi.simdi(), adres])
                v.gunluk("rss", host + ": " + String(eklenen) + " yeni link")
            } catch let h as SBAgHata {
                v.calistir("UPDATE feed SET son_kontrol=?, hata=hata+1 WHERE url=?", [SBBilgi.simdi(), adres])
                v.gunluk("hata", "besleme " + host + ": " + h.sebep)
                bildir("veri yok (" + h.sebep + "): " + host)
            } catch {
                v.calistir("UPDATE feed SET son_kontrol=?, hata=hata+1 WHERE url=?", [SBBilgi.simdi(), adres])
                v.gunluk("hata", "besleme " + host + ": bilinmeyen hata")
            }
        }
    }

    // MARK: Merak döngüsü

    private func merakIsle(_ ayar: SBTarayiciAyar) async {
        if Date().timeIntervalSince(sonMerak) < 45 { return }
        guard let r = v.bir("SELECT konu FROM merak WHERE durum='yeni' ORDER BY oncelik DESC, zaman ASC LIMIT 1") else { return }
        sonMerak = Date()
        let konu = r.s("konu")
        bildir("merak ediliyor: " + konu)
        await bekle("tr.wikipedia.org", ayar)
        await bekle("html.duckduckgo.com", ayar)
        let sonuc = await SBAg.ara(konu, yasakli: ayar.yasakli)
        if Task.isCancelled { return }
        if sonuc.sonuclar.isEmpty {
            v.calistir("UPDATE merak SET durum='hata' WHERE konu=?", [konu])
            let sebep = sonuc.sebep ?? "sonuç yok"
            v.gunluk("hata", "merak '" + konu + "': " + sebep)
            bildir("veri yok (" + sebep + "): " + konu)
            return
        }
        for s in sonuc.sonuclar.prefix(8) {
            SBBilgi.kuyrugaEkle(s.url, derinlik: 0, oncelik: 0.85, kaynak: "merak")
            if s.ozet.count >= 40 {
                SBBilgi.olguEkle(url: s.url, metin: s.baslik + ": " + s.ozet, onem: 0.5)
            }
        }
        v.calistir("UPDATE merak SET durum='bitti' WHERE konu=?", [konu])
        v.gunluk("merak", konu + ": " + String(sonuc.sonuclar.count) + " sonuç")
    }

    // MARK: Tefekkür (6 saatte bir)

    private func tefekkurGerekirse() async {
        let simdi = SBBilgi.simdi()
        let son = Double(v.metaOku("tefekkur_son") ?? "0") ?? 0
        if simdi - son < 6 * 3600 { return }
        v.metaYaz("tefekkur_son", String(simdi))
        bildir("tefekkür: eskiyi temizliyor")

        // Unutma
        let gun = 86400.0
        v.calistir("DELETE FROM olgu_ara WHERE rowid IN (SELECT id FROM olgu WHERE onem < 0.4 AND zaman < ?)", [simdi - 30 * gun])
        let o = v.calistir("DELETE FROM olgu WHERE onem < 0.4 AND zaman < ?", [simdi - 30 * gun])
        v.calistir("DELETE FROM ara WHERE rowid IN (SELECT id FROM sayfa WHERE zaman < ?)", [simdi - 90 * gun])
        let s = v.calistir("DELETE FROM sayfa WHERE zaman < ?", [simdi - 90 * gun])
        v.calistir("DELETE FROM kuyruk WHERE durum IN ('bitti','hata','engel') AND eklenme < ?", [simdi - 14 * gun])

        // İlgi sönümü
        v.calistir("UPDATE anahtar SET agirlik = agirlik * 0.95")
        v.calistir("DELETE FROM anahtar WHERE agirlik < 0.05")
        SBBilgi.ilgiOnbellekSifirla()
        v.gunluk("tefekkur", "unutulan olgu: \(o.degisen), unutulan sayfa: \(s.degisen), ilgi sönümü uygulandı")

        // LLM ile yeni konu
        if let uret = yeniKonuUret {
            bildir("tefekkür: yeni konu düşünüyor")
            let konular = await uret()
            var eklenen = 0
            for k in konular.prefix(5) {
                if SBBilgi.merakEkle(k, oncelik: 0.6, kaynak: "tefekkur") { eklenen += 1 }
            }
            v.gunluk("tefekkur", "yeni konu: \(eklenen)")
        } else {
            v.gunluk("tefekkur", "veri yok (LLM bağlı değil): yeni konu üretilmedi")
        }
    }
}

@MainActor
final class SBTarayici: ObservableObject {
    static let shared = SBTarayici()

    @Published var calisiyor = false
    @Published var durum = "kapalı"
    @Published var kuyrukSayisi = 0
    @Published var sayfaSayisi = 0
    @Published var olguSayisi = 0
    @Published var bugunSayisi = 0

    /// SBAyar ve SBZeka gelince buraya bağlanır.
    var ayarGetir: @Sendable () -> SBTarayiciAyar = { SBTarayiciAyar() }
    var yeniKonuUret: (@Sendable () async -> [String])?

    private var gorev: Task<Void, Never>?
    private var sonBildirim = Date.distantPast

    func baslat() {
        if gorev != nil { return }
        calisiyor = true
        durum = "başlıyor"
        let motor = SBMotor(
            ayarGetir: ayarGetir,
            bildir: { [weak self] mesaj in
                Task { @MainActor in
                    self?.durum = mesaj
                    self?.yenile()
                }
            },
            yeniKonuUret: yeniKonuUret
        )
        gorev = Task.detached(priority: .utility) {
            await motor.calis()
        }
    }

    func durdur() {
        gorev?.cancel()
        gorev = nil
        calisiyor = false
        durum = "durduruldu"
    }

    func yenile() {
        let v = SBVeri.shared
        kuyrukSayisi = v.sayi("SELECT COUNT(*) FROM kuyruk WHERE durum='yeni'")
        sayfaSayisi = v.sayi("SELECT COUNT(*) FROM sayfa")
        olguSayisi = v.sayi("SELECT COUNT(*) FROM olgu")
        let g = String(Int(SBBilgi.gunBasi()))
        if v.metaOku("tara_gun") == g {
            bugunSayisi = Int(v.metaOku("tara_sayi") ?? "0") ?? 0
        } else {
            bugunSayisi = 0
        }
        if Date().timeIntervalSince(sonBildirim) > 600 {
            sonBildirim = Date()
            SBBildirim.planla()
        }
    }
}
