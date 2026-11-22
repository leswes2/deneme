// Sources/BruteView.swift
import SwiftUI

struct BruteView: View {
    @AppStorage("accentHex") private var accentHex = Theme.defaultHex
    @StateObject private var motor = BruteMotor()

    @State private var protokol: BruteProtokol = .ssh
    @State private var hedefIP = ""
    @State private var portMetin = "22"
    @State private var kullaniciMetin = ""
    @State private var sifreMetin = ""
    @State private var proxyKullan = false
    @State private var proxyMetin = ""
    @State private var ilkBasarilidaDur = true
    @State private var hiz = 3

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

                alanBasligi("Kullanıcı adları (bir satıra bir tane)")
                TextEditor(text: $kullaniciMetin)
                    .frame(height: 70)
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.gray.opacity(0.3)))

                alanBasligi("Şifreler (bir satıra bir tane)")
                TextEditor(text: $sifreMetin)
                    .frame(height: 90)
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.gray.opacity(0.3)))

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

                HStack {
                    if motor.calisiyor {
                        Button("Durdur") { motor.durdur() }
                            .buttonStyle(.borderedProminent).tint(.red)
                    } else {
                        Button("Başlat") {
                            let ip = hedefIP.trimmingCharacters(in: .whitespaces)
                            let port = Int(portMetin) ?? protokol.varsayilanPort
                            Task {
                                await motor.baslat(
                                    protokol: protokol, hedefIP: ip, port: port,
                                    kullanicilar: kullanicilar, sifreler: sifreler,
                                    proxyListesi: proxyListesi, proxyKullan: proxyKullan,
                                    hiz: hiz, ilkBasarilidaDur: ilkBasarilidaDur
                                )
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(!baslatilabilir)
                    }
                    Spacer()
                    Text(motor.durum).font(.caption).foregroundColor(.gray)
                }

                if motor.toplam > 0 {
                    ProgressView(value: Double(motor.denenen), total: Double(motor.toplam))
                    Text("\(motor.denenen)/\(motor.toplam) denendi")
                        .font(.caption2).foregroundColor(.gray)
                }

                if !motor.bulunanlar.isEmpty {
                    ATCard(title: "Bulunan hesaplar", accent: .green) {
                        ForEach(motor.bulunanlar, id: \.self) { b in
                            ATRow(key: "", value: b)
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
}
