import SwiftUI
import UIKit

// Sekme değişse de indirme durumu kaybolmasın diye ortak model
@MainActor
final class VIModel: ObservableObject {
    static let ortak = VIModel()

    @Published var link = "" {
        didSet {
            if link != oldValue {
                bilgi = nil
                hata = nil
                mesaj = ""
            }
        }
    }
    @Published var bilgi: VIBilgi?
    @Published var secili = 0
    @Published var mesaj = ""
    @Published var hata: String?
    @Published var ilerleme: Double = 0
    @Published var mesgul = false

    private var gorev: Task<Void, Never>?

    func yapistir() {
        guard !mesgul, let metin = UIPasteboard.general.string else { return }
        link = metin.trimmingCharacters(in: .whitespacesAndNewlines)
        getir()
    }

    func getir() {
        let metin = link
        guard !metin.isEmpty else { return }
        calistir("Bilgiler getiriliyor") {
            self.bilgi = nil
            let sonuc = try await VIMotor.getir(metin)
            try Task.checkCancellation()
            self.bilgi = sonuc
            self.secili = sonuc.kaliteler.first?.id ?? 0
            self.mesaj = ""
        }
    }

    func indir() {
        guard let kalite = bilgi?.kaliteler.first(where: { $0.id == secili }) else { return }
        calistir("Hazırlanıyor") {
            try await VIMotor.indirVeKaydet(kalite) { yazi, oran in
                self.mesaj = yazi
                self.ilerleme = oran
            }
            self.mesaj = "✅ Galeriye kaydedildi"
            Haptics.light()
        }
    }

    func iptal() {
        gorev?.cancel()
        if mesgul { mesaj = "İptal ediliyor" }
    }

    func temizle() {
        guard !mesgul else { return }
        link = ""
    }

    private func calistir(_ baslik: String,
                          _ islem: @escaping @MainActor () async throws -> Void) {
        guard !mesgul else { return }
        mesgul = true
        hata = nil
        mesaj = baslik
        ilerleme = 0
        UIApplication.shared.isIdleTimerDisabled = true
        gorev = Task {
            do {
                try await islem()
            } catch {
                if Task.isCancelled {
                    self.mesaj = "İptal edildi"
                } else {
                    self.mesaj = ""
                    self.hata = error.localizedDescription
                }
            }
            self.mesgul = false
            UIApplication.shared.isIdleTimerDisabled = false
        }
    }
}

@MainActor
struct VIVideoView: View {
    @AppStorage("accentHex") private var accentHex = Theme.defaultHex
    @ObservedObject private var model = VIModel.ortak

    var body: some View {
        let accent = Color(hex: accentHex)
        ScrollView {
            VStack(spacing: 10) {
                ATCard(title: "Video Linki", accent: accent) {
                    TextField("YouTube veya TikTok linki", text: $model.link)
                        .textFieldStyle(.roundedBorder)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .submitLabel(.go)
                        .onSubmit { model.getir() }
                        .disabled(model.mesgul)
                    HStack {
                        Button("Yapıştır") { model.yapistir() }
                        Button("Getir") { model.getir() }
                            .disabled(model.link.isEmpty)
                        Spacer()
                        Button("Temizle") { model.temizle() }
                    }
                    .buttonStyle(.bordered)
                    .tint(accent)
                    .disabled(model.mesgul)
                    if let platform = VIMotor.linkCoz(model.link)?.platform {
                        Text("Algılanan: \(platform.rawValue)")
                            .font(.caption)
                            .foregroundColor(.gray)
                    }
                }

                if let bilgi = model.bilgi {
                    ATCard(title: bilgi.platform.rawValue, accent: accent) {
                        Text(bilgi.baslik)
                            .font(.footnote)
                            .lineLimit(3)
                        Picker("Kalite", selection: $model.secili) {
                            ForEach(bilgi.kaliteler) { kalite in
                                Text(kalite.etiket).tag(kalite.id)
                            }
                        }
                        .pickerStyle(.menu)
                        .tint(accent)
                        .disabled(model.mesgul)
                        Button {
                            model.indir()
                        } label: {
                            Label("Galeriye İndir", systemImage: "arrow.down.circle.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(accent)
                        .disabled(model.mesgul)
                    }
                }

                if model.mesgul {
                    ATCard(title: "Durum", accent: accent) {
                        Text(model.mesaj).font(.footnote)
                        if model.ilerleme > 0 {
                            ProgressView(value: min(model.ilerleme, 1))
                                .tint(accent)
                            Text("%\(Int(min(model.ilerleme, 1) * 100))")
                                .font(.caption)
                                .foregroundColor(.gray)
                        } else {
                            ProgressView()
                        }
                        Button("İptal", role: .destructive) { model.iptal() }
                            .buttonStyle(.bordered)
                    }
                } else if !model.mesaj.isEmpty {
                    Text(model.mesaj).font(.footnote)
                }

                if let hata = model.hata {
                    ATCard(title: "Hata", accent: .red) {
                        ATRow(key: "", value: hata)
                    }
                }

                Text("Yalnızca kendi videoların veya izinli içerik için. İndirirken uygulamayı açık tut.")
                    .font(.caption2)
                    .foregroundColor(.gray)
                    .multilineTextAlignment(.center)
            }
        }
        .scrollDismissesKeyboard(.interactively)
    }
}
