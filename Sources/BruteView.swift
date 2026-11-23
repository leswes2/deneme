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

    @State private var formKullaniciAlani = "username"
    @State private var formSifreAlani = "password"
    @State private var formHataIfadesi = ""
    @State private var formBasariIfadesi = ""
    @State private var formEkAlanlarMetin = ""
    @State private var formCSRFAcik = false
    @State private var formCSRFIpucu = "csrf"

    @State private var akilliSiralamaAcik = true
    @State private var akilliMutasyonAcik = false   // YENİ
    @State private var coArkaPlanDurum: String? = nil
    @State private var durdurTumHedefler = false
    @State private var logFiltre: BruteSonucTuru? = nil
    @State private var gecmisGoster = false
    @State private var sonOturumYukleDugmesiGoster = false

    // YENİ — GÜVENLİK SERTLEŞTİRMESİ: denetim günlüğü paneli ve tam
    // veri silme onay penceresi için durum değişkenleri.
    @State private var denetimGunluguGoster = false
    @State private var tamSifirlaOnayiGoster = false
    @State private var tamSifirlandiMesajiGoster = false

    // YENİ: banner (sürüm) tespiti
    @State private var bannerSonucu: BruteBanner? = nil
    @State private var bannerYukleniyor = false

    private var accent: Color { Color(hex: accentHex) }

    // GÜVENLİK SERTLEŞTİRMESİ: Ayrıştırılan hedef listesi artık
    // BruteDogrulama.guvenliTemizle(...) ile geçiriliyor — bu, yapıştırılan
    // metindeki görünmez kontrol karakterlerini temizler ve hedef sayısını
    // 200 ile sınırlar (cihazı yoracak kadar büyük bir listeyle uygulamanın
    // kilitlenmesini önler). Eskiden bu adım hiç yapılmıyordu.
    private var hedefler: [String] {
        BruteDogrulama.guvenliTemizle(BruteDogrulama.hedefListesiAyristir(hedefMetin)).temiz
    }
    private var hedeflerKirpildiMi: Bool {
        BruteDogrulama.guvenliTemizle(BruteDogrulama.hedefListesiAyristir(hedefMetin)).kirpildiMi
    }
    private var kullanicilar: [String] {
        kullaniciMetin.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }
    private var sifreler: [String] {
        sifreMetin.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }
    private var proxyListesi: [String] {
        proxyMetin.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    private var hedefUyarisi: String? {
        guard let ilk = hedefler.first else { return nil }
        return BruteDogrulama.hedefUyarisi(ilk, protokol: protokol)
    }

    // YENİ: Başlamadan önce tüm ayarları kontrol eder — boş liste, geçersiz
    // port, mükerrer hedef, bozuk proxy formatı gibi hataları önceden yakalar.
    private var onKontrolSonuclari: [BruteOnKontrolSonucu] {
        BruteAyarDogrulayici.kontrolEt(
            hedefler: hedefler, protokol: protokol, portMetni: portMetin,
            kullanicilar: kullanicilar, sifreler: sifreler,
            proxyListesi: proxyListesi, proxyKullan: proxyKullan
        )
    }

    private var onKontrolHatalari: [String] {
        onKontrolSonuclari.compactMap { if case .hata(let m) = $0 { return m }; return nil }
    }
    private var onKontrolUyarilari: [String] {
        onKontrolSonuclari.compactMap { if case .uyari(let m) = $0 { return m }; return nil }
    }

    private var mevcutFormAyarlari: BruteFormAyarlar {
        var a = BruteFormAyarlar()
        a.kullaniciAlani = formKullaniciAlani.isEmpty ? "username" : formKullaniciAlani
        a.sifreAlani = formSifreAlani.isEmpty ? "password" : formSifreAlani
        a.hataIfadesi = formHataIfadesi
        a.basariIfadesi = formBasariIfadesi
        a.ekAlanlar = BruteDosyaOkuyucu.anahtarDegerSozlugu(formEkAlanlarMetin)
        a.otomatikCSRF = formCSRFAcik
        a.csrfIpucu = formCSRFIpucu.isEmpty ? "csrf" : formCSRFIpucu
        return a
    }

    private var baslatilabilir: Bool {
        !hedefler.isEmpty
        && BruteDogrulama.gecerliPort(portMetin)
        && !kullanicilar.isEmpty
        && !sifreler.isEmpty
        && !motor.calisiyor
        && onKontrolHatalari.isEmpty   // YENİ: engelleyici hata varsa başlatma
    }

    private var hedefAlaniBasligi: String {
        (protokol == .httpBasic || protokol == .httpForm)
        ? "Hedef(ler) — bir satıra bir URL (örn. http://10.10.10.10/login), çoklu hedef desteklenir"
        : "Hedef(ler) — bir satıra bir IP, çoklu hedef desteklenir"
    }

    private var filtrelenmisLoglar: [BruteLogSatiri] {
        guard let f = logFiltre else { return motor.loglar }
        return motor.loglar.filter { $0.tur == f }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Picker("Protokol", selection: $protokol) {
                    ForEach(BruteProtokol.allCases) { p in Text(p.rawValue).tag(p) }
                }
                .pickerStyle(.segmented)
                .onChange(of: protokol) { yeni in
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
                    .autocapitalization(.none)
                    .disableAutocorrection(true)
                    .disabled(motor.calisiyor)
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
                    // YENİ: pasif banner (sürüm) tespiti
                    Button {
                        guard let ilk = hedefler.first, let port = Int(portMetin) else { return }
                        bannerYukleniyor = true
                        bannerSonucu = nil
                        Task {
                            bannerSonucu = await BruteBannerAlici.al(hedefIP: ilk, port: port, protokol: protokol)
                            bannerYukleniyor = false
                        }
                    } label: {
                        if bannerYukleniyor {
                            ProgressView().controlSize(.mini)
                        } else {
                            Label("Banner al", systemImage: "info.circle").font(.caption2)
                        }
                    }
                    .buttonStyle(.bordered)
                    .disabled(motor.calisiyor || hedefler.isEmpty || !BruteDogrulama.gecerliPort(portMetin))
                }
                if let banner = bannerSonucu {
                    Text("Banner: \(banner.banner)")
                        .font(.system(.caption2, design: .monospaced))
                        .foregroundColor(.blue)
                        .padding(6)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.blue.opacity(0.08))
                        .cornerRadius(6)
                }
                if let uyari = hedefUyarisi {
                    Text(uyari).font(.caption2).foregroundColor(.orange)
                }
                if !BruteDogrulama.gecerliPort(portMetin) {
                    Text("Port 1-65535 arası bir sayı olmalı").font(.caption2).foregroundColor(.red)
                }

                if protokol == .httpForm {
                    formAyarPaneli.disabled(motor.calisiyor)
                }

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
                    .fileImporter(isPresented: $sifreDosyaSecici, allowedContentTypes: [.text, .plainText]) { sonuc in
                        if case .success(let url) = sonuc {
                            let satirlar = BruteDosyaOkuyucu.satirlariOku(url: url)
                            if BruteDosyaOkuyucu.birlesikListeMi(satirlar) {
                                let ciftler = BruteDosyaOkuyucu.eslesmisCiftleriAyristir(satirlar)
                                kullaniciMetin = Array(Set(ciftler.map { $0.0 })).joined(separator: "\n")
                                sifreMetin = Array(Set(ciftler.map { $0.1 })).joined(separator: "\n")
                            } else {
                                sifreMetin = satirlar.joined(separator: "\n")
                            }
                        }
                    }
                    .disabled(motor.calisiyor)

                Toggle("Akıllı sıralama (zayıf kombinasyonları önce dene)", isOn: $akilliSiralamaAcik)
                    .disabled(motor.calisiyor)
                // YENİ: akıllı mutasyon anahtarı
                Toggle("Akıllı şifre mutasyonu (büyük/küçük harf, yıl eki, leet-speak varyasyonları üret)", isOn: $akilliMutasyonAcik)
                    .disabled(motor.calisiyor)
                if akilliMutasyonAcik && !sifreler.isEmpty {
                    Text("~\(min(sifreler.count * 15, 3000)) kombinasyona kadar üretilecek")
                        .font(.caption2).foregroundColor(.gray)
                }

                Toggle("SOCKS5 proxy kullan (sadece FTP)", isOn: $proxyKullan)
                    .disabled(motor.calisiyor || protokol == .ssh)
                if protokol == .ssh && proxyKullan {
                    Text("SSH'ta proxy desteklenmiyor, bu ayar yok sayılacak").font(.caption2).foregroundColor(.orange)
                }
                if proxyKullan {
                    alanBasligi("Proxy listesi (ip:port, bir satıra bir tane)")
                    TextEditor(text: $proxyMetin)
                        .frame(height: 70)
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.gray.opacity(0.3)))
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

                // YENİ: başlamadan önce hata/uyarı özeti
                onKontrolPaneli

                izleyiciBanneri

                HStack {
                    if motor.calisiyor {
                        // YENİ: Duraklat / Devam Et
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
                        Button("Başlat") {
                            baslatTikla(kullanicilar: kullanicilar, sifreler: sifreler)
                        }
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
                            Text(String(format: "%.1f istek/sn · kalan: %@", izleyici.saniyedeDeneme, izleyici.kalanSureTahmini(denenen: motor.denenen, toplam: motor.toplam)))
                                .font(.caption2).foregroundColor(.gray)
                        }
                    }
                    // YENİ: şüpheli kilitli/hatalı kullanıcı uyarısı
                    supheliKullanicilarPaneli
                }

                if !motor.bulunanlar.isEmpty {
                    ATCard(title: "Bulunan hesaplar", accent: .green) {
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(motor.bulunanlar, id: \.self) { b in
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
                    }
                    .pickerStyle(.segmented)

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
        .onAppear { sonOturumYukleDugmesiGoster = BruteOturum.yukle() != nil }
    }

    private func baslatTikla(kullanicilar: [String], sifreler: [String]) {
        let hedefListesi = hedefler
        guard !hedefListesi.isEmpty else { return }
        // YENİ: başlamadan önce son bir kez engelleyici hata kontrolü
        guard !BruteAyarDogrulayici.engelleyiciHataVarMi(onKontrolSonuclari) else { return }

        let formAyarlari = protokol == .httpForm ? mevcutFormAyarlari : nil
        durdurTumHedefler = false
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
                    akilliMutasyon: akilliMutasyonAcik   // YENİ
                )
                izleyici.izlemeyiDurdur()
                BruteGecmis.kaydet(BruteGecmisKaydi(
                    hedef: hedef, protokolHam: protokol.rawValue, tarih: Stamp.now(),
                    bulunanlar: motor.bulunanlar, denenen: motor.denenen, toplam: motor.toplam
                ))
            }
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
                    kullaniciMetin = BruteWordlist.yaygınKullanicilar.joined(separator: "\n")
                    sifreMetin = BruteWordlist.yaygınSifreler.joined(separator: "\n")
                } label: {
                    Label("Mini wordlist doldur", systemImage: "list.bullet.rectangle").font(.caption)
                }
                .buttonStyle(.bordered)

                Button {
                    let ciftler = BruteWordlist.protokoleOzelCiftler(protokol)
                    kullaniciMetin = ciftler.map { $0.0 }.joined(separator: "\n")
                    sifreMetin = ciftler.map { $0.1 }.joined(separator: "\n")
                } label: {
                    Label("Klasik varsayılanlar", systemImage: "bolt.fill").font(.caption)
                }
                .buttonStyle(.bordered)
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
            } label: {
                Label("Son ayarları yükle (\(s.hedefIP))", systemImage: "clock.arrow.circlepath").font(.caption)
            }
            .buttonStyle(.bordered)
        }
    }

    private var formAyarPaneli: some View {
        VStack(alignment: .leading, spacing: 6) {
            alanBasligi("Form alanı adları")
            HStack(spacing: 8) {
                TextField("kullanıcı alanı (örn. username)", text: $formKullaniciAlani)
                    .textFieldStyle(.roundedBorder).autocapitalization(.none)
                TextField("şifre alanı (örn. password)", text: $formSifreAlani)
                    .textFieldStyle(.roundedBorder).autocapitalization(.none)
            }
            alanBasligi("Hata ifadesi (yanıtta geçerse = yanlış) — boşsa başarı ifadesine bakılır")
            TextField("örn. Invalid username or password", text: $formHataIfadesi)
                .textFieldStyle(.roundedBorder)
            alanBasligi("Başarı ifadesi (hata ifadesi boşsa kullanılır)")
            TextField("örn. Welcome", text: $formBasariIfadesi)
                .textFieldStyle(.roundedBorder)
            Toggle("CSRF token'ı otomatik yakala (heuristik, garanti değil)", isOn: $formCSRFAcik)
            if formCSRFAcik {
                TextField("Token alan adı ipucu (örn. csrf, _token)", text: $formCSRFIpucu)
                    .textFieldStyle(.roundedBorder).autocapitalization(.none)
            }
            alanBasligi("Ek gizli alanlar (anahtar=değer, bir satıra bir tane — opsiyonel)")
            TextEditor(text: $formEkAlanlarMetin)
                .frame(height: 40)
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.gray.opacity(0.3)))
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
                            Text("\(k.denenen)/\(k.toplam) denendi — \(k.bulunanlar.isEmpty ? "bulunan yok" : k.bulunanlar.joined(separator: ", "))")
                                .font(.caption2).foregroundColor(k.bulunanlar.isEmpty ? .gray : .green)
                        }
                        .padding(.vertical, 2)
                    }
                    Button("Geçmişi temizle", role: .destructive) {
                        BruteGecmis.temizle()
                    }
                    .font(.caption2)
                }
            }
        }
        .font(.caption)
    }

    // MARK: ════════════════════════════════════════════════════════════
    // MARK: - GÜVENLİK SERTLEŞTİRMESİ: Gizlilik / Denetim Paneli
    // MARK: ════════════════════════════════════════════════════════════
    //
    // 1) Denetim günlüğü: hangi hedefin ne zaman tarandığını (şifre
    //    İÇERMEDEN) gösterir — "bu hedefi şu tarihte, izinli olarak test
    //    ettim" diye geriye dönük kanıt olarak kullanılabilir.
    // 2) "Tüm verilerimi sil": geçmiş + denetim günlüğü + şifreleme
    //    anahtarının tamamını geri dönüşü olmayacak şekilde siler.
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
                            .font(.system(.caption2, design: .monospaced))
                            .foregroundColor(.gray)
                    }
                    Button("Denetim günlüğünü temizle", role: .destructive) {
                        BruteDenetimGunlugu.temizle()
                    }
                    .font(.caption2)
                }
            }
        }
        .font(.caption)

        Button(role: .destructive) {
            tamSifirlaOnayiGoster = true
        } label: {
            Label("Tüm verilerimi sil (geçmiş, günlük, şifreleme anahtarı)", systemImage: "trash.fill")
                .font(.caption2)
        }
        .padding(.top, 4)
        .confirmationDialog(
            "Bu işlem geri alınamaz. Tarama geçmişi, denetim günlüğü ve şifreli depolama anahtarı tamamen silinecek.",
            isPresented: $tamSifirlaOnayiGoster,
            titleVisibility: .visible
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
        if let uyari = izleyici.sonUyari {
            HStack(alignment: .top, spacing: 6) {
                Image(systemName: izleyici.engellenmeSeviyesi >= 2 ? "exclamationmark.octagon.fill" : "exclamationmark.triangle.fill")
                    .foregroundColor(izleyici.engellenmeSeviyesi >= 2 ? .red : .orange)
                Text(uyari).font(.caption).foregroundColor(izleyici.engellenmeSeviyesi >= 2 ? .red : .orange)
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background((izleyici.engellenmeSeviyesi >= 2 ? Color.red : Color.orange).opacity(0.12))
            .cornerRadius(8)
        }
        if let uyari = motor.uyari {
            Text(uyari).font(.caption2).foregroundColor(.orange)
        }
    }

    // YENİ: başlamadan önce ön kontrol sonuçlarının özeti
    @ViewBuilder
    private var onKontrolPaneli: some View {
        if !onKontrolHatalari.isEmpty {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(onKontrolHatalari, id: \.self) { h in
                    Text("⛔ \(h)").font(.caption2).foregroundColor(.red)
                }
            }
        }
        if !onKontrolUyarilari.isEmpty {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(onKontrolUyarilari, id: \.self) { u in
                    Text("⚠️ \(u)").font(.caption2).foregroundColor(.orange)
                }
            }
        }
        // GÜVENLİK SERTLEŞTİRMESİ: hedef listesi kırpıldıysa kullanıcıyı bilgilendir.
        if hedeflerKirpildiMi {
            Text("⚠️ Hedef listesi çok uzundu, ilk \(BruteDogrulama.maksHedefSayisi) hedefle sınırlandı.")
                .font(.caption2).foregroundColor(.orange)
        }
    }

    // YENİ: hata oranı çok yüksek olan (muhtemelen kilitli/yanlış) kullanıcılar
    @ViewBuilder
    private var supheliKullanicilarPaneli: some View {
        let supheliler = motor.supheliKilitliKullanicilar()
        if !supheliler.isEmpty {
            HStack(alignment: .top, spacing: 6) {
                Image(systemName: "lock.trianglebadge.exclamationmark").foregroundColor(.orange)
                Text("Muhtemelen kilitli/hatalı: \(supheliler.joined(separator: ", "))")
                    .font(.caption2).foregroundColor(.orange)
            }
            .padding(6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.orange.opacity(0.1))
            .cornerRadius(6)
        }
    }

    private var disaAktarmaButonlari: some View {
        VStack(alignment: .leading, spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    Button {
                        let icerik = motor.bulunanlariMetneDonustur(hedef: hedefMetin, protokol: protokol)
                        if let url = motor.metniGeciciDosyayaYaz(icerik, dosyaAdi: "bulunan_hesaplar.txt") {
                            disaAktarilanURL = url
                            disaAktarPaylas = true
                        }
                    } label: {
                        Label("Sonuçları paylaş (.txt)", systemImage: "square.and.arrow.up").font(.caption)
                    }

                    Button {
                        let icerik = motor.loguCSVDonustur()
                        if let url = motor.metniGeciciDosyayaYaz(icerik, dosyaAdi: "brute_log.csv") {
                            disaAktarilanURL = url
                            disaAktarPaylas = true
                        }
                    } label: {
                        Label("Tam logu paylaş (.csv)", systemImage: "tablecells").font(.caption)
                    }

                    Button {
                        let icerik = motor.loguJSONDonustur()
                        if let url = motor.metniGeciciDosyayaYaz(icerik, dosyaAdi: "brute_log.json") {
                            disaAktarilanURL = url
                            disaAktarPaylas = true
                        }
                    } label: {
                        Label("JSON", systemImage: "curlybraces").font(.caption)
                    }

                    // YENİ: Markdown rapor
                    Button {
                        let port = Int(portMetin) ?? protokol.varsayilanPort
                        let icerik = motor.markdownRaporuOlustur(hedef: hedefMetin, protokol: protokol, port: port)
                        if let url = motor.metniGeciciDosyayaYaz(icerik, dosyaAdi: "brute_rapor.md") {
                            disaAktarilanURL = url
                            disaAktarPaylas = true
                        }
                    } label: {
                        Label("Rapor (.md)", systemImage: "doc.richtext").font(.caption)
                    }
                }
            }

            // GÜVENLİK SERTLEŞTİRMESİ: Yukarıdaki dışa aktarmalar şifreleri
            // açık metin içerir. Bu satır, şifrelerin kısmen gizlendiği
            // ("d••e" gibi) güvenli/paylaşılabilir alternatifleri sunar —
            // bir meslektaşla/müşteriyle paylaşmadan önce bunları tercih et.
            VStack(alignment: .leading, spacing: 4) {
                Text("Güvenli paylaşım (şifreler kısmen gizli)")
                    .font(.caption2).foregroundColor(.gray)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        Button {
                            let icerik = motor.bulunanlariMaskeliMetneDonustur(hedef: hedefMetin, protokol: protokol)
                            if let url = motor.metniGeciciDosyayaYaz(icerik, dosyaAdi: "bulunan_hesaplar_maskeli.txt") {
                                disaAktarilanURL = url
                                disaAktarPaylas = true
                            }
                        } label: {
                            Label("Sonuçlar (maskeli)", systemImage: "eye.slash").font(.caption)
                        }
                        .tint(.gray)

                        Button {
                            let icerik = motor.loguCSVDonusturMaskeli()
                            if let url = motor.metniGeciciDosyayaYaz(icerik, dosyaAdi: "brute_log_maskeli.csv") {
                                disaAktarilanURL = url
                                disaAktarPaylas = true
                            }
                        } label: {
                            Label("Tam log (maskeli .csv)", systemImage: "eye.slash").font(.caption)
                        }
                        .tint(.gray)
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
