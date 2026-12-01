// Sources/DarkSQLiView.swift
import SwiftUI

struct DarkSQLiView: View {
    @State private var hedefURL: String = ""
    @State private var yontem: String = "GET"
    @State private var siddet: SQLiSiddet = .orta
    @State private var gecikmeMs: Double = 250

    @State private var postMetni: String = ""
    @State private var jsonMetni: String = ""
    @State private var xmlMetni: String = ""
    @State private var cookieMetni: String = ""
    @State private var headerMetni: String = ""
    @State private var multipartMetni: String = ""

    @State private var proxyEtkin: Bool = false
    @State private var proxyListeMetni: String = ""
    @State private var proxyRotasyon: Bool = true

    @State private var eszamanlilik: Double = 3
    @State private var otoCerezYakalaAcik: Bool = true

    @State private var crawlAcik: Bool = false
    @State private var azamiCrawlSayfa: Double = 15
    @State private var takipURL: String = ""

    @State private var gelismisAcik: Bool = false
    @State private var taraniyor: Bool = false
    @State private var sonuclar: [SQLiFinding] = []
    @State private var durumMesaji: String = ""
    @State private var aktifGorev: Task<Void, Never>? = nil
    // Yarış durumu düzeltmesi: her yeni tarama/tarama bitişinde artar, gecikmeli gelen eski
    // ilerleme mesajlarının son durum mesajının üzerine yazmasını engeller.
    @State private var taramaSurumu: Int = 0

    // YENİ: Tüm proxy'ler ölünce tarama duraklar, bu state'ler devam için kullanılır.
    @State private var proxyGerekliGoster: Bool = false
    @State private var kalanNoktalar: [SQLiEnjeksiyonNoktasi] = []
    @State private var yeniProxyMetni: String = ""

    @AppStorage("accentHex") private var accentHex = Theme.defaultHex

    private let motor = DarkSQLiEngine()

    var body: some View {
        let accent = Color(hex: accentHex)
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {

                Text("Sadece izinli hedefler ve kendi test ortamların için kullan.")
                    .font(.caption)
                    .foregroundColor(.orange)

                ATCard(title: "Hedef", accent: accent) {
                    VStack(alignment: .leading, spacing: 8) {
                        TextField("Hedef URL (örn: https://site.com/urun?id=1)", text: $hedefURL)
                            .textFieldStyle(.roundedBorder)
                            .autocapitalization(.none)
                            .disableAutocorrection(true)
                            .keyboardType(.URL)

                        Picker("Yöntem", selection: $yontem) {
                            ForEach(["GET", "POST", "PUT", "DELETE"], id: \.self) { Text($0) }
                        }
                        .pickerStyle(.segmented)

                        Picker("Şiddet", selection: $siddet) {
                            ForEach(SQLiSiddet.allCases) { s in Text(s.rawValue).tag(s) }
                        }
                        .pickerStyle(.segmented)

                        Text(siddetAciklamasi)
                            .font(.caption2)
                            .foregroundColor(.gray)
                    }
                }

                ATCard(title: "Site Tarama (Crawl)", accent: accent) {
                    VStack(alignment: .leading, spacing: 8) {
                        Toggle("Aynı sitedeki linkleri ve formları tara, parametreli sayfaları da test et", isOn: $crawlAcik)
                            .font(.caption)
                        if crawlAcik {
                            Text("Azami sayfa: \(Int(azamiCrawlSayfa))")
                                .font(.caption2).foregroundColor(.gray)
                            Slider(value: $azamiCrawlSayfa, in: 5...50, step: 5)
                        }
                    }
                }

                ATCard(title: "İkinci Dereceden (Second-Order) İzleme", accent: accent) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Opsiyonel: payload başka bir sayfada görünüyor mu kontrol edilsin (örn. profil kaydettikten sonra profil görüntüleme sayfası)")
                            .font(.caption2).foregroundColor(.gray)
                        TextField("Takip URL (opsiyonel)", text: $takipURL)
                            .textFieldStyle(.roundedBorder)
                            .autocapitalization(.none)
                            .disableAutocorrection(true)
                            .keyboardType(.URL)
                    }
                }

                ATCard(title: "Proxy (opsiyonel)", accent: accent) {
                    VStack(alignment: .leading, spacing: 8) {
                        Toggle("Proxy kullan (gerçek IP sızdırmaz)", isOn: $proxyEtkin)
                            .font(.caption)

                        if proxyEtkin {
                            Text("Proxy listesi (her satır: host:port veya host:port:kullanici:parola veya http(s)://[kullanici:parola@]host:port)")
                                .font(.caption2)
                                .foregroundColor(.gray)

                            TextEditor(text: $proxyListeMetni)
                                .frame(height: 90)
                                .font(.system(.footnote, design: .monospaced))
                                .autocapitalization(.none)
                                .disableAutocorrection(true)
                                .padding(4)
                                .background(Color.gray.opacity(0.1))
                                .cornerRadius(6)

                            Toggle("Her istekte rastgele proxy seç (rotasyon)", isOn: $proxyRotasyon)
                                .font(.caption2)

                            let ayrisan = SQLiProxyAyristirici.listedenAyristir(proxyListeMetni)
                            Text("\(ayrisan.count) proxy ayrıştırıldı.")
                                .font(.caption2)
                                .foregroundColor(ayrisan.isEmpty ? .red : .green)

                            Text("Bir proxy tarama sırasında ölürse otomatik olarak listedeki başka bir proxy'ye geçilir. Tüm proxy'ler ölürse tarama duraklatılır ve burada yeni bir liste istenir.")
                                .font(.caption2)
                                .foregroundColor(.gray)
                        }
                    }
                }

                ATCard(title: "Performans", accent: accent) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Eşzamanlı nokta sayısı: \(Int(eszamanlilik))")
                            .font(.caption2)
                            .foregroundColor(.gray)
                        Slider(value: $eszamanlilik, in: 1...6, step: 1)

                        Toggle("Oturum çerezlerini otomatik yakala", isOn: $otoCerezYakalaAcik)
                            .font(.caption)
                    }
                }

                DisclosureGroup(isExpanded: $gelismisAcik) {
                    VStack(alignment: .leading, spacing: 12) {
                        gelismisAlan(baslik: "POST Form (anahtar=deger, satır satır)", metin: $postMetni)
                        gelismisAlan(baslik: "Cookie (anahtar=deger, satır satır)", metin: $cookieMetni)
                        gelismisAlan(baslik: "HTTP Header (anahtar=deger, satır satır)", metin: $headerMetni)
                        gelismisAlan(baslik: "Multipart Form (anahtar=deger, satır satır)", metin: $multipartMetni)
                        gelismisAlan(baslik: "JSON Gövdesi (tam JSON)", metin: $jsonMetni)
                        gelismisAlan(baslik: "XML Gövdesi (tam XML)", metin: $xmlMetni)

                        VStack(alignment: .leading, spacing: 4) {
                            Text("İstekler arası gecikme: \(Int(gecikmeMs)) ms")
                                .font(.caption2).foregroundColor(.gray)
                            Slider(value: $gecikmeMs, in: 0...2000, step: 50)
                        }
                    }
                    .padding(.top, 6)
                } label: {
                    Text("Gelişmiş (POST / JSON / XML / Cookie / Header / Multipart)")
                        .font(.subheadline.bold())
                        .foregroundColor(accent)
                }
                .padding(12)
                .background(Color.gray.opacity(0.08))
                .cornerRadius(12)

                HStack(spacing: 10) {
                    Button(action: { baslatButonu() }) {
                        HStack {
                            if taraniyor { ProgressView() }
                            Text(taraniyor ? "Taranıyor..." : "Taramayı Başlat").bold()
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(taraniyor || hedefURL.isEmpty || (proxyEtkin && SQLiProxyAyristirici.listedenAyristir(proxyListeMetni).isEmpty))

                    if taraniyor {
                        Button(role: .destructive) {
                            aktifGorev?.cancel()
                        } label: {
                            Image(systemName: "stop.fill")
                        }
                        .buttonStyle(.bordered)
                    }
                }

                if !durumMesaji.isEmpty {
                    Text(durumMesaji).font(.footnote).foregroundColor(.secondary)
                }

                // YENİ: Tüm proxy'ler ölünce gösterilen "devam et" kartı.
                if proxyGerekliGoster {
                    ATCard(title: "⚠️ Proxy Gerekli", accent: .red) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Tüm proxyler yanıt vermemeye başladı. \(kalanNoktalar.count) nokta henüz test edilmedi. Devam etmek için yeni bir proxy listesi gir.")
                                .font(.caption)

                            TextEditor(text: $yeniProxyMetni)
                                .frame(height: 90)
                                .font(.system(.footnote, design: .monospaced))
                                .autocapitalization(.none)
                                .disableAutocorrection(true)
                                .padding(4)
                                .background(Color.gray.opacity(0.1))
                                .cornerRadius(6)

                            let yeniAyrisan = SQLiProxyAyristirici.listedenAyristir(yeniProxyMetni)
                            Text("\(yeniAyrisan.count) proxy ayrıştırıldı.")
                                .font(.caption2)
                                .foregroundColor(yeniAyrisan.isEmpty ? .red : .green)

                            Button(action: { proxyIleDevamEt() }) {
                                HStack {
                                    if taraniyor { ProgressView() }
                                    Text(taraniyor ? "Devam ediliyor..." : "Taramaya Devam Et").bold()
                                }
                                .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)
                            .disabled(taraniyor || yeniAyrisan.isEmpty)
                        }
                    }
                }

                if !sonuclar.isEmpty {
                    HStack {
                        Text("Bulgular (\(sonuclar.count))").font(.headline).foregroundColor(accent)
                        Spacer()
                        Menu {
                            Button("JSON kopyala") { UIPasteboard.general.string = jsonDisaAktar(); Haptics.light() }
                            Button("CSV kopyala") { UIPasteboard.general.string = csvDisaAktar(); Haptics.light() }
                            Button("Markdown kopyala") { UIPasteboard.general.string = markdownDisaAktar(); Haptics.light() }
                        } label: {
                            Label("Dışa Aktar", systemImage: "square.and.arrow.up")
                                .font(.caption)
                        }
                    }

                    ForEach(sonuclarRiskSirali) { bulgu in
                        ATCard(title: "\(bulgu.parametre) · \(bulgu.konum)", accent: renkRisk(bulgu.risk)) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(bulgu.tip).font(.subheadline.bold())
                                Text(bulgu.detay).font(.caption).foregroundColor(.secondary)
                                if let dbms = bulgu.dbms {
                                    Text("DBMS: \(dbms)").font(.caption2).foregroundColor(.gray)
                                }
                                Text("Payload: \(bulgu.payload)")
                                    .font(.system(.caption2, design: .monospaced))
                                    .foregroundColor(.gray)
                                Text("Risk: \(bulgu.risk)")
                                    .font(.caption2.bold())
                                    .foregroundColor(renkRisk(bulgu.risk))

                                if bulgu.nokta != nil {
                                    Button("Yeniden test et") { yenidenTestEt(bulgu) }
                                        .font(.caption2)
                                        .buttonStyle(.bordered)
                                        .padding(.top, 2)
                                }
                            }
                        }
                    }
                }
            }
            .padding(12)
        }
        .navigationTitle("SQLi Test")
    }

    private var sonuclarRiskSirali: [SQLiFinding] {
        let siralama: [String: Int] = ["Yüksek": 0, "Orta": 1, "Düşük": 2, "Bilgi": 3]
        return sonuclar.sorted { (siralama[$0.risk] ?? 9) < (siralama[$1.risk] ?? 9) }
    }

    private var siddetAciklamasi: String {
        switch siddet {
        case .hafif: return "Sadece Error-based, Time-based, Boolean-based testler."
        case .orta: return "Hafif + UNION-based (ORDER BY ile doğrulanmış) test."
        case .agresif: return "Orta + Stacked Queries + DBMS Fingerprinting + NoSQL."
        }
    }

    private func gelismisAlan(baslik: String, metin: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(baslik).font(.caption2).foregroundColor(.gray)
            TextEditor(text: metin)
                .frame(height: 60)
                .font(.system(.footnote, design: .monospaced))
                .autocapitalization(.none)
                .disableAutocorrection(true)
                .padding(4)
                .background(Color.gray.opacity(0.1))
                .cornerRadius(6)
        }
    }

    private func renkRisk(_ risk: String) -> Color {
        switch risk {
        case "Yüksek": return .red
        case "Orta": return .orange
        case "Bilgi": return .blue
        default: return .yellow
        }
    }

    private func satirlariSozlugeCevir(_ metin: String) -> [String: String] {
        var sozluk: [String: String] = [:]
        for satir in metin.split(separator: "\n") {
            let parcalar = satir.split(separator: "=", maxSplits: 1).map(String.init)
            guard parcalar.count == 2 else { continue }
            sozluk[parcalar[0].trimmingCharacters(in: .whitespaces)] = parcalar[1].trimmingCharacters(in: .whitespaces)
        }
        return sozluk
    }

    private func gecerliYapilandirma() -> SQLiHedefYapilandirma {
        let proxyGirisleri = SQLiProxyAyristirici.listedenAyristir(proxyListeMetni)
        let proxyYapilandirma = SQLiProxyYapilandirma(etkin: proxyEtkin, girisler: proxyGirisleri, rotasyonModu: proxyRotasyon)

        return SQLiHedefYapilandirma(
            urlMetni: hedefURL,
            yontem: yontem,
            postAlanlari: satirlariSozlugeCevir(postMetni),
            jsonGovdesi: jsonMetni,
            xmlGovdesi: xmlMetni,
            cookieler: satirlariSozlugeCevir(cookieMetni),
            ekBasliklar: satirlariSozlugeCevir(headerMetni),
            multipartAlanlari: satirlariSozlugeCevir(multipartMetni),
            siddet: siddet,
            istekArasiGecikmeMs: UInt64(gecikmeMs),
            proxy: proxyYapilandirma,
            noktaEszamanlilik: Int(eszamanlilik),
            otoCerezYakala: otoCerezYakalaAcik,
            crawlEtkin: crawlAcik,
            azamiCrawlSayfa: Int(azamiCrawlSayfa),
            takipURL: takipURL
        )
    }

    private func baslatButonu() {
        proxyGerekliGoster = false
        kalanNoktalar = []
        yeniProxyMetni = ""
        aktifGorev = Task { await taramayiBaslat() }
    }

    private func taramayiBaslat() async {
        sonuclar = []
        taraniyor = true
        durumMesaji = "Hedef analiz ediliyor..."
        taramaSurumu += 1
        let buTaramaSurumu = taramaSurumu
        defer { taraniyor = false }

        let yapilandirma = gecerliYapilandirma()

        let sonuc = await motor.taramayiBaslat(yapilandirma: yapilandirma) { mesaj in
            Task { @MainActor in
                guard self.taramaSurumu == buTaramaSurumu else { return } // eski/gecikmeli mesaj, yoksay
                self.durumMesaji = mesaj
            }
        }

        await MainActor.run {
            taramaSurumu += 1 // bundan sonra gelecek gecikmeli ilerleme mesajlarını geçersiz kıl
            isleTaramaSonucu(sonuc)
        }
    }

    /// YENİ: Tüm proxy'ler ölünce kullanıcının girdiği yeni listeyle kaldığı yerden devam eder.
    private func proxyIleDevamEt() {
        aktifGorev = Task {
            taraniyor = true
            taramaSurumu += 1
            let buTaramaSurumu = taramaSurumu
            defer { taraniyor = false }

            let yapilandirma = gecerliYapilandirma()
            let suAnkiBulgular = sonuclar
            let suAnkiKalan = kalanNoktalar
            let yeniListe = yeniProxyMetni

            let sonuc = await motor.taramayaDevamEt(
                yeniProxyListesi: yeniListe,
                kalanNoktalar: suAnkiKalan,
                mevcutBulgular: suAnkiBulgular,
                yapilandirma: yapilandirma
            ) { mesaj in
                Task { @MainActor in
                    guard self.taramaSurumu == buTaramaSurumu else { return }
                    self.durumMesaji = mesaj
                }
            }

            await MainActor.run {
                taramaSurumu += 1
                isleTaramaSonucu(sonuc)
            }
        }
    }

    @MainActor
    private func isleTaramaSonucu(_ sonuc: SQLiTaramaSonucu) {
        switch sonuc {
        case .tamamlandi(let bulgular):
            sonuclar = bulgular
            proxyGerekliGoster = false
            kalanNoktalar = []
            yeniProxyMetni = ""
            if bulgular.isEmpty && durumMesaji.hasPrefix("veri yok") {
                // motor zaten açıklayıcı mesaj bıraktı (ör. proxy başarısız), değiştirme
            } else {
                durumMesaji = bulgular.isEmpty
                    ? "veri yok (test edilecek nokta bulunamadı ya da zafiyet tespit edilmedi)"
                    : "Tarama tamamlandı: \(bulgular.count) bulgu."
            }
        case .proxyGerekli(let suAnaKadarkiBulgular, let kalan):
            sonuclar = suAnaKadarkiBulgular
            kalanNoktalar = kalan
            proxyGerekliGoster = true
            durumMesaji = "⚠️ Tüm proxyler öldü. \(suAnaKadarkiBulgular.count) bulgu ile duraklatıldı, \(kalan.count) nokta kaldı. Yeni proxy listesi gir."
        }
    }

    private func yenidenTestEt(_ bulgu: SQLiFinding) {
        guard let nokta = bulgu.nokta else { return }
        Task {
            let yapilandirma = gecerliYapilandirma()
            let yeniBulgu = await motor.tekNoktayiTestEt(nokta: nokta, urlMetni: hedefURL, yapilandirma: yapilandirma)
            await MainActor.run {
                guard let idx = sonuclar.firstIndex(where: { $0.id == bulgu.id }) else { return }
                if let yeniBulgu {
                    sonuclar[idx] = yeniBulgu
                } else {
                    durumMesaji = "veri yok (\(nokta.ad) yeniden testte doğrulanamadı)"
                }
            }
        }
    }

    private func jsonDisaAktar() -> String {
        let liste = sonuclar.map { b in
            """
            {"parametre":"\(b.parametre)","konum":"\(b.konum)","tip":"\(b.tip)","detay":"\(b.detay.replacingOccurrences(of: "\"", with: "'"))","risk":"\(b.risk)","dbms":"\(b.dbms ?? "")","payload":"\(b.payload.replacingOccurrences(of: "\"", with: "'"))"}
            """
        }
        return "[\n" + liste.joined(separator: ",\n") + "\n]"
    }

    private func csvDisaAktar() -> String {
        var satirlar = ["parametre,konum,tip,detay,risk,dbms,payload"]
        for b in sonuclar {
            let detay = b.detay.replacingOccurrences(of: ",", with: ";")
            let payload = b.payload.replacingOccurrences(of: ",", with: ";")
            satirlar.append("\(b.parametre),\(b.konum),\(b.tip),\(detay),\(b.risk),\(b.dbms ?? ""),\(payload)")
        }
        return satirlar.joined(separator: "\n")
    }

    private func markdownDisaAktar() -> String {
        var satirlar = ["# DarkTools SQLi Raporu", "", "Hedef: \(hedefURL)", "Bulgu sayısı: \(sonuclar.count)", ""]
        for b in sonuclarRiskSirali {
            satirlar.append("## \(b.parametre) · \(b.konum)")
            satirlar.append("- Tip: \(b.tip)")
            satirlar.append("- Risk: \(b.risk)")
            if let dbms = b.dbms { satirlar.append("- DBMS: \(dbms)") }
            satirlar.append("- Detay: \(b.detay)")
            satirlar.append("- Payload: `\(b.payload)`")
            satirlar.append("")
        }
        return satirlar.joined(separator: "\n")
    }
}
