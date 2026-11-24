// Sources/Saber/SBOgret.swift
import SwiftUI

struct SBOgretKayit: Identifiable {
    let id: Int
    let soru: String
    let cevap: String
}

enum SBOgret {

    // MARK: Tablolar
    static func hazirla() {
        _ = SBVeri.shared.calistir("CREATE TABLE IF NOT EXISTS ogret(id INTEGER PRIMARY KEY AUTOINCREMENT, soru TEXT NOT NULL, cevap TEXT NOT NULL, zaman REAL)")
        _ = SBVeri.shared.calistir("CREATE TABLE IF NOT EXISTS ogret_kisi(id INTEGER PRIMARY KEY AUTOINCREMENT, tur TEXT NOT NULL, deger TEXT NOT NULL, zaman REAL)")
    }

    // MARK: Tek giriş fonksiyonu (SBZeka çağırır)
    /// Eşleşme varsa cevabı döner, yoksa nil (o zaman LLM / anahtarsız akış devam eder).
    static func onCevap(_ mesaj: String) -> String? {
        hazirla()
        let m = mesaj.trimmingCharacters(in: .whitespacesAndNewlines)
        if m.isEmpty { return nil }
        let h = ham(m)
        let w = h.map { SBMetin.kucuk($0) }
        if w.isEmpty { return nil }

        if let c = ogretilenCevap(m) { return c }
        if let c = SBHatirlat.kur(m) { return c }
        if let c = komut(m, w) { return c }
        if let c = kisiSorusu(w) { return c }
        if let c = kisiYakala(h, w) { return c }
        if let c = kalip(w) { return c }
        if !SBAnahtar.var_, let c = bilgiCumlesi(m) { return c }
        return nil
    }

    // MARK: Öğretme (ekran kullanır)
    @discardableResult
    static func ogret(soru: String, cevap: String) -> Bool {
        hazirla()
        let s = soru.trimmingCharacters(in: .whitespacesAndNewlines)
        let c = cevap.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.isEmpty || c.isEmpty { return false }
        let norm = anahtar(s)
        for r in SBVeri.shared.sor("SELECT id, soru FROM ogret") {
            if anahtar(r.s("soru")) == norm {
                _ = SBVeri.shared.calistir("DELETE FROM ogret WHERE id=?", [r.i("id")])
            }
        }
        let sonuc = SBVeri.shared.calistir("INSERT INTO ogret(soru,cevap,zaman) VALUES(?,?,?)",
                                           [String(s.prefix(500)), String(c.prefix(1000)), SBBilgi.simdi()])
        return sonuc.tamam
    }

    static func hepsi() -> [SBOgretKayit] {
        hazirla()
        return SBVeri.shared.sor("SELECT id, soru, cevap FROM ogret ORDER BY id DESC").map {
            SBOgretKayit(id: Int($0.i("id")), soru: $0.s("soru"), cevap: $0.s("cevap"))
        }
    }

    static func sil(_ id: Int) {
        _ = SBVeri.shared.calistir("DELETE FROM ogret WHERE id=?", [id])
    }

    // MARK: Metin yardımcıları
    private static let trLocale = Locale(identifier: "tr_TR")

    private static func ham(_ s: String) -> [String] {
        s.split(whereSeparator: { !($0.isLetter || $0.isNumber) }).map { String($0) }
    }

    private static func kokler(_ s: String) -> [String] {
        ham(s).map { String(SBMetin.kucuk($0).prefix(5)) }
    }

    private static func anahtar(_ s: String) -> String {
        Array(Set(kokler(s))).sorted().joined(separator: " ")
    }

    private static func sec(_ kat: String, _ liste: [String]) -> String {
        if liste.count <= 1 { return liste.first ?? "" }
        let k = "sb_ogret_son_" + kat
        let son = Int(SBVeri.shared.metaOku(k) ?? "") ?? -1
        var i = Int.random(in: 0..<liste.count)
        if i == son { i = (i + 1) % liste.count }
        SBVeri.shared.metaYaz(k, String(i))
        return liste[i]
    }

    // MARK: Öğretilen cevap eşleştirme
    private static func ogretilenCevap(_ m: String) -> String? {
        let mk = Set(kokler(m))
        if mk.isEmpty { return nil }
        var en = 0.0
        var cev: String? = nil
        for r in SBVeri.shared.sor("SELECT soru, cevap FROM ogret") {
            let sk = Set(kokler(r.s("soru")))
            if sk.isEmpty { continue }
            let p = Double(mk.intersection(sk).count) / Double(mk.union(sk).count)
            if p > en {
                en = p
                cev = r.s("cevap")
            }
        }
        return en >= 0.6 ? cev : nil
    }

    // MARK: Komutlar
    private static func komut(_ m: String, _ w: [String]) -> String? {
        guard let ilk = w.first else { return nil }

        var govde = ""
        if let r = m.firstIndex(where: { $0.isWhitespace }) {
            govde = String(m[r...]).trimmingCharacters(in: CharacterSet(charactersIn: " :-–\n\t"))
        }

        if ilk == "araştır" || ilk == "arastir" {
            if govde.isEmpty { return "veri yok (araştırılacak konu yazılmadı)" }
            let konu = String(govde.prefix(120))
            let ok = SBBilgi.merakEkle(konu, oncelik: 1, kaynak: "kullanici")
            if ok {
                return "Araştırıyorum: \(konu). Uygulama açıkken taranır; kapalıyken tarama olmaz."
            }
            return "veri yok (konu eklenemedi; zaten kuyrukta olabilir)"
        }

        if ilk == "hatırla" || ilk == "hatirla" {
            if govde.isEmpty { return "veri yok (hatırlanacak bilgi yazılmadı)" }
            let ok = SBHafiza.hafizaEkle(govde, tur: "bilgi", onem: 0.8)
            return ok ? "Kaydettim, hatırlayacağım: \(govde)" : "veri yok (kaydedilemedi)"
        }

        if w.count <= 5 && (w.contains("öğrendin") || w.contains("ogrendin") || w.contains("öğrendiklerin")) {
            let o = SBVeri.shared.sor("SELECT metin, url FROM olgu ORDER BY zaman DESC LIMIT 3")
            if o.isEmpty { return "veri yok (henüz olgu öğrenmedim; tarama uygulama açıkken çalışır)" }
            return o.map { "Şunu öğrendim: \($0.s("metin")), kaynağı: \($0.s("url"))" }.joined(separator: "\n\n")
        }
        return nil
    }

    // MARK: Cümleyle sunma
    static func bilgiCumlesi(_ soru: String) -> String? {
        guard let ilk = SBBilgi.olguBul(soru, n: 1).first else { return nil }
        return "Bu konuda şunu öğrendim: \(ilk.s("metin")), kaynağı: \(ilk.s("url"))"
    }

    // MARK: Kişi bilgisi
    private static func kisiAl(_ tur: String) -> [String] {
        SBVeri.shared.sor("SELECT deger FROM ogret_kisi WHERE tur=? ORDER BY id", [tur]).map { $0.s("deger") }
    }

    private static func kisiSorusu(_ w: [String]) -> String? {
        if w.count > 6 { return nil }
        let s = Set(w)
        let soruKelime: Set<String> = ["ne", "neleri", "neyi", "nelerden", "hangi"]

        if s.contains("adım") && !s.isDisjoint(with: ["ne", "neydi", "nedir", "biliyor", "hatırlıyor"]) {
            if let ad = kisiAl("ad").last { return "Adın \(ad)." }
            return "veri yok (adını henüz söylemedin)"
        }
        if (s.contains("severim") || s.contains("seviyorum")) && !s.isDisjoint(with: soruKelime) {
            let l = kisiAl("sever")
            if l.isEmpty { return "veri yok (neleri sevdiğini henüz söylemedin)" }
            return "Sevdiklerin: " + l.joined(separator: ", ") + "."
        }
        if s.contains("beni") && !s.isDisjoint(with: ["tanıyor", "tanıyorsun", "biliyor", "biliyorsun"]) {
            let ad = kisiAl("ad").last
            let l = kisiAl("sever")
            if ad == nil && l.isEmpty { return "veri yok (hakkında henüz bir şey öğrenmedim)" }
            var p: [String] = []
            if let a = ad { p.append("Adın \(a).") }
            if !l.isEmpty { p.append("Sevdiklerin: " + l.joined(separator: ", ") + ".") }
            return p.joined(separator: " ")
        }
        return nil
    }

    private static func kisiYakala(_ h: [String], _ w: [String]) -> String? {
        if w.count > 8 { return nil }

        if let i = w.firstIndex(of: "adım"), i + 1 < h.count, (i == 0 || w[i - 1] == "benim") {
            let sonraki = w[i + 1]
            if !["ne", "neydi", "nedir"].contains(sonraki) && h[i + 1].count >= 2 {
                let ham = h[i + 1]
                let ad = String(ham.prefix(1)).uppercased(with: trLocale) + String(ham.dropFirst()).lowercased(with: trLocale)
                _ = SBVeri.shared.calistir("DELETE FROM ogret_kisi WHERE tur='ad'")
                _ = SBVeri.shared.calistir("INSERT INTO ogret_kisi(tur,deger,zaman) VALUES(?,?,?)",
                                           ["ad", ad, SBBilgi.simdi()])
                _ = SBHafiza.hafizaEkle("Kullanıcının adı \(ad).", tur: "bilgi", onem: 0.8)
                return "Memnun oldum, \(ad). Adını kaydettim."
            }
        }

        if let i = w.firstIndex(of: "severim"), i >= 1 {
            let dur: Set<String> = ["ben", "çok", "en", "de", "da", "bir", "gerçekten", "hep", "ama"]
            let parca = h[0..<i].filter { !dur.contains(SBMetin.kucuk($0)) }
            let ne = parca.suffix(4).joined(separator: " ")
            if !ne.isEmpty {
                let var_ = kisiAl("sever").contains { SBMetin.kucuk($0) == SBMetin.kucuk(ne) }
                if !var_ {
                    _ = SBVeri.shared.calistir("INSERT INTO ogret_kisi(tur,deger,zaman) VALUES(?,?,?)",
                                               ["sever", ne, SBBilgi.simdi()])
                    _ = SBHafiza.hafizaEkle("Kullanıcı şunu sever: \(ne).", tur: "bilgi", onem: 0.6)
                }
                return "Tamam, \(ne) sevdiğini kaydettim."
            }
        }
        return nil
    }

    // MARK: Kalıp sohbet
    private static func kalip(_ w: [String]) -> String? {
        let s = Set(w)
        let n = w.count
        func icerir(_ x: [String]) -> Bool { !s.isDisjoint(with: x) }

        if n <= 4 && icerir(["günaydın", "gunaydin", "tünaydın"]) {
            return sec("gunaydin", ["Günaydın. Dinliyorum.", "Günaydın. Güne hazırım."])
        }
        if n <= 4 && s.contains("iyi") && s.contains("geceler") {
            return sec("gece", ["İyi geceler.", "İyi geceler. İyi dinlenmeler."])
        }
        if n <= 4 && s.contains("iyi") && s.contains("akşamlar") {
            return sec("aksam", ["İyi akşamlar.", "İyi akşamlar. Dinliyorum."])
        }
        if n <= 5 && icerir(["nasılsın", "nasılsınız", "naber", "nbr", "nasilsin"]) {
            return sec("nasilsin", ["İyiyim, teşekkür ederim. Dinliyorum.",
                                    "Gayet iyiyim. Dinliyorum.",
                                    "Düzgün çalışıyorum, teşekkür ederim."])
        }
        if n <= 4 && icerir(["selam", "merhaba", "selamlar", "slm", "meraba", "selamün", "selamun"]) {
            return sec("selam", ["Selam. Dinliyorum.",
                                 "Merhaba. Nasıl yardımcı olabilirim?",
                                 "Selam. Buradayım.",
                                 "Merhaba. Emrinizdeyim."])
        }
        if n <= 5 && icerir(["teşekkürler", "teşekkür", "sağol", "sağolun", "eyvallah", "tesekkurler", "saol"]) {
            return sec("tesekkur", ["Rica ederim.", "Ne demek.", "Görevim."])
        }
        if n <= 5 && (icerir(["kimsin", "kimsiniz"]) || (s.contains("adın") && icerir(["ne", "nedir"]))) {
            let ad = SBAyar.ad
            return sec("kimsin", ["Ben \(ad). Bu telefonda çalışan, yerel ve kişisel bir yapay zekâ asistanıyım.",
                                  "Adım \(ad). Kendi kendine öğrenen kişisel bir asistanım."])
        }
        if n <= 5 && icerir(["yardım", "yardim", "komutlar", "yapabilirsin"]) {
            return "Yapabildiklerim:\n• araştır <konu>\n• hatırla <bilgi>\n• ne öğrendin\n• yarın 15:00'te anımsat <şey>\n• Adım <ad>, <şey> severim\n• ⋯ menüsündeki Öğret ekranından öğrettiğin cevaplar\n\nKalıp dışı sohbet için dil modeli gerekir; bilmediğime 'veri yok' derim."
        }
        if n <= 3 && icerir(["görüşürüz", "hoşçakal", "hoşça", "bye", "bay"]) {
            return sec("hosca", ["Görüşmek üzere.", "Hoşça kalın.", "İyi günler."])
        }
        return nil
    }
}

// MARK: Öğret ekranı
struct SBOgretEkrani: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("accentHex") private var accentHex = Theme.defaultHex

    @State private var soru = ""
    @State private var cevap = ""
    @State private var liste: [SBOgretKayit] = []
    @State private var bilgi: String? = nil

    var body: some View {
        let accent = Color(hex: accentHex)
        VStack(spacing: 0) {
            ust(accent)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    form(accent)
                    if let b = bilgi {
                        Text(b)
                            .font(.footnote)
                            .foregroundColor(.gray)
                    }
                    Text("Öğretilenler (\(liste.count))")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.gray)
                        .padding(.top, 6)
                    if liste.isEmpty {
                        Text("veri yok (henüz öğretilmiş cevap yok)")
                            .font(.footnote)
                            .foregroundColor(.gray)
                    }
                    ForEach(liste) { k in
                        kart(k, accent)
                    }
                    Color.clear.frame(height: 70)
                }
                .padding(12)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { yukle() }
    }

    private func ust(_ accent: Color) -> some View {
        HStack {
            Button {
                dismiss()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(accent)
                    .frame(width: 40, height: 40)
            }
            Spacer()
            Text("Öğret")
                .font(.system(size: 17, weight: .bold))
            Spacer()
            Color.clear.frame(width: 40, height: 40)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 4)
    }

    private func form(_ accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Şu denirse")
                .font(.system(size: 12))
                .foregroundColor(.gray)
            TextField("Soru", text: $soru, axis: .vertical)
                .lineLimit(1...3)
                .padding(10)
                .background(Color.gray.opacity(0.15))
                .cornerRadius(10)
            Text("Şöyle cevap ver")
                .font(.system(size: 12))
                .foregroundColor(.gray)
            TextField("Cevap", text: $cevap, axis: .vertical)
                .lineLimit(1...6)
                .padding(10)
                .background(Color.gray.opacity(0.15))
                .cornerRadius(10)
            Button {
                kaydet()
            } label: {
                Text("Kaydet")
                    .font(.system(size: 15, weight: .semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(accent.opacity(0.2))
                    .foregroundColor(accent)
                    .cornerRadius(10)
            }
        }
    }

    private func kart(_ k: SBOgretKayit, _ accent: Color) -> some View {
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 4) {
                Text(k.soru)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(accent)
                Text(k.cevap)
                    .font(.system(size: 14))
            }
            Spacer(minLength: 8)
            Button {
                Haptics.light()
                SBOgret.sil(k.id)
                yukle()
            } label: {
                Image(systemName: "trash")
                    .foregroundColor(.red)
                    .frame(width: 32, height: 32)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.gray.opacity(0.15))
        .cornerRadius(12)
    }

    private func kaydet() {
        Haptics.light()
        if SBOgret.ogret(soru: soru, cevap: cevap) {
            soru = ""
            cevap = ""
            bilgi = "Kaydedildi."
            yukle()
        } else {
            bilgi = "Kaydedilemedi (soru ve cevap boş olamaz)."
        }
    }

    private func yukle() {
        liste = SBOgret.hepsi()
    }
}
