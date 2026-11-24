// Sources/Saber/SBAltEkranlar.swift
import SwiftUI

private func sbZaman(_ t: Double) -> String {
    if t <= 0 { return "-" }
    let f = DateFormatter()
    f.dateFormat = "dd.MM HH:mm"
    return f.string(from: Date(timeIntervalSince1970: t))
}

private extension View {
    /// Alt ikon çubuğunun altında kalmasın diye boşluk bırakır.
    func sbAltBosluk() -> some View {
        safeAreaInset(edge: .bottom, spacing: 0) {
            Color.clear.frame(height: 70)
        }
    }
}

// MARK: Durum / Rapor

struct SBDurumEkrani: View {
    @ObservedObject private var tarayici = SBTarayici.shared
    @ObservedObject private var zeka = SBZeka.shared
    @State private var hafizaN = 0
    @State private var dersN = 0
    @State private var kayitlar: [(Double, String, String)] = []

    var body: some View {
        List {
            Section("Tarama") {
                satir("Durum", tarayici.durum)
                satir("Çalışıyor", tarayici.calisiyor ? "evet" : "hayır")
                satir("Bugün okunan sayfa", "\(tarayici.bugunSayisi)")
                satir("Kuyrukta", "\(tarayici.kuyrukSayisi)")
                satir("Toplam sayfa", "\(tarayici.sayfaSayisi)")
                satir("Toplam olgu", "\(tarayici.olguSayisi)")
                Button(tarayici.calisiyor ? "Taramayı durdur" : "Taramayı başlat") {
                    if tarayici.calisiyor {
                        tarayici.durdur()
                    } else {
                        zeka.baglaTarayici()
                        tarayici.baslat()
                    }
                    yukle()
                }
                Text("Uygulama kapalıyken tarama ve öğrenme olmaz.")
                    .font(.footnote)
                    .foregroundColor(.gray)
            }
            Section("Zekâ") {
                satir("Dil modeli", zeka.llmBagli ? "bağlı" : "bağlı değil")
                if let h = zeka.sonHata {
                    satir("Son hata", h)
                }
                satir("Hafıza kaydı", "\(hafizaN)")
                satir("Ders", "\(dersN)")
            }
            Section("Son kayıtlar") {
                if kayitlar.isEmpty {
                    Text("veri yok (günlük boş)").foregroundColor(.gray)
                }
                ForEach(0..<kayitlar.count, id: \.self) { i in
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(sbZaman(kayitlar[i].0)) · \(kayitlar[i].1)")
                            .font(.system(size: 11))
                            .foregroundColor(.gray)
                        Text(kayitlar[i].2)
                            .font(.system(size: 13))
                    }
                }
            }
        }
        .sbAltBosluk()
        .navigationTitle("Durum / Rapor")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Yenile") { yukle() }
            }
        }
        .onAppear { yukle() }
    }

    private func satir(_ a: String, _ b: String) -> some View {
        HStack {
            Text(a)
            Spacer()
            Text(b).foregroundColor(.gray).multilineTextAlignment(.trailing)
        }
        .font(.system(size: 14))
    }

    private func yukle() {
        tarayici.yenile()
        let v = SBVeri.shared
        hafizaN = v.sayi("SELECT COUNT(*) FROM hafiza")
        dersN = v.sayi("SELECT COUNT(*) FROM ders")
        let s = v.sor("SELECT zaman, tur, mesaj FROM gunluk ORDER BY id DESC LIMIT 40")
        kayitlar = s.map { ($0.f("zaman"), $0.s("tur"), $0.s("mesaj")) }
    }
}

// MARK: Hafıza

struct SBHafizaEkrani: View {
    @State private var liste: [(Int, String)] = []

    var body: some View {
        List {
            if liste.isEmpty {
                Text("veri yok (hafıza boş)").foregroundColor(.gray)
            }
            ForEach(0..<liste.count, id: \.self) { i in
                Text(liste[i].1).font(.system(size: 14))
            }
            .onDelete { idx in
                let v = SBVeri.shared
                for i in idx {
                    let id = liste[i].0
                    v.calistir("DELETE FROM haf_ara WHERE rowid=?", [id])
                    v.calistir("DELETE FROM hafiza WHERE id=?", [id])
                }
                yukle()
            }
        }
        .sbAltBosluk()
        .navigationTitle("Hafıza")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { yukle() }
    }

    private func yukle() {
        let s = SBVeri.shared.sor("SELECT id, metin FROM hafiza ORDER BY zaman DESC LIMIT 200")
        liste = s.map { ($0.i("id"), $0.s("metin")) }
    }
}

// MARK: Dersler

struct SBDerslerEkrani: View {
    @State private var liste: [String] = []

    var body: some View {
        List {
            if liste.isEmpty {
                Text("veri yok (henüz ders yok)").foregroundColor(.gray)
            }
            ForEach(0..<liste.count, id: \.self) { i in
                Text(liste[i]).font(.system(size: 14))
            }
        }
        .sbAltBosluk()
        .navigationTitle("Dersler")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Hepsini sil", role: .destructive) {
                    SBVeri.shared.calistir("DELETE FROM ders")
                    yukle()
                }
            }
        }
        .onAppear { yukle() }
    }

    private func yukle() {
        liste = SBHafiza.dersleriAl(n: 100)
    }
}

// MARK: Öğrendiklerim

struct SBOgrendiklerimEkrani: View {
    @State private var liste: [(Int, String, String)] = []

    var body: some View {
        List {
            if liste.isEmpty {
                Text("veri yok (henüz olgu öğrenilmedi)").foregroundColor(.gray)
            }
            ForEach(0..<liste.count, id: \.self) { i in
                VStack(alignment: .leading, spacing: 3) {
                    Text(liste[i].1).font(.system(size: 14))
                    Text(liste[i].2)
                        .font(.system(size: 11))
                        .foregroundColor(.gray)
                        .lineLimit(1)
                }
            }
            .onDelete { idx in
                let v = SBVeri.shared
                for i in idx {
                    let id = liste[i].0
                    v.calistir("DELETE FROM olgu_ara WHERE rowid=?", [id])
                    v.calistir("DELETE FROM olgu WHERE id=?", [id])
                }
                yukle()
            }
        }
        .sbAltBosluk()
        .navigationTitle("Öğrendiklerim")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { yukle() }
    }

    private func yukle() {
        let s = SBVeri.shared.sor("SELECT id, metin, url FROM olgu ORDER BY zaman DESC LIMIT 100")
        liste = s.map { ($0.i("id"), $0.s("metin"), $0.s("url")) }
    }
}

// MARK: Ayarlar

struct SBAyarEkrani: View {
    @State private var yuklendi = false
    @State private var anahtar = ""
    @State private var anahtarVar = false
    @State private var saglayici = "anthropic"
    @State private var model = ""
    @State private var endpoint = ""
    @State private var ad = ""
    @State private var hitap = ""
    @State private var sahipler = ""
    @State private var ilgi = ""
    @State private var feedler = ""
    @State private var yasakli = ""
    @State private var gunluk = ""
    @State private var siteBasi = ""
    @State private var bekleme = ""
    @State private var derinlik = ""
    @State private var mesaj = ""

    var body: some View {
        Form {
            if !mesaj.isEmpty {
                Section {
                    Text(mesaj).font(.footnote).foregroundColor(.orange)
                }
            }
            Section("API anahtarı") {
                SecureField("Anahtarı yapıştır", text: $anahtar)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Text(anahtarVar ? "Kayıtlı anahtar var." : "Kayıtlı anahtar yok.")
                    .font(.footnote).foregroundColor(.gray)
                Button("Anahtarı kaydet") {
                    let ok = SBAnahtar.yaz(anahtar)
                    anahtar = ""
                    anahtarVar = SBAnahtar.var_
                    mesaj = ok ? "Anahtar kaydedildi." : "veri yok (anahtar kaydedilemedi)"
                }
                if anahtarVar {
                    Button("Anahtarı sil", role: .destructive) {
                        SBAnahtar.sil()
                        anahtarVar = SBAnahtar.var_
                        mesaj = "Anahtar silindi."
                    }
                }
            }
            Section("Model") {
                Picker("Sağlayıcı", selection: $saglayici) {
                    Text("Anthropic").tag("anthropic")
                    Text("OpenAI uyumlu").tag("openai")
                }
                .pickerStyle(.segmented)
                TextField("Model adı", text: $model)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                TextField("Endpoint", text: $endpoint)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button("Endpoint: Anthropic varsayılanı") {
                    endpoint = "https://api.anthropic.com/v1/messages"
                    saglayici = "anthropic"
                }
                Button("Endpoint: OpenAI varsayılanı") {
                    endpoint = "https://api.openai.com/v1/chat/completions"
                    saglayici = "openai"
                }
                Button("Groq ayarlarını doldur") {
                    endpoint = "https://api.groq.com/openai/v1/chat/completions"
                    model = "llama-3.3-70b-versatile"
                    saglayici = "openai"
                }
            }
            Section("Kişilik") {
                TextField("Ad", text: $ad)
                TextField("Hitap", text: $hitap)
                alan("Sahip isimleri (satır satır)", $sahipler)
            }
            Section("Tarama konuları") {
                alan("İlgi alanları (satır satır)", $ilgi)
                alan("Feed listesi, RSS adresleri (satır satır)", $feedler)
                alan("Yasaklı alanlar (satır satır)", $yasakli)
            }
            Section("Limitler (boş = varsayılan)") {
                TextField("Günlük sayfa limiti (150)", text: $gunluk).keyboardType(.numberPad)
                TextField("Site başına limit (25)", text: $siteBasi).keyboardType(.numberPad)
                TextField("Bekleme saniye (3)", text: $bekleme).keyboardType(.decimalPad)
                TextField("Azami derinlik (2)", text: $derinlik).keyboardType(.numberPad)
            }
            Section {
                Button("Ayarları kaydet") { kaydet() }
            }
        }
        .sbAltBosluk()
        .navigationTitle("Ayarlar")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Kaydet") { kaydet() }
            }
        }
        .onAppear { yukle() }
    }

    private func alan(_ baslik: String, _ b: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(baslik).font(.footnote).foregroundColor(.gray)
            TextEditor(text: b)
                .frame(minHeight: 70)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
        }
    }

    private func sayiOku(_ k: String) -> String {
        let d = UserDefaults.standard
        return d.object(forKey: k) == nil ? "" : String(d.integer(forKey: k))
    }

    private func yukle() {
        if yuklendi { return }
        yuklendi = true
        anahtarVar = SBAnahtar.var_
        saglayici = SBAyar.saglayici.lowercased() == "openai" ? "openai" : "anthropic"
        model = SBAyar.model
        endpoint = SBAyar.endpoint
        ad = SBAyar.ad
        hitap = SBAyar.hitap
        sahipler = SBAyar.listeden(SBAyar.sahipler)
        ilgi = SBAyar.listeden(SBAyar.ilgiAlanlari)
        feedler = SBAyar.listeden(SBAyar.feedler)
        yasakli = SBAyar.listeden(SBAyar.yasakli)
        gunluk = sayiOku(SBAyar.K.gunlukLimit)
        siteBasi = sayiOku(SBAyar.K.siteBasiLimit)
        derinlik = sayiOku(SBAyar.K.azamiDerinlik)
        let d = UserDefaults.standard
        bekleme = d.object(forKey: SBAyar.K.beklemeSn) == nil ? "" : String(d.double(forKey: SBAyar.K.beklemeSn))
    }

    private func tamYaz(_ k: String, _ s: String) {
        let d = UserDefaults.standard
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        if let x = Int(t), x > 0 {
            d.set(x, forKey: k)
        } else {
            d.removeObject(forKey: k)
        }
    }

    private func kaydet() {
        SBAyar.saglayici = saglayici
        SBAyar.model = model
        SBAyar.endpoint = endpoint
        SBAyar.ad = ad
        SBAyar.hitap = hitap
        SBAyar.sahipler = SBAyar.listeye(sahipler)
        SBAyar.ilgiAlanlari = SBAyar.listeye(ilgi)
        SBAyar.feedler = SBAyar.listeye(feedler)
        SBAyar.yasakli = SBAyar.listeye(yasakli)
        tamYaz(SBAyar.K.gunlukLimit, gunluk)
        tamYaz(SBAyar.K.siteBasiLimit, siteBasi)
        tamYaz(SBAyar.K.azamiDerinlik, derinlik)
        let d = UserDefaults.standard
        let b = bekleme.replacingOccurrences(of: ",", with: ".")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if let x = Double(b), x > 0 {
            d.set(x, forKey: SBAyar.K.beklemeSn)
        } else {
            d.removeObject(forKey: SBAyar.K.beklemeSn)
        }
        mesaj = "Ayarlar kaydedildi."
    }
}
