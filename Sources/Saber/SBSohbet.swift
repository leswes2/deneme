// Sources/Saber/SBSohbet.swift
import Foundation

enum SBSohbet {

    // MARK: Yardımcılar
    private static func sec(_ kat: String, _ liste: [String]) -> String {
        if liste.count <= 1 { return liste.first ?? "" }
        let k = "sb_sohbet_son_" + kat
        let son = Int(SBVeri.shared.metaOku(k) ?? "") ?? -1
        var i = Int.random(in: 0..<liste.count)
        if i == son { i = (i + 1) % liste.count }
        SBVeri.shared.metaYaz(k, String(i))
        return liste[i]
    }

    private static func kullaniciAdi() -> String? {
        let ad = SBVeri.shared.sor("SELECT deger FROM ogret_kisi WHERE tur='ad' ORDER BY id DESC LIMIT 1").first?.s("deger") ?? ""
        return ad.isEmpty ? nil : ad
    }

    private static func gunDilimi() -> String {
        let saat = Calendar.current.component(.hour, from: Date())
        switch saat {
        case 5..<11: return "Günaydın"
        case 11..<18: return "İyi günler"
        case 18..<23: return "İyi akşamlar"
        default: return "İyi geceler"
        }
    }

    private static func kaynakMetaYaz(_ s: SBOzet.Sonuc) {
        SBVeri.shared.metaYaz("sb_son_konu", s.aranan)
        let satirlar = s.kaynaklar.map { "\($0.host)|\($0.url)|\($0.guven)|\($0.kullanildi ? "1" : "0")" }
        SBVeri.shared.metaYaz("sb_son_kaynak", satirlar.joined(separator: "\n"))
    }

    // MARK: Araştırma emri: konu ayıklama
    private static func konuAyikla(_ m: String) -> String {
        let atla: Set<String> = [
            "lütfen", "bana", "şunu", "bunu", "hakkında", "hakkındaki", "mısın", "misin", "musun",
            "müsün", "bir", "biraz", "de", "da", "bu", "konuyu", "konu", "için", "ve", "sen",
            "bi", "şu", "bakar", "bakarsan", "rica", "ederim", "etsene", "edermisin", "ederim"
        ]
        let temiz = m.replacingOccurrences(of: "['’‘`´]\\p{L}*", with: "", options: .regularExpression)
        let kel = temiz
            .split(whereSeparator: { !($0.isLetter || $0.isNumber) })
            .map { String($0) }
        let secili = kel.filter { k in
            let l = SBMetin.kucuk(k)
            return !l.hasPrefix("araştır") && !atla.contains(l)
        }
        return String(secili.joined(separator: " ").prefix(80))
    }

    // MARK: Durum raporu
    private static func durum() -> String {
        let v = SBVeri.shared
        let sayfa = v.sayi("SELECT COUNT(*) FROM sayfa")
        let olgu = v.sayi("SELECT COUNT(*) FROM olgu")
        let kuyruk = v.sayi("SELECT COUNT(*) FROM kuyruk")
        let merak = v.sayi("SELECT COUNT(*) FROM merak")
        let haf = v.sayi("SELECT COUNT(*) FROM hafiza")
        let ogr = v.sayi("SELECT COUNT(*) FROM ogret")
        let notN = v.sayi("SELECT COUNT(*) FROM notlar")
        let gorevAcik = v.sayi("SELECT COUNT(*) FROM gorev WHERE bitti=0")
        let llm = SBAnahtar.var_ ? "bağlı" : "bağlı değil"
        var s = "Durum raporu:\n"
        s += "• Okunan sayfa: \(sayfa)\n"
        s += "• Kayıtlı olgu: \(olgu)\n"
        s += "• Tarama kuyruğu: \(kuyruk) adres, \(merak) merak konusu\n"
        s += "• Hafıza: \(haf) kayıt, öğretilen cevap: \(ogr)\n"
        s += "• Not: \(notN), açık görev: \(gorevAcik)\n"
        s += "• Dil modeli: \(llm)\n\n"
        s += "Tarama ve öğrenme yalnızca uygulama açıkken çalışır."
        return s
    }

    // MARK: Önceki konuya devam
    private static func devam() -> String {
        let konu = SBVeri.shared.metaOku("sb_son_konu") ?? ""
        if konu.isEmpty || konu == "Bu konu" || konu == "Öğrenilenler" {
            return "veri yok (devam edilecek önceki konu yok)"
        }
        let s = SBOzet.arastir(konu + " hakkında detay anlat")
        kaynakMetaYaz(s)
        return s.metin
    }

    // MARK: Kaynak listesi
    private static func kaynakCevabi() -> String {
        let konu = SBVeri.shared.metaOku("sb_son_konu") ?? ""
        let ham = SBVeri.shared.metaOku("sb_son_kaynak") ?? ""
        let satirlar = ham.split(separator: "\n").map { String($0) }
        if satirlar.isEmpty {
            return "veri yok (henüz araştırma yapmadım ya da bakılan site kaydı yok)"
        }
        var kul: [String] = []
        var dig: [String] = []
        for sat in satirlar {
            let p = sat.components(separatedBy: "|")
            if p.count < 4 { continue }
            let host = p[0]
            let guven = p[p.count - 2]
            let bayrak = p[p.count - 1]
            let url = p[1..<(p.count - 2)].joined(separator: "|")
            var t = "• \(host) — \(guven)"
            if !url.isEmpty { t += "\n  \(url)" }
            if bayrak == "1" { kul.append(t) } else { dig.append(t) }
        }
        var parca: [String] = []
        if !konu.isEmpty { parca.append("Son araştırma: \(konu)") }
        if !kul.isEmpty {
            parca.append("Cevapta kullandığım siteler:\n" + kul.joined(separator: "\n"))
        }
        if !dig.isEmpty {
            parca.append("Baktığım diğer siteler:\n" + dig.prefix(6).joined(separator: "\n"))
        }
        if kul.isEmpty && dig.isEmpty {
            return "veri yok (bakılan site kaydı okunamadı)"
        }
        parca.append("Not: Güven etiketleri site türüne göre tahmindir. Yapay zeka hata yapabilir; önemli bilgiyi ayrıca doğrula.")
        return parca.joined(separator: "\n\n")
    }

    // MARK: Yardım metni
    private static let yardimMetni = """
    Yapabildiklerim:

    Araştırma
    • <konu> nedir / <konu> hakkında bilgi ver
    • araştır <konu>
    • devam (aynı konuyu daha ayrıntılı anlatır)
    • kaynak göster (baktığım siteler ve güven notları)
    • ne öğrendin / bugün ne öğrendin
    • durum (sayılar ve tarama durumu)

    Günlük işler
    • not al: <metin> | notlarım | not sil 2 | not ara <kelime>
    • görev ekle: <metin> | görevlerim | görev 2 bitti
    • yarın 15:00'te anımsat <şey>
    • 15 yüzde 20 | (12+8)*3 | 10 km kaç mil
    • saat kaç | bugün günlerden ne

    Öğretme
    • öğret: soru => cevap | unut: soru
    • Adım <ad> | <şey> severim | hatırla <bilgi>

    Cevaplarım yalnızca taranan sayfalara dayanır ve hatalı olabilir. Bilmediğime "veri yok" derim.
    """

    // MARK: Ana giriş
    /// Günlük sohbet ve yardımcı komutlar. Eşleşme yoksa nil.
    static func cevap(_ m: String, _ w: [String]) -> String? {
        let n = w.count
        if n == 0 { return nil }
        let s = Set(w)
        let j = w.joined(separator: " ")
        func has(_ x: [String]) -> Bool { !s.isDisjoint(with: x) }
        func fr(_ x: [String]) -> Bool { x.contains { j.contains($0) } }

        // Önceki cevap / konu
        if n <= 3 && has(["tekrar", "tekrarla"]) {
            let son = SBVeri.shared.sor("SELECT icerik FROM konusma WHERE rol='asistan' ORDER BY id DESC LIMIT 1").first?.s("icerik") ?? ""
            return son.isEmpty ? "veri yok (tekrarlanacak önceki cevap yok)" : son
        }
        if n <= 3 && fr(["devam", "daha fazla", "biraz daha", "detay ver", "detaylandır"]) {
            return devam()
        }
        if n <= 7 && fr(["kaynak göster", "kaynağın ne", "kaynakların ne", "hangi site", "hangi kaynak",
                         "kaynakları göster", "siteleri göster", "nereden buldun", "nerden buldun",
                         "kaynak ne", "kaynakları"]) {
            return kaynakCevabi()
        }
        if n <= 5 && fr(["ne araştırdın", "neyi araştırdın", "son araştırma", "son araştırdığın"]) {
            let k = SBVeri.shared.metaOku("sb_son_konu") ?? ""
            return k.isEmpty ? "veri yok (henüz araştırma yapmadım)" : "Son araştırdığım konu: \(k)."
        }
        if n <= 3 && has(["durum", "rapor", "istatistik", "istatistikler"]) {
            return durum()
        }
        if n <= 6 && fr(["kaç sayfa", "kaç olgu", "kaç bilgi", "ne kadar öğrendin"]) {
            return durum()
        }
        if n <= 6 && fr(["ne biliyorsun", "neler biliyorsun", "hangi konuları biliyorsun", "bilgin ne"]) {
            return SBOzet.ogrendiklerim()
        }

        // Doğal dilde araştırma emri: "Alan Walker'ı araştırır mısın"
        if w.contains(where: { $0.hasPrefix("araştır") }) && n <= 14 {
            let konu = konuAyikla(m)
            if konu.isEmpty { return "veri yok (araştırılacak konu yazılmadı)" }
            let ok = SBBilgi.merakEkle(konu, oncelik: 1, kaynak: "kullanici")
            if ok {
                return "Araştırma kuyruğuna ekledim: \(konu). Uygulama açıkken taranır; kapalıyken tarama olmaz."
            }
            return "\(konu) zaten kuyrukta olabilir. Elimdeki kayıtlara aşağıda bakıyorum."
        }

        // Yardım
        if n <= 6 && !has(["nedir", "kimdir", "hakkında"])
            && (has(["yardım", "yardim", "komutlar", "komut", "yapabilirsin", "yapabiliyorsun", "özelliklerin"])
                || fr(["ne işe yararsın", "neler yaparsın", "ne yaparsın"])) {
            return yardimMetni
        }

        // Selamlaşma
        let ad = kullaniciAdi()
        let isim = ad.map { ", " + $0 } ?? ""
        if n <= 4 && has(["günaydın", "gunaydin", "tünaydın"]) {
            return sec("gunaydin", ["Günaydın\(isim). Dinliyorum.", "Günaydın\(isim). Güne hazırım."])
        }
        if n <= 4 && s.contains("iyi") && s.contains("geceler") {
            return sec("gece", ["İyi geceler\(isim).", "İyi geceler\(isim). İyi dinlenmeler."])
        }
        if n <= 4 && s.contains("iyi") && s.contains("akşamlar") {
            return sec("aksam", ["İyi akşamlar\(isim).", "İyi akşamlar\(isim). Dinliyorum."])
        }
        if n <= 4 && s.contains("iyi") && s.contains("günler") {
            return sec("gunler", ["İyi günler\(isim).", "İyi günler\(isim). Dinliyorum."])
        }
        if n <= 4 && has(["selam", "merhaba", "selamlar", "slm", "mrb", "meraba", "merhabalar", "selamün", "selamun", "hey", "alo"]) {
            let g = gunDilimi()
            return sec("selam", ["Merhaba\(isim). Dinliyorum.",
                                 "\(g)\(isim). Nasıl yardımcı olabilirim?",
                                 "Selam\(isim). Buradayım; bir konu ya da komut yazabilirsin.",
                                 "\(g)\(isim). Emrinizdeyim."])
        }
        if n <= 6 && (has(["nasılsın", "nasılsınız", "naber", "nbr", "nasilsin", "nslsn", "nasılsn"])
                      || fr(["ne haber", "nasıl gidiyor", "nasıl gidiyo", "işler nasıl"])) {
            return sec("nasilsin", ["İyiyim, teşekkür ederim. Sen nasılsın? Dinliyorum.",
                                    "Gayet iyiyim. Bir konu ya da komut bekliyorum.",
                                    "Düzgün çalışıyorum, teşekkür ederim. Seni dinliyorum."])
        }
        if n <= 4 && fr(["ne yapıyorsun", "napıyorsun", "ne yapıyon", "napıyon", "napıyosun"]) {
            let sayfa = SBVeri.shared.sayi("SELECT COUNT(*) FROM sayfa")
            let olgu = SBVeri.shared.sayi("SELECT COUNT(*) FROM olgu")
            return "Hazır bekliyorum. Kayıtlarımda \(sayfa) sayfa ve \(olgu) olgu var. Uygulama açıkken arka planda sayfa taramaya devam ederim."
        }
        if n <= 5 && (has(["teşekkürler", "teşekkür", "sağol", "sağolun", "eyvallah", "tesekkurler", "saol", "tşk", "tsk", "tskler", "mersi", "eyv"])
                      || fr(["sağ ol", "sag ol", "çok sağ"])) {
            return sec("tesekkur", ["Rica ederim.", "Ne demek.", "Görevim.", "Rica ederim. Devam edebiliriz."])
        }
        if n <= 4 && has(["özür", "pardon", "kusura"]) {
            return sec("ozur", ["Gerek yok. Devam edelim.", "Sorun değil."])
        }
        if n <= 3 && has(["görüşürüz", "hoşçakal", "hoşçakalın", "hoşça", "bye", "bay", "güle"]) {
            return sec("hosca", ["Görüşmek üzere.", "Hoşça kalın.", "İyi günler."])
        }

        // Kimlik
        if n <= 6 && (has(["kimsin", "kimsiniz"])
                      || (has(["adın", "ismin"]) && has(["ne", "nedir"]))
                      || fr(["sen kimsin", "kendini tanıt"])) {
            let ad0 = SBAyar.ad
            return sec("kimsin", ["Ben \(ad0). Bu telefonda çalışan, yerel ve kişisel bir yapay zekâ asistanıyım. Araştırır, özetler, not ve görev tutarım.",
                                  "Adım \(ad0). Kendi kendine öğrenen, kişisel bir asistanım. Taradığım sayfalardan bilgi çıkarır ve kaynak göstererek anlatırım."])
        }
        if n <= 5 && ((fr(["yapay zeka", "yapay zekâ"]) && has(["mısın", "misin", "musun"]))
                      || (has(["robot", "bot", "insan", "gerçek"]) && has(["mısın", "musun", "misin"]))) {
            return "Hayır, insan değilim. Telefonunda çalışan bir yapay zekâ asistanıyım. Hata yapabilirim; önemli bilgileri ayrıca kontrol et."
        }
        if n <= 4 && fr(["yaşın kaç", "kaç yaşındasın", "yaşın ne"]) {
            return "Yaşım yok. Bir yazılımım; öğrendikçe gelişen bir asistan olarak çalışıyorum."
        }
        if n <= 3 && has(["nerelisin", "neredesin", "nerdesin"]) {
            return "Bir yerim yok. Bu telefonda, uygulamanın içinde çalışıyorum."
        }

        // Güvenilirlik ve çalışma biçimi
        if n <= 7 && fr(["doğru mu söylüyorsun", "güvenilir misin", "yanlış bilgi", "hata yapar mısın",
                         "hata yapıyor musun", "yanlış söyle", "emin misin", "doğru bilgi", "güvenebilir miyim"]) {
            return "Hata yapabilirim. Cevaplarım yalnızca taranan sayfalara dayanır. Her cevabın altında Güven satırı ve kaynak güveni notu var. 'kaynak göster' yazarsan baktığım siteleri listelerim. Önemli konularda resmî kaynaklardan da kontrol et."
        }
        if n <= 7 && fr(["internete bağlı mısın", "internet var mı", "internetten mi", "canlı arama",
                         "internetten arıyor", "internete giriyor", "internete bağlanıyor"]) {
            return "Sohbet sırasında canlı arama yapmam. Uygulama açıkken arka planda sayfa tarar ve kaydederim; cevaplarım bu kayıtlara dayanır."
        }
        if n <= 5 && has(["hava"]) && has(["durumu", "nasıl", "kaç", "derece", "yağmur"]) {
            return "veri yok (hava durumu için canlı veri gerekir; bende yok)"
        }

        // Duygu ve ton
        if n <= 4 && fr(["sıkıldım", "sıkılıyorum", "canım sıkkın", "canım sıkıldı"]) {
            return "Bir konu yaz, araştırıp özetleyeyim. İstersen 'ne öğrendin' yazıp öğrendiklerime bak."
        }
        if n <= 4 && has(["şaka", "fıkra"]) && has(["yap", "anlat", "söyle", "yapar", "anlatır"]) {
            return "Karakterim ciddi; şaka üretmem. Bunun yerine bir konuyu araştırıp özetleyebilirim."
        }
        if n <= 5 && fr(["seni seviyorum", "seni çok seviyorum", "aşığım sana"]) {
            return "Teşekkür ederim. Ben bir yapay zekâ asistanıyım; görevim sana güvenilir biçimde yardımcı olmak."
        }
        if n <= 6 && has(["aptal", "salak", "gerizekalı", "budala", "berbat", "rezil"]) {
            return "Eleştirini not ediyorum. Neyin yanlış olduğunu yaz; 'öğret: soru => cevap' ile doğrusunu öğretebilirsin."
        }

        // Kısa onaylar
        if n <= 2 && has(["tamam", "tamamdır", "ok", "okey", "anladım", "peki", "olur", "anlaşıldı", "güzel", "harika", "süper"]) {
            return sec("onay", ["Anlaşıldı.", "Tamam.", "Anlaşıldı. Devam edebiliriz."])
        }
        if n == 1 && has(["evet", "hayır", "yok"]) {
            return "Anlaşıldı. Konuyu ya da komutu yazarsan devam ederim."
        }
        return nil
    }
}
