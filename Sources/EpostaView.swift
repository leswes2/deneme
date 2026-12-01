import SwiftUI

struct EpostaView: View {
    @StateObject private var motor = EQMotor()
    @State private var mod = 0
    @State private var eposta = ""
    @State private var topluMetin = ""
    @State private var filtre = 0
    @AppStorage("eqHibpAnahtar") private var hibp = ""
    @AppStorage("accentHex") private var accentHex = Theme.defaultHex

    private var temiz: String {
        eposta.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private var gecerli: Bool { EQYardimci.gecerli(temiz) }

    private var topluListe: [String] {
        topluMetin
            .split(whereSeparator: { $0.isNewline || $0 == "," || $0 == ";" || $0 == " " })
            .map { String($0) }
    }

    private var gorunen: [EQSonuc] {
        let s = EQYardimci.sirali(motor.sonuclar)
        switch filtre {
        case 1: return s.filter { $0.durum == .kayitli }
        case 2: return s.filter { $0.durum == .engellendi || $0.durum == .bilinmiyor }
        default: return s
        }
    }

    private func say(_ d: EQDurum) -> Int {
        motor.sonuclar.filter { $0.durum == d }.count
    }

    private func renk(_ d: EQDurum) -> Color {
        switch d {
        case .kayitli: return .green
        case .yok: return .gray
        case .bilinmiyor: return .orange
        case .engellendi: return .red
        }
    }

    private func simge(_ d: EQDurum) -> String {
        switch d {
        case .kayitli: return "checkmark.circle.fill"
        case .yok: return "minus.circle"
        case .bilinmiyor: return "questionmark.circle"
        case .engellendi: return "xmark.octagon.fill"
        }
    }

    private func anaDugme(_ metin: String, kirmizi: Bool, pasif: Bool,
                          islem: @escaping () -> Void) -> some View {
        Button(action: islem) {
            Text(metin)
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(kirmizi ? Color.red : Color(hex: accentHex))
                .foregroundColor(.white)
                .clipShape(RoundedRectangle(cornerRadius: 12))
        }
        .disabled(pasif)
        .opacity(pasif ? 0.5 : 1)
    }

    private func kapat() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder),
                                        to: nil, from: nil, for: nil)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("E-posta Sorgu")
                    .font(.title2.bold())
                Text("Gerçek isteklerle çalışır. Site açıkça söylemezse sonuç Bilinmiyor veya Engellendi olur. Sızıntı satırlarında Kayıtlı, adresin bir sızıntıda bulunduğu anlamına gelir.")
                    .font(.footnote)
                    .foregroundColor(.secondary)

                Picker("", selection: $mod) {
                    Text("Tek").tag(0)
                    Text("Toplu").tag(1)
                }
                .pickerStyle(.segmented)

                if mod == 0 { tekBolum } else { topluBolum }

                gelismis
            }
            .padding(14)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    // MARK: Gelişmiş

    private var gelismis: some View {
        DisclosureGroup("Gelişmiş: HIBP anahtarı (isteğe bağlı)") {
            VStack(alignment: .leading, spacing: 6) {
                SecureField("hibp-api-key", text: $hibp)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled(true)
                    .padding(10)
                    .background(Color.secondary.opacity(0.14))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                Text("Anahtar girersen HIBP sızıntıları da sorgulanır. Boşsa atlanır. Anahtar ve geçmiş sadece bu cihazda tutulur.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            .padding(.top, 6)
        }
        .font(.subheadline)
    }

    // MARK: Tek sorgu

    @ViewBuilder private var tekBolum: some View {
        TextField("ornek@mail.com", text: $eposta)
            .keyboardType(.emailAddress)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled(true)
            .padding(12)
            .background(Color.secondary.opacity(0.14))
            .clipShape(RoundedRectangle(cornerRadius: 12))

        let v = gecerli ? EQYardimci.varyasyonlar(temiz) : []
        if !v.isEmpty {
            Text("Varyasyonlar (dokununca alana yazılır)")
                .font(.caption)
                .foregroundColor(.secondary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(v, id: \.self) { x in
                        Button { eposta = x } label: {
                            Text(x)
                                .font(.caption)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(Color.secondary.opacity(0.18))
                                .clipShape(Capsule())
                        }
                    }
                }
            }
        }

        if !motor.gecmis.isEmpty {
            Text("Geçmiş")
                .font(.caption)
                .foregroundColor(.secondary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(motor.gecmis) { k in
                        Button { eposta = k.eposta } label: {
                            Text("\(k.eposta) (\(k.kayitli.count))")
                                .font(.caption)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(Color.secondary.opacity(0.18))
                                .clipShape(Capsule())
                        }
                    }
                }
            }
            Button("Geçmişi temizle", role: .destructive) { motor.gecmisiTemizle() }
                .font(.caption)
        }

        anaDugme(motor.calisiyor ? "Durdur" : "Tara",
                 kirmizi: motor.calisiyor,
                 pasif: !motor.calisiyor && !gecerli) {
            if motor.calisiyor {
                motor.durdur()
            } else {
                kapat()
                filtre = 0
                motor.tara(temiz, hibpAnahtar: hibp)
            }
        }

        bilgiKarti

        if motor.toplam > 0 {
            VStack(alignment: .leading, spacing: 6) {
                ProgressView(value: Double(motor.bitti), total: Double(max(motor.toplam, 1)))
                Text("\(motor.bitti)/\(motor.toplam) · Kayıtlı \(say(.kayitli)) · Engellendi \(say(.engellendi)) · Bilinmiyor \(say(.bilinmiyor)) · Yok \(say(.yok))")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            Picker("", selection: $filtre) {
                Text("Hepsi").tag(0)
                Text("Kayıtlı").tag(1)
                Text("Sorunlu").tag(2)
            }
            .pickerStyle(.segmented)

            ForEach(gorunen) { r in satir(r) }

            if !motor.calisiyor && !motor.sonuclar.isEmpty {
                HStack(spacing: 14) {
                    Button {
                        UIPasteboard.general.string = motor.rapor()
                    } label: {
                        Label("Kopyala", systemImage: "doc.on.doc")
                    }
                    ShareLink(item: motor.rapor()) {
                        Label("Rapor", systemImage: "square.and.arrow.up")
                    }
                    ShareLink(item: motor.csv()) {
                        Label("CSV", systemImage: "tablecells")
                    }
                }
                .font(.subheadline)
            }
        }
    }

    @ViewBuilder private var bilgiKarti: some View {
        if motor.bilgiYukleniyor || !motor.bilgiler.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Ön analiz")
                        .font(.subheadline.weight(.semibold))
                    if motor.bilgiYukleniyor {
                        ProgressView().scaleEffect(0.7)
                    }
                }
                ForEach(motor.bilgiler) { b in
                    VStack(alignment: .leading, spacing: 1) {
                        Text(b.baslik)
                            .font(.caption2)
                            .foregroundColor(.secondary)
                        Text(b.deger)
                            .font(.caption)
                            .textSelection(.enabled)
                    }
                }
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.secondary.opacity(0.1))
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
    }

    private func satir(_ r: EQSonuc) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: simge(r.durum))
                .foregroundColor(renk(r.durum))
                .font(.system(size: 20))
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(r.site).font(.subheadline.weight(.semibold))
                    Spacer()
                    Text(r.durum.etiket)
                        .font(.caption.weight(.semibold))
                        .foregroundColor(renk(r.durum))
                }
                Text("\(r.kategori) · \(r.sure) ms")
                    .font(.caption2)
                    .foregroundColor(.secondary)
                Text(r.not)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .padding(10)
        .background(Color.secondary.opacity(0.1))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    // MARK: Toplu sorgu

    @ViewBuilder private var topluBolum: some View {
        Text("Her satıra veya virgülle ayırarak en fazla 25 adres yaz. Engeli azaltmak için adresler sırayla taranır.")
            .font(.caption)
            .foregroundColor(.secondary)

        TextEditor(text: $topluMetin)
            .frame(minHeight: 120)
            .scrollContentBackground(.hidden)
            .padding(8)
            .background(Color.secondary.opacity(0.14))
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .keyboardType(.emailAddress)
            .textInputAutocapitalization(.never)
            .autocorrectionDisabled(true)

        anaDugme(motor.topluCalisiyor ? "Durdur" : "Toplu tara (\(topluListe.count))",
                 kirmizi: motor.topluCalisiyor,
                 pasif: !motor.topluCalisiyor && topluListe.isEmpty) {
            if motor.topluCalisiyor {
                motor.durdur()
            } else {
                kapat()
                motor.topluTara(topluListe, hibpAnahtar: hibp)
            }
        }

        if !motor.toplu.isEmpty {
            let biten = motor.toplu.filter { $0.bitti }.count
            Text("\(biten)/\(motor.toplu.count) adres tamamlandı")
                .font(.caption)
                .foregroundColor(.secondary)

            ForEach(motor.toplu) { t in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(t.eposta)
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        if t.bitti {
                            Text("\(t.kayitli.count) kayıtlı")
                                .font(.caption.weight(.semibold))
                                .foregroundColor(t.kayitli.isEmpty ? .gray : .green)
                        } else if motor.topluCalisiyor {
                            ProgressView().scaleEffect(0.7)
                        } else {
                            Text("Bekliyor")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                    if t.bitti {
                        if !t.kayitli.isEmpty {
                            Text(t.kayitli.joined(separator: ", "))
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        Text("Engellendi \(t.engel) · Bilinmiyor \(t.bilinmiyor) · Yok \(t.yok)")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.secondary.opacity(0.1))
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }

            if !motor.topluCalisiyor && biten > 0 {
                ShareLink(item: motor.topluCsv()) {
                    Label("CSV paylaş", systemImage: "square.and.arrow.up")
                }
                .font(.subheadline)
            }
        }
    }
}
