// Sources/BruteView.swift
import SwiftUI
import UniformTypeIdentifiers

struct BruteView: View {
    @AppStorage("accentHex") private var accentHex = Theme.defaultHex
    @StateObject private var motor = BruteMotor()
    @StateObject private var izleyici = BruteIzleyici()

    @State private var protokol: BruteProtokol = .ssh
    @State private var hedefIP = ""
    @State private var portMetin = "22"
    @State private var kullaniciMetin = ""
    @State private var sifreMetin = ""
    @State private var proxyKullan = false
    @State private var proxyMetin = ""
    @State private var ilkBasarilidaDur = true
    @State private var hiz = 3

    // MARK: Eklenen durum değişkenleri (Hızlı Başlat, dosya içe/dışa aktarma)
    @State private var kullaniciDosyaSecici = false
    @State private var sifreDosyaSecici = false
    @State private var disaAktarPaylas = false
    @State private var disaAktarilanURL: URL? = nil

    private var accent: Color { Color(hex: accentHex) }

    private var kullanicilar: [String] {
        kullaniciMetin.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }
    private var sifreler: [String] {
        sifreMetin.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }
    private var proxyListesi: [String] {
        proxyMetin.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
    }

    private var baslatilabilir: Bool {
        !hedefIP.trimmingCharacters(in: .whitespaces).isEmpty
        && Int(portMetin) != nil
        && !kullanicilar.isEmpty
        && !sifreler.isEmpty
        && !motor.calisiyor
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Picker("Protokol", selection: $protokol) {
                    ForEach(BruteProtokol.allCases) { p in Text(p.rawValue).tag(p) }
                }
                .pickerStyle(.segmented)
                .onChange(of: protokol) { yeni in portMetin = "\(yeni.varsayilanPort)" }

                hizliBaslatPaneli

                HStack(spacing: 8) {
                    TextField("Hedef IP", text: $hedefIP)
                        .textFieldStyle(.roundedBorder)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                    TextField("Port", text: $portMetin)
                        .textFieldStyle(.roundedBorder)
                        .keyboardType(.numberPad)
                        .frame(width: 70)
                }

                HStack {
                    alanBasligi("Kullanıcı adları (bir satıra bir tane)")
                    Spacer()
                    Button { kullaniciDosyaSecici = true } label: {
                        Label("Dosyadan yükle", systemImage: "doc.badge.plus").font(.caption2)
                    }
                }
                TextEditor(text: $kullaniciMetin)
                    .frame(height: 70)
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.gray.opacity(0.3)))
                    .fileImporter(isPresented: $kullaniciDosyaSecici, allowedContentTypes: [.text, .plainText]) { sonuc in
                        if case .success(let url) = sonuc {
                            let satirlar = BruteDosyaOkuyucu.satirlariOku(url: url)
                            kullaniciMetin = satirlar.joined(separator: "\n")
                        }
                    }

                HStack {
                    alanBasligi("Şifreler (bir satıra bir tane)")
                    Spacer()
                    Button { sifreDosyaSecici = true } label: {
                        Label("Dosyadan yükle", systemImage: "doc.badge.plus").font(.caption2)
                    }
                }
                TextEditor(text: $sifreMetin)
                    .frame(height: 90)
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.gray.opacity(0.3)))
                    .fileImporter(isPresented: $sifreDosyaSecici, allowedContentTypes: [.text, .plainText]) { sonuc in
                        if case .success(let url) = sonuc {
                            let satirlar = BruteDosyaOkuyucu.satirlariOku(url: url)
                            // Dosya "kullanici:sifre" formatlı birleşik bir liste ise otomatik ayrıştır
                            if BruteDosyaOkuyucu.birlesikListeMi(satirlar) {
                                let ciftler = BruteDosyaOkuyucu.eslesmisCiftleriAyristir(satirlar)
                                kullaniciMetin = Array(Set(ciftler.map { $0.0 })).joined(separator: "\n")
                                sifreMetin = Array(Set(ciftler.map { $0.1 })).joined(separator: "\n")
                            } else {
                                sifreMetin = satirlar.joined(separator: "\n")
                            }
                        }
                    }

                Toggle("SOCKS5 proxy kullan (sadece FTP)", isOn: $proxyKullan)
                if proxyKullan {
                    alanBasligi("Proxy listesi (ip:port, bir satıra bir tane)")
                    TextEditor(text: $proxyMetin)
                        .frame(height: 70)
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.gray.opacity(0.3)))
                }

                Toggle("İlk başarılı girişte dur", isOn: $ilkBasarilidaDur)

                VStack(alignment: .leading, spacing: 4) {
                    alanBasligi("Hız (1 yavaş — 5 hızlı)")
                    Picker("Hız", selection: $hiz) {
                        ForEach(1...5, id: \.self) { Text("\($0)").tag($0) }
                    }.pickerStyle(.segmented)
                }

                izleyiciBanneri

                HStack {
                    if motor.calisiyor {
                        Button("Durdur") {
                            motor.durdur()
                            izleyici.izlemeyiDurdur()
                        }
                            .buttonStyle(.borderedProminent).tint(.red)
                    } else {
                        Button("Başlat") {
                            let ip = hedefIP.trimmingCharacters(in: .whitespaces)
                            let port = Int(portMetin) ?? protokol.varsayilanPort
                            izleyici.izlemeyeBasla(motor)
                            Task {
                                await motor.baslat(
                                    protokol: protokol, hedefIP: ip, port: port,
                                    kullanicilar: kullanicilar, sifreler: sifreler,
                                    proxyListesi: proxyListesi, proxyKullan: proxyKullan,
                                    hiz: hiz, ilkBasarilidaDur: ilkBasarilidaDur
                                )
                                izleyici.izlemeyiDurdur()
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(!baslatilabilir)

                        if motor.denenen > 0 && motor.denenen < motor.toplam {
                            Button("Kaldığı yerden devam et") {
                                let ip = hedefIP.trimmingCharacters(in: .whitespaces)
                                let port = Int(portMetin) ?? protokol.varsayilanPort
                                let kalan = motor.kalanKombinasyonlar(kullanicilar: kullanicilar, sifreler: sifreler)
                                izleyici.izlemeyeBasla(motor)
                                Task {
                                    await motor.baslat(
                                        protokol: protokol, hedefIP: ip, port: port,
                                        kullanicilar: kalan.kullanicilar, sifreler: kalan.sifreler,
                                        proxyListesi: proxyListesi, proxyKullan: proxyKullan,
                                        hiz: hiz, ilkBasarilidaDur: ilkBasarilidaDur
                                    )
                                    izleyici.izlemeyiDurdur()
                                }
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                    Spacer()
                    Text(motor.durum).font(.caption).foregroundColor(.gray)
                }

                if motor.toplam > 0 {
                    ProgressView(value: Double(motor.denenen), total: Double(motor.toplam))
                    HStack {
                        Text("\(motor.denenen)/\(motor.toplam) denendi")
                            .font(.caption2).foregroundColor(.gray)
                        Spacer()
                        if izleyici.saniyedeDeneme > 0 {
                            Text(String(format: "%.1f istek/sn", izleyici.saniyedeDeneme))
                                .font(.caption2).foregroundColor(.gray)
                        }
                    }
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

                ATCard(title: "Canlı log", accent: accent) {
                    LazyVStack(alignment: .leading, spacing: 3) {
                        ForEach(motor.loglar.reversed()) { satir in
                            Text("\(satir.kullanici):\(satir.sifre) → \(satir.detay)")
                                .font(.system(.caption2, design: .monospaced))
                                .foregroundColor(renk(satir.tur))
                        }
                    }
                }
            }
            .padding(10)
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

    // MARK: ════════════════════════════════════════════════════════════
    // MARK: - EKLENTİ BÖLÜMÜ (aşağısı tamamen yeni — yukarıdaki arayüze dokunulmadı)
    // MARK: ════════════════════════════════════════════════════════════

    /// Tek tıkla dahili mini wordlist'leri (ve protokole özel klasik varsayılan
    /// hesapları) kullanıcı/şifre alanlarına dolduran hızlı başlangıç paneli.
    private var hizliBaslatPaneli: some View {
        VStack(alignment: .leading, spacing: 4) {
            alanBasligi("Hızlı Başlat")
            HStack(spacing: 8) {
                Button {
                    kullaniciMetin = BruteWordlist.yaygınKullanicilar.joined(separator: "\n")
                    sifreMetin = BruteWordlist.yaygınSifreler.joined(separator: "\n")
                } label: {
                    Label("Mini wordlist doldur", systemImage: "list.bullet.rectangle")
                        .font(.caption)
                }
                .buttonStyle(.bordered)

                Button {
                    let ciftler = BruteWordlist.protokoleOzelCiftler(protokol)
                    kullaniciMetin = ciftler.map { $0.0 }.joined(separator: "\n")
                    sifreMetin = ciftler.map { $0.1 }.joined(separator: "\n")
                } label: {
                    Label("Klasik varsayılanlar", systemImage: "bolt.fill")
                        .font(.caption)
                }
                .buttonStyle(.bordered)
            }
        }
    }

    /// İzleyicinin tespit ettiği olası engellenme/rate-limit durumunu gösteren uyarı şeridi.
    /// Proxy ile atlatma önermez — hızı düşürmeyi/durup beklemeyi önerir.
    @ViewBuilder
    private var izleyiciBanneri: some View {
        if let uyari = izleyici.sonUyari {
            HStack(alignment: .top, spacing: 6) {
                Image(systemName: izleyici.engellenmeSeviyesi >= 2 ? "exclamationmark.octagon.fill" : "exclamationmark.triangle.fill")
                    .foregroundColor(izleyici.engellenmeSeviyesi >= 2 ? .red : .orange)
                Text(uyari)
                    .font(.caption)
                    .foregroundColor(izleyici.engellenmeSeviyesi >= 2 ? .red : .orange)
            }
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background((izleyici.engellenmeSeviyesi >= 2 ? Color.red : Color.orange).opacity(0.12))
            .cornerRadius(8)
        }
        if let uyari = motor.uyari {
            Text(uyari)
                .font(.caption2)
                .foregroundColor(.orange)
        }
    }

    /// Bulunan hesapları ve tam logu metin/CSV olarak paylaşmak için butonlar.
    private var disaAktarmaButonlari: some View {
        HStack(spacing: 10) {
            Button {
                let icerik = motor.bulunanlariMetneDonustur(hedef: "\(hedefIP):\(portMetin)", protokol: protokol)
                if let url = motor.metniGeciciDosyayaYaz(icerik, dosyaAdi: "bulunan_hesaplar.txt") {
                    disaAktarilanURL = url
                    disaAktarPaylas = true
                }
            } label: {
                Label("Sonuçları paylaş (.txt)", systemImage: "square.and.arrow.up")
                    .font(.caption)
            }

            Button {
                let icerik = motor.loguCSVDonustur()
                if let url = motor.metniGeciciDosyayaYaz(icerik, dosyaAdi: "brute_log.csv") {
                    disaAktarilanURL = url
                    disaAktarPaylas = true
                }
            } label: {
                Label("Tam logu paylaş (.csv)", systemImage: "tablecells")
                    .font(.caption)
            }
        }
        .sheet(isPresented: $disaAktarPaylas) {
            if let url = disaAktarilanURL {
                ActivityView(items: [url])
            }
        }
    }
}
