// Sources/BruteView.swift
import SwiftUI
import UniformTypeIdentifiers

struct BruteView: View {
    @AppStorage("accentHex") private var accentHex = Theme.defaultHex
    @StateObject private var motor = BruteMotor()
    @StateObject private var izleyici = BruteIzleyici()

    @State private var protokol: BruteProtokol = .ssh
    @State private var hedefMetin = ""
    @State private var portMetin = "22"
    @State private var kullaniciMetin = ""
    @State private var sifreMetin = ""
    @State private var proxyKullan = false
    @State private var proxyMetin = ""
    @State private var ilkBasarilidaDur = true
    @State private var hiz = 3

    @State private var kullaniciDosyaSecici = false
    @State private var sifreDosyaSecici = false
    @State private var disaAktarPaylas = false
    @State private var disaAktarilanURL: URL? = nil

    // Form alanları
    @State private var formKullaniciAlani = "username"
    @State private var formSifreAlani = "password"
    @State private var formHataIfadesi = ""
    @State private var formBasariIfadesi = ""
    @State private var formEkAlanlarMetin = ""
    @State private var formCSRFAcik = false
    @State private var formCSRFIpucu = "csrf"
    @State private var formCaptchaIfadesi = ""
    @State private var formKilitIfadesi = ""
    @State private var formIkiFaktorIfadesi = ""
    @State private var formYogunlukIfadesi = ""
    @State private var formYonlendirmeBasarili = false
    @State private var formBasariCerezi = ""

    @State private var akilliSiralamaAcik = true
    @State private var akilliMutasyonAcik = false
    @State private var coArkaPlanDurum: String? = nil
    @State private var durdurTumHedefler = false
    @State private var logFiltre: BruteSonucTuru? = nil
    @State private var gecmisGoster = false
    @State private var sonOturumYukleDugmesiGoster = false

    @State private var denetimGunluguGoster = false
    @State private var tamSifirlaOnayiGoster = false
    @State private var tamSifirlandiMesajiGoster = false

    @State private var bannerSonucu: BruteBanner? = nil
    @State private var bannerYukleniyor = false

    // Çoklu hedefte tüm bulunanları biriktir
    @State private var tumBulunanlar: [String] = []

    private var accent: Color { Color(hex: accentHex) }

    // Hedef listesi: hedefMetin değiştiğinde yeniden hesaplanacak şekilde cache'liyoruz
    @State private var hedeflerCache: ([String], Bool) = ([], false)

    private var hedefler: [String] { hedeflerCache.0 }
    private var hedeflerKirpildiMi: Bool { hedeflerCache.1 }

    private var kullanicilar: [String] {
        kullaniciMetin.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }
    private var sifreler: [String] {
        sifreMetin.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }
    private var proxyListesi: [String] {
        proxyMetin.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    private var ilkHedefUyarisi: String? {
        guard let ilk = hedefler.first else { return nil }
        return BruteDogrulama.hedefUyarisi(ilk, protokol: protokol)
    }

    private var onKontrolSonuclari: [BruteOnKontrolSonucu] {
        BruteAyarDogrulayici.kontrolEt(
            hedefler: hedefler, protokol: protokol, portMetni: portMetin,
            kullanicilar: kullanicilar, sifreler: sifreler,
            proxyListesi: proxyListesi, proxyKullan: proxyKullan)
    }
    private var onKontrolHatalari: [String] {
        onKontrolSonuclari.compactMap { if case .hata(let m) = $0 { return m }; return nil }
    }
    private var onKontrolUyarilari: [String] {
        onKontrolSonuclari.compactMap { if case .uyari(let m) = $0 { return m }; return nil }
    }

    private var mevcutFormAyarlari: BruteFormAyarlar {
        var a = BruteFormAyarlar()
        let ku = formKullaniciAlani.trimmingCharacters(in: .whitespaces)
        let sf = formSifreAlani.trimmingCharacters(in: .whitespaces)
        a.kullaniciAlani = ku.isEmpty ? "username" : ku
        a.sifreAlani = sf.isEmpty ? "password" : sf
        a.hataIfadesi = formHataIfadesi.trimmingCharacters(in: .whitespaces)
        a.basariIfadesi = formBasariIfadesi.trimmingCharacters(in: .whitespaces)
        a.ekAlanlar = BruteDosyaOkuyucu.anahtarDegerSozlugu(formEkAlanlarMetin)
        a.otomatikCSRF = formCSRFAcik
        a.csrfIpucu = formCSRFIpucu.trimmingCharacters(in: .whitespaces).isEmpty ? "csrf" : formCSRFIpucu.trimmingCharacters(in: .whitespaces)
        a.captchaIfadesi = formCaptchaIfadesi.trimmingCharacters(in: .whitespaces)
        a.kilitIfadesi = formKilitIfadesi.trimmingCharacters(in: .whitespaces)
        a.ikiFaktorIfadesi = formIkiFaktorIfadesi.trimmingCharacters(in: .whitespaces)
        a.yogunlukIfadesi = formYogunlukIfadesi.trimmingCharacters(in: .whitespaces)
        a.yonlendirmeBasarili = formYonlendirmeBasarili
        a.basariCereziAdi = formBasariCerezi.trimmingCharacters(in: .whitespaces)
        return a
    }

    private var baslatilabilir: Bool {
        !hedefler.isEmpty
        && BruteDogrulama.gecerliPort(portMetin)
        && !kullanicilar.isEmpty
        && !sifreler.isEmpty
        && !motor.calisiyor
        && onKontrolHatalari.isEmpty
    }

    private var hedefAlaniBasligi: String {
        (protokol == .httpBasic || protokol == .httpForm)
        ? "Hedef(ler) — bir satıra bir URL (örn. http://10.10.10.10/login), çoklu desteklenir"
        : "Hedef(ler) — bir satıra bir IP, çoklu desteklenir"
    }

    private var filtrelenmisLoglar: [BruteLogSatiri] {
        guard let f = logFiltre else { return motor.loglar }
        return motor.loglar.filter { $0.tur == f }
    }

    private var gosterilecektBulunanlar: [String] {
        tumBulunanlar.isEmpty ? motor.bulunanlar : tumBulunanlar
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Picker("Protokol", selection: $protokol) {
                    ForEach(BruteProtokol.allCases) { p in Text(p.rawValue).tag(p) }
                }
                .pickerStyle(.segmented)
                .onChange(of: protokol) { _, yeni in
                    portMetin = "\(yeni.varsayilanPort)"
                    bannerSonucu = nil
                }
                .disabled(motor.calisiyor)

                hizliBaslatPaneli.disabled(motor.calisiyor)
                sonOturumPaneli.disabled(motor.calisiyor)

                alanBasligi(hedefAlaniBasligi)
                TextEditor(text: $hedefMetin)
                    .frame(height: 50)
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.gray.opacity(0.3)))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .disabled(motor.calisiyor)
                    .onChange(of: hedefMetin) { _, _ in hesaplaHedefler() }

                HStack(spacing: 8) {
                    Text("Port").font(.caption2).foregroundColor(.gray)
                    TextField("Port", text: $portMetin)
                        .textFieldStyle(.roundedBorder)
                        .keyboardType(.numberPad)
                        .frame(width: 70)
                        .disabled(motor.calisiyor)
                    if hedefler.count > 1 {
                        Text("\(hedefler.count) hedef sırayla taranacak").font(.caption2).foregroundColor(.gray)
                    }
                    Spacer()
                    Button {
                        guard let ilk = hedefler.first, let port = Int(portMetin) else { return }
                        let yakalananProtokol = protokol
                        bannerYukleniyor = true
                        bannerSonucu = nil
                        Task {
                            let r = await BruteBannerAlici.al(hedefIP: ilk, port: port, protokol: yakalananProtokol)
                            // protokol bu arada değişmediyse uygula
                            if self.protokol == yakalananProtokol {
                                bannerSonucu = r
                            }
                            bannerYukleniyor = false
                        }
                    } label: {
                        if bannerYukleniyor { ProgressView().controlSize(.mini) }
                        else { Label("Banner al", systemImage: "info.circle").font(.caption2) }
                    }
                    .buttonStyle(.bordered)
                    .disabled(motor.calisiyor || hedefler.isEmpty || !BruteDogrulama.gecerliPort(portMetin))
                }
                if let b = bannerSonucu {
                    Text("Banner: \(b.banner)")
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundColor(.blue)
                        .padding(6)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.blue.opacity(0.08))
                        .cornerRadius(6)
                }
                if let u = ilkHedefUyarisi {
                    Text("İlk hedef: \(u)").font(.caption2).foregroundColor(.orange)
                }
                if !BruteDogrulama.gecerliPort(portMetin) {
                    Text("Port 1-65535 arası olmalı").font(.caption2).foregroundColor(.red)
                }

                if protokol == .httpForm { formAyarPaneli.disabled(motor.calisiyor) }

                HStack {
                    alanBasligi("Kullanıcı adları (bir satıra bir tane)")
                    Spacer()
                    Button { kullaniciDosyaSecici = true } label: {
                        Label("Dosyadan yükle", systemImage: "doc.badge.plus").font(.caption2)
                    }
                    .disabled(motor.calisiyor)
                }
                TextEditor(text: $kullaniciMetin)
                    .frame(height: 70)
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.gray.opacity(0.3)))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .fileImporter(isPresented: $kullaniciDosyaSecici, allowedContentTypes: [.text, .plainText]) { sonuc in
                        if case .success(let url) = sonuc {
                            kullaniciMetin = BruteDosyaOkuyucu.satirlariOku(url: url).joined(separator: "\n")
                        }
                    }
                    .disabled(motor.calisiyor)

                HStack {
                    alanBasligi("Şifreler (bir satıra bir tane)")
                    Spacer()
                    Button { sifreDosyaSecici = true } label: {
                        Label("Dosyadan yükle", systemImage: "doc.badge.plus").font(.caption2)
                    }
                    .disabled(motor.calisiyor)
                }
                TextEditor(text: $sifreMetin)
                    .frame(height: 90)
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.gray.opacity(0.3)))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .fileImporter(isPresented: $sifreDosyaSecici, allowedContentTypes: [.text, .plainText]) { sonuc in
                        if case .success(let url) = sonuc {
                            let s = BruteDosyaOkuyucu.satirlariOku(url: url)
                            if BruteDosyaOkuyucu.birlesikListeMi(s) {
                                let c = BruteDosyaOkuyucu.eslesmisCiftleriAyristir(s)
                                kullaniciMetin = Array(Set(c.map { $0.0 })).joined(separator: "\n")
                                sifreMetin = Array(Set(c.map { $0.1 })).joined(separator: "\n")
                            } else {
                                sifreMetin = s.joined(separator: "\n")
                            }
                        }
                    }
                    .disabled(motor.calisiyor)

                Toggle("Akıllı sıralama (zayıf kombinasyonları önce dene)", isOn: $akilliSiralamaAcik)
                    .disabled(motor.calisiyor)
                Toggle("Akıllı şifre mutasyonu (harf, yıl, leet varyasyonları üret)", isOn: $akilliMutasyonAcik)
                    .disabled(motor.calisiyor)
                if akilliMutasyonAcik && !sifreler.isEmpty {
                    Text("~\(min(sifreler.count * 15, 3000)) kombinasyona kadar üretilecek")
                        .font(.caption2).foregroundColor(.gray)
                }

                Toggle("Proxy kullan (FTP/MySQL: SOCKS5 · HTTP/HTTPS: HTTP proxy)", isOn: $proxyKullan)
                    .disabled(motor.calisiyor || !protokol.proxyDestekli)
                if !protokol.proxyDestekli && proxyKullan {
                    Text("\(protokol.rawValue) için proxy desteklenmiyor, yok sayılacak").font(.caption2).foregroundColor(.orange)
                }
                if proxyKullan {
                    alanBasligi("Proxy listesi (ip:port, bir satıra bir tane)")
                    TextEditor(text: $proxyMetin)
                        .frame(height: 70)
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.gray.opacity(0.3)))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .disabled(motor.calisiyor)
                }

                Toggle("İlk başarılı girişte dur", isOn: $ilkBasarilidaDur)
                    .disabled(motor.calisiyor)

                VStack(alignment: .leading, spacing: 4) {
                    alanBasligi("Hız (1 yavaş — 5 hızlı)")
                    Picker("Hız", selection: $hiz) {
                        ForEach(1...5, id: \.self) { Text("\($0)").tag($0) }
                    }.pickerStyle(.segmented)
                }
                .disabled(motor.calisiyor)

                onKontrolPaneli
                izleyiciBanneri

                HStack {
                    if motor.calisiyor {
                        if motor.duraklatildi {
                            Button("Devam Et") { motor.devamEt() }
                                .buttonStyle(.borderedProminent).tint(.green)
                        } else {
                            Button("Duraklat") { motor.duraklat() }
                                .buttonStyle(.bordered)
                        }
                        Button("Durdur") {
                            durdurTumHedefler = true
                            motor.durdur()
                            izleyici.izlemeyiDurdur()
                        }
                        .buttonStyle(.borderedProminent).tint(.red)
                    } else {
                        Button("Başlat") { baslatTikla(kullanicilar: kullanicilar, sifreler: sifreler) }
                            .buttonStyle(.borderedProminent)
                            .disabled(!baslatilabilir)

                        if motor.denenen > 0 && motor.denenen < motor.toplam && hedefler.count == 1 {
                            Button("Kaldığı yerden devam et") {
                                let kalan = motor.kalanKombinasyonlar(kullanicilar: kullanicilar, sifreler: sifreler)
                                baslatTikla(kullanicilar: kalan.kullanicilar, sifreler: kalan.sifreler)
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                    Spacer()
                    Text(coArkaPlanDurum ?? motor.durum).font(.caption).foregroundColor(.gray)
                }

                if motor.toplam > 0 {
                    ProgressView(value: Double(motor.denenen), total: Double(motor.toplam))
                    HStack {
                        Text("\(motor.denenen)/\(motor.toplam) denendi")
                            .font(.caption2).foregroundColor(.gray)
                        Spacer()
                        if izleyici.saniyedeDeneme > 0 {
                            Text(String(format: "%.1f istek/sn · kalan: %@",
                                        izleyici.saniyedeDeneme,
                                        izleyici.kalanSureTahmini(denenen: motor.denenen, toplam: motor.toplam)))
                                .font(.caption2).foregroundColor(.gray)
                        }
                    }
                    if !motor.calisiyor { supheliKullanicilarPaneli }
                }

                if !gosterilecektBulunanlar.isEmpty {
                    ATCard(title: "Bulunan hesaplar (\(gosterilecektBulunanlar.count))", accent: .green) {
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(gosterilecektBulunanlar, id: \.self) { b in
                                ATRow(key: "", value: b)
                            }
                            disaAktarmaButonlari
                        }
                    }
                }

                gecmisPaneli
                guvenlikPaneli

                VStack(alignment: .leading, spacing: 4) {
                    Picker("Filtre", selection: $logFiltre) {
                        Text("Tümü").tag(BruteSonucTuru?.none)
                        Text("Başarılı").tag(BruteSonucTuru?.some(.basarili))
                        Text("Hatalı").tag(BruteSonucTuru?.some(.hatali))
                        Text("Hata").tag(BruteSonucTuru?.some(.hata))
                    }.pickerStyle(.segmented)

                    ATCard(title: "Canlı log", accent: accent) {
                        LazyVStack(alignment: .leading, spacing: 3) {
                            ForEach(filtrelenmisLoglar.reversed()) { satir in
                                Text("\(satir.kullanici):\(satir.sifre) → \(satir.detay)")
                                    .font(.system(.caption2, design: .monospaced))
                                    .foregroundColor(renk(satir.tur))
                            }
                        }
                    }
                }
            }
            .padding(10)
        }
        .onAppear {
            sonOturumYukleDugmesiGoster = BruteOturum.yukle() != nil
            hesaplaHedefler()
        }
        .onDisappear {
            izleyici.izlemeyiDurdur()
        }
    }

    private func hesaplaHedefler() {
        let (temiz, kirpildi) = BruteDogrulama.guvenliTemizle(BruteDogrulama.hedefListesiAyristir(hedefMetin))
        if temiz != hedeflerCache.0 || kirpildi != hedeflerCache.1 {
            hedeflerCache = (temiz, kirpildi)
        }
    }

    private func baslatTikla(kullanicilar: [String], sifreler: [String]) {
        guard !motor.calisiyor else { return }
        let hedefListesi = hedefler
        guard !hedefListesi.isEmpty else { return }
        guard !BruteAyarDogrulayici.engelleyiciHataVarMi(onKontrolSonuclari) else { return }

        let formAyarlari = protokol == .httpForm ? mevcutFormAyarlari : nil
        durdurTumHedefler = false
        tumBulunanlar = []
        Task {
            for (index, hedef) in hedefListesi.enumerated() {
                if durdurTumHedefler { break }
                coArkaPlanDurum = hedefListesi.count > 1 ? "Hedef \(index + 1)/\(hedefListesi.count): \(hedef)" : nil
                let port = Int(portMetin) ?? protokol.varsayilanPort
                izleyici.izlemeyeBasla(motor)
                await motor.baslat(
                    protokol: protokol, hedefIP: hedef, port: port,
                    kullanicilar: kullanicilar, sifreler: sifreler,
                    proxyListesi: proxyListesi, proxyKullan: proxyKullan,
                    hiz: hiz, ilkBasarilidaDur: ilkBasarilidaDur,
                    formAyarlar: formAyarlari, akilliSiralama: akilliSiralamaAcik,
                    akilliMutasyon: akilliMutasyonAcik)
                izleyici.izlemeyiDurdur()
                // Bulunanları birik (tekrarsız)
                for b in motor.bulunanlar where !tumBulunanlar.contains(b) {
                    tumBulunanlar.append(b)
                }
                BruteGecmis.kaydet(BruteGecmisKaydi(
                    hedef: hedef, protokolHam: protokol.rawValue, tarih: Stamp.now(),
                    bulunanlar: motor.bulunanlar, denenen: motor.denenen, toplam: motor.toplam))
            }
            // güvenlik: kuyruk bittiğinde izleyici kesinlikle durdurulsun
            izleyici.izlemeyiDurdur()
            coArkaPlanDurum = nil
        }
    }

    private func alanBasligi(_ s: String) -> some View {
        Text(s).font(.caption2).foregroundColor(.gray)
    }
    private func renk(_ t: BruteSonucTuru) -> Color {
        switch t {
        case .basarili: return .green
        case .hatali: return .gray
        case .hata, .zamanAsimi: return .red
        }
    }

    private var hizliBaslatPaneli: some View {
        VStack(alignment: .leading, spacing: 4) {
            alanBasligi("Hızlı Başlat")
            HStack(spacing: 8) {
                Button {
                    kullaniciMetin = BruteWordlist.yayginKullanicilar.joined(separator: "\n")
                    sifreMetin = BruteWordlist.yayginSifreler.joined(separator: "\n")
                } label: {
                    Label("Mini wordlist doldur", systemImage: "list.bullet.rectangle").font(.caption)
                }.buttonStyle(.bordered)
                Button {
                    let c = BruteWordlist.protokoleOzelCiftler(protokol)
                    kullaniciMetin = c.map { $0.0 }.joined(separator: "\n")
                    sifreMetin = c.map { $0.1 }.joined(separator: "\n")
                } label: {
                    Label("Klasik varsayılanlar", systemImage: "bolt.fill").font(.caption)
                }.buttonStyle(.bordered)
            }
        }
    }

    @ViewBuilder
    private var sonOturumPaneli: some View {
        if sonOturumYukleDugmesiGoster, let s = BruteOturum.yukle() {
            Button {
                hedefMetin = s.hedefIP
                portMetin = s.port
                hiz = s.hiz
                proxyKullan = s.proxyKullan
                if let p = BruteProtokol.allCases.first(where: { $0.rawValue == s.protokolHam }) {
                    protokol = p
                }
                hesaplaHedefler()
            } label: {
                Label("Son ayarları yükle (\(s.hedefIP))", systemImage: "clock.arrow.circlepath").font(.caption)
            }.buttonStyle(.bordered)
        }
    }

    private var formAyarPaneli: some View {
        VStack(alignment: .leading, spacing: 6) {
            alanBasligi("Form alanı adları")
            HStack(spacing: 8) {
                TextField("kullanıcı alanı", text: $formKullaniciAlani)
                    .textFieldStyle(.roundedBorder)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                TextField("şifre alanı", text: $formSifreAlani)
                    .textFieldStyle(.roundedBorder)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }

            alanBasligi("Hata ifadesi (yanıtta geçerse = yanlış)")
            TextField("örn. Invalid username or password", text: $formHataIfadesi)
                .textFieldStyle(.roundedBorder)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            alanBasligi("Başarı ifadesi (hata ifadesi boşsa)")
            TextField("örn. Welcome", text: $formBasariIfadesi)
                .textFieldStyle(.roundedBorder)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()

            Toggle("CSRF token'ı otomatik yakala (heuristik)", isOn: $formCSRFAcik)
            if formCSRFAcik {
                TextField("Token alan adı ipucu (örn. csrf, _token)", text: $formCSRFIpucu)
                    .textFieldStyle(.roundedBorder)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }

            // GÜÇLENDİRME: Yanıt analiz ifadeleri
            Group {
                alanBasligi("CAPTCHA ifadesi (varsa sonuç belirlenemez)")
                TextField("örn. recaptcha, human verification", text: $formCaptchaIfadesi)
                    .textFieldStyle(.roundedBorder)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                alanBasligi("Kilit ifadesi (varsa sonuç belirlenemez)")
                TextField("örn. account locked", text: $formKilitIfadesi)
                    .textFieldStyle(.roundedBorder)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                alanBasligi("2FA ifadesi (varsa = kimlik kabul edildi)")
                TextField("örn. verification code", text: $formIkiFaktorIfadesi)
                    .textFieldStyle(.roundedBorder)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                alanBasligi("Rate-limit ifadesi")
                TextField("örn. too many requests", text: $formYogunlukIfadesi)
                    .textFieldStyle(.roundedBorder)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Toggle("3xx yönlendirmesini başarı say", isOn: $formYonlendirmeBasarili)
                alanBasligi("Başarı çerezi adı (Set-Cookie'de görünürse)")
                TextField("örn. session_id", text: $formBasariCerezi)
                    .textFieldStyle(.roundedBorder)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            }

            alanBasligi("Ek gizli alanlar (anahtar=değer, satır başı)")
            TextEditor(text: $formEkAlanlarMetin)
                .frame(height: 40)
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.gray.opacity(0.3)))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
        }
        .padding(8)
        .background(Color.gray.opacity(0.08))
        .cornerRadius(8)
    }

    @ViewBuilder
    private var gecmisPaneli: some View {
        DisclosureGroup("Tarama geçmişi (\(BruteGecmis.hepsi().count))", isExpanded: $gecmisGoster) {
            let kayitlar = BruteGecmis.hepsi()
            if kayitlar.isEmpty {
                Text("Henüz tarama yok").font(.caption2).foregroundColor(.gray)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(kayitlar.prefix(10)) { k in
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(k.hedef) · \(k.protokolHam) · \(k.tarih)").font(.caption2).bold()
                            Text("\(k.denenen)/\(k.toplam) — \(k.bulunanlar.isEmpty ? "bulunan yok" : k.bulunanlar.joined(separator: ", "))")
                                .font(.caption2).foregroundColor(k.bulunanlar.isEmpty ? .gray : .green)
                        }.padding(.vertical, 2)
                    }
                    Button("Geçmişi temizle", role: .destructive) {
                        BruteGecmis.temizle()
                    }.font(.caption2)
                }
            }
        }.font(.caption)
    }

    @ViewBuilder
    private var guvenlikPaneli: some View {
        DisclosureGroup("Denetim günlüğü (\(BruteDenetimGunlugu.hepsi().count))", isExpanded: $denetimGunluguGoster) {
            let kayitlar = BruteDenetimGunlugu.hepsi()
            if kayitlar.isEmpty {
                Text("Henüz kayıt yok").font(.caption2).foregroundColor(.gray)
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(kayitlar.prefix(15)) { k in
                        Text("[\(k.baslangicZamani) → \(k.bitisZamani ?? "—")] \(k.hedef) (\(k.protokolHam)) — \(k.sonuc)")
                            .font(.system(.caption2, design: .monospaced)).foregroundColor(.gray)
                    }
                    Button("Denetim günlüğünü temizle", role: .destructive) {
                        BruteDenetimGunlugu.temizle()
                    }.font(.caption2)
                }
            }
        }.font(.caption)

        Button(role: .destructive) {
            tamSifirlaOnayiGoster = true
        } label: {
            Label("Tüm verilerimi sil (geçmiş, günlük, anahtar)", systemImage: "trash.fill").font(.caption2)
        }
        .padding(.top, 4)
        .confirmationDialog(
            "Bu işlem geri alınamaz. Tarama geçmişi, denetim günlüğü ve şifreleme anahtarı tamamen silinecek.",
            isPresented: $tamSifirlaOnayiGoster, titleVisibility: .visible
        ) {
            Button("Evet, tamamen sil", role: .destructive) {
                BruteTamSifirlama.calistir()
                sonOturumYukleDugmesiGoster = false
                tamSifirlandiMesajiGoster = true
            }
            Button("Vazgeç", role: .cancel) {}
        }
        .alert("Tüm veriler silindi", isPresented: $tamSifirlandiMesajiGoster) {
            Button("Tamam", role: .cancel) {}
        }
    }

    @ViewBuilder
    private var izleyiciBanneri: some View {
        if let u = izleyici.sonUyari {
            HStack(alignment: .top, spacing: 6) {
                Image(systemName: izleyici.engellenmeSeviyesi >= 2 ? "exclamationmark.octagon.fill" : "exclamationmark.triangle.fill")
                    .foregroundColor(izleyici.engellenmeSeviyesi >= 2 ? .red : .orange)
                Text(u).font(.caption).foregroundColor(izleyici.engellenmeSeviyesi >= 2 ? .red : .orange)
            }.padding(8).frame(maxWidth: .infinity, alignment: .leading)
                .background((izleyici.engellenmeSeviyesi >= 2 ? Color.red : Color.orange).opacity(0.12))
                .cornerRadius(8)
        }
        if let u = motor.uyari {
            Text(u).font(.caption2).foregroundColor(.orange)
        }
    }

    @ViewBuilder
    private var onKontrolPaneli: some View {
        if !onKontrolHatalari.isEmpty {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(onKontrolHatalari, id: \.self) { h in Text("⛔ \(h)").font(.caption2).foregroundColor(.red) }
            }
        }
        if !onKontrolUyarilari.isEmpty {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(onKontrolUyarilari, id: \.self) { u in Text("⚠️ \(u)").font(.caption2).foregroundColor(.orange) }
            }
        }
        if hedeflerKirpildiMi {
            Text("⚠️ Hedef listesi çok uzundu, ilk \(BruteDogrulama.maksHedefSayisi) hedefle sınırlandı.")
                .font(.caption2).foregroundColor(.orange)
        }
    }

    @ViewBuilder
    private var supheliKullanicilarPaneli: some View {
        let sup = motor.supheliKilitliKullanicilar()
        if !sup.isEmpty {
            HStack(alignment: .top, spacing: 6) {
                Image(systemName: "lock.trianglebadge.exclamationmark").foregroundColor(.orange)
                Text("Muhtemelen kilitli/hatalı: \(sup.joined(separator: ", "))")
                    .font(.caption2).foregroundColor(.orange)
            }.padding(6).frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.orange.opacity(0.1)).cornerRadius(6)
        }
    }

    private var disaAktarmaButonlari: some View {
        VStack(alignment: .leading, spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    Button {
                        let icerik = motor.bulunanlariMetneDonustur(hedef: hedefMetin, protokol: protokol)
                        if let url = motor.metniGeciciDosyayaYaz(icerik, dosyaAdi: "bulunan_hesaplar.txt") {
                            disaAktarilanURL = url; disaAktarPaylas = true
                        }
                    } label: { Label("Sonuçlar (.txt)", systemImage: "square.and.arrow.up").font(.caption) }

                    Button {
                        let icerik = motor.loguCSVDonustur()
                        if let url = motor.metniGeciciDosyayaYaz(icerik, dosyaAdi: "brute_log.csv") {
                            disaAktarilanURL = url; disaAktarPaylas = true
                        }
                    } label: { Label("Tam log (.csv)", systemImage: "tablecells").font(.caption) }

                    Button {
                        let icerik = motor.loguJSONDonustur()
                        if let url = motor.metniGeciciDosyayaYaz(icerik, dosyaAdi: "brute_log.json") {
                            disaAktarilanURL = url; disaAktarPaylas = true
                        }
                    } label: { Label("JSON", systemImage: "curlybraces").font(.caption) }

                    Button {
                        let port = Int(portMetin) ?? protokol.varsayilanPort
                        let icerik = motor.markdownRaporuOlustur(hedef: hedefMetin, protokol: protokol, port: port)
                        if let url = motor.metniGeciciDosyayaYaz(icerik, dosyaAdi: "brute_rapor.md") {
                            disaAktarilanURL = url; disaAktarPaylas = true
                        }
                    } label: { Label("Rapor (.md)", systemImage: "doc.richtext").font(.caption) }
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("Güvenli paylaşım (şifreler kısmen gizli)")
                    .font(.caption2).foregroundColor(.gray)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        Button {
                            let icerik = motor.bulunanlariMaskeliMetneDonustur(hedef: hedefMetin, protokol: protokol)
                            if let url = motor.metniGeciciDosyayaYaz(icerik, dosyaAdi: "bulunan_maskeli.txt") {
                                disaAktarilanURL = url; disaAktarPaylas = true
                            }
                        } label: { Label("Sonuçlar (maskeli)", systemImage: "eye.slash").font(.caption) }.tint(.gray)

                        Button {
                            let icerik = motor.loguCSVDonusturMaskeli()
                            if let url = motor.metniGeciciDosyayaYaz(icerik, dosyaAdi: "brute_log_maskeli.csv") {
                                disaAktarilanURL = url; disaAktarPaylas = true
                            }
                        } label: { Label("Tam log (maskeli)", systemImage: "eye.slash").font(.caption) }.tint(.gray)
                    }
                }
            }
        }
        .sheet(isPresented: $disaAktarPaylas) {
            if let url = disaAktarilanURL {
                ActivityView(items: [url])
            }
        }
    }
}
