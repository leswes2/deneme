import SwiftUI

struct EpostaView: View {
    @StateObject private var motor = EQMotor()
    @State private var eposta = ""
    @State private var filtre = 0
    @AppStorage("eqHibpAnahtar") private var hibp = ""
    @AppStorage("accentHex") private var accentHex = Theme.defaultHex

    private var temiz: String {
        eposta.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private var gecerli: Bool {
        let e = temiz
        guard let at = e.firstIndex(of: "@") else { return false }
        let yerel = e[..<at]
        let alan = e[e.index(after: at)...]
        return !yerel.isEmpty && alan.contains(".") && !alan.hasPrefix(".")
            && !alan.hasSuffix(".") && !e.contains(" ")
    }

    private var gorunen: [EQSonuc] {
        let s = motor.sonuclar.sorted { ($0.durum.sira, $0.site) < ($1.durum.sira, $1.site) }
        return filtre == 1 ? s.filter { $0.durum == .kayitli } : s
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

    var body: some View {
        let accent = Color(hex: accentHex)
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("E-posta Sorgu")
                    .font(.title2.bold())
                Text("Gerçek isteklerle çalışır. Site açıkça söylemezse sonuç Bilinmiyor veya Engellendi olur.")
                    .font(.footnote)
                    .foregroundColor(.secondary)

                TextField("ornek@mail.com", text: $eposta)
                    .keyboardType(.emailAddress)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled(true)
                    .padding(12)
                    .background(Color.secondary.opacity(0.14))
                    .clipShape(RoundedRectangle(cornerRadius: 12))

                DisclosureGroup("Gelişmiş: HIBP anahtarı (isteğe bağlı)") {
                    VStack(alignment: .leading, spacing: 6) {
                        SecureField("hibp-api-key", text: $hibp)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled(true)
                            .padding(10)
                            .background(Color.secondary.opacity(0.14))
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                        Text("Anahtar girersen veri sızıntıları da sorgulanır. Boşsa atlanır.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    .padding(.top, 6)
                }
                .font(.subheadline)

                Button {
                    if motor.calisiyor {
                        motor.durdur()
                    } else {
                        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                        motor.tara(temiz, hibpAnahtar: hibp)
                    }
                } label: {
                    Text(motor.calisiyor ? "Durdur" : "Tara")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(motor.calisiyor ? Color.red : accent)
                        .foregroundColor(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                .disabled(!motor.calisiyor && !gecerli)
                .opacity((!motor.calisiyor && !gecerli) ? 0.5 : 1)

                if motor.toplam > 0 {
                    VStack(alignment: .leading, spacing: 6) {
                        ProgressView(value: Double(motor.bitti), total: Double(max(motor.toplam, 1)))
                        Text("\(motor.bitti)/\(motor.toplam) · Kayıtlı \(say(.kayitli)) · Engellendi \(say(.engellendi)) · Bilinmiyor \(say(.bilinmiyor)) · Yok \(say(.yok))")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }

                    Picker("", selection: $filtre) {
                        Text("Hepsi").tag(0)
                        Text("Sadece kayıtlı").tag(1)
                    }
                    .pickerStyle(.segmented)

                    ForEach(gorunen) { r in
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
                                Text(r.not)
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                            }
                        }
                        .padding(10)
                        .background(Color.secondary.opacity(0.1))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }

                    if !motor.calisiyor && !motor.sonuclar.isEmpty {
                        HStack(spacing: 12) {
                            Button {
                                UIPasteboard.general.string = motor.rapor()
                            } label: {
                                Label("Kopyala", systemImage: "doc.on.doc")
                            }
                            ShareLink(item: motor.rapor()) {
                                Label("Paylaş", systemImage: "square.and.arrow.up")
                            }
                        }
                        .font(.subheadline)
                    }
                }
            }
            .padding(14)
        }
        .scrollDismissesKeyboard(.interactively)
    }
}
