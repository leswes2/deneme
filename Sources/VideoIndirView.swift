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
        guard let secilenBilgi = bilgi,
              let kalite = secilenBilgi.kaliteler.first(where: { $0.id == secili }) else { return }
        calistir("Hazırlanıyor") {
            let teshis = try await VIMotor.indirVeKaydet(kalite, bilgi: secilenBilgi) { yazi, oran in
                self.mesaj = yazi
                self.ilerleme = oran
            }
            self.mesaj = "✅ Kütüphaneye kaydedildi\n" + teshis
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

struct VIKapakGorunum: View {
    let url: URL?
    @State private var resim: UIImage?

    var body: some View {
        ZStack {
            Color.gray.opacity(0.25)
            if let resim {
                Image(uiImage: resim)
                    .resizable()
                    .scaledToFill()
            } else {
                Image(systemName: "film")
                    .foregroundColor(.gray)
            }
        }
        .task(id: url) {
            guard let url else { resim = nil; return }
            resim = await Task.detached(priority: .utility) {
                UIImage(contentsOfFile: url.path)
            }.value
        }
    }
}

@MainActor
struct VIVideoView: View {
    @AppStorage("accentHex") private var accentHex = Theme.defaultHex
    @ObservedObject private var model = VIModel.ortak
    @ObservedObject private var kutuphane = VIKutuphane.ortak
    @ObservedObject private var oynatici = VIOynatici.ortak

    @State private var silinecek: VIKayit?
    @State private var adDegisecek: VIKayit?
    @State private var duzenlenecek: VIKayit?
    @State private var yeniAd = ""
    @State private var hedefID: UUID?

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
                            Label("Kütüphaneye İndir", systemImage: "arrow.down.circle.fill")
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
                    Text(model.mesaj)
                        .font(.footnote)
                        .textSelection(.enabled)
                }

                if let hata = model.hata {
                    ATCard(title: "Hata", accent: .red) {
                        ATRow(key: "", value: hata)
                    }
                }

                ATCard(title: "İndirilenler (\(kutuphane.kayitlar.count))", accent: accent) {
                    if kutuphane.kayitlar.isEmpty {
                        Text("Henüz indirilen video yok.")
                            .font(.footnote)
                            .foregroundColor(.gray)
                    } else {
                        Button {
                            oynat(0)
                        } label: {
                            Label("Hepsini Oynat", systemImage: "play.fill")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(accent)
                        Text("Sıralamak için satırı basılı tutup sürükle.")
                            .font(.caption2)
                            .foregroundColor(.gray)
                        ForEach(kutuphane.kayitlar) { kayit in
                            satir(kayit, accent)
                        }
                    }
                }

                Text("Yalnızca kendi videoların veya izinli içerik için. İndirirken uygulamayı açık tut.")
                    .font(.caption2)
                    .foregroundColor(.gray)
                    .multilineTextAlignment(.center)
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .fullScreenCover(isPresented: $oynatici.tamEkran) {
            VIOynaticiEkran()
        }
        .sheet(item: $duzenlenecek) { kayit in
            VIDuzenleView(kayit: kayit, accent: accent)
        }
        .alert("Silinsin mi?",
               isPresented: Binding(get: { silinecek != nil },
                                    set: { if !$0 { silinecek = nil } }),
               presenting: silinecek) { kayit in
            Button("Sil", role: .destructive) {
                oynatici.kayitSilindi(kayit.id)
                kutuphane.sil(kayit.id)
                silinecek = nil
            }
            Button("Vazgeç", role: .cancel) { silinecek = nil }
        } message: { kayit in
            Text(kayit.baslik)
        }
        .background(
            Color.clear
                .alert("Yeniden adlandır",
                       isPresented: Binding(get: { adDegisecek != nil },
                                            set: { if !$0 { adDegisecek = nil } })) {
                    TextField("Ad", text: $yeniAd)
                    Button("Kaydet") {
                        if let k = adDegisecek { kutuphane.adDegistir(k.id, yeni: yeniAd) }
                        adDegisecek = nil
                    }
                    Button("Vazgeç", role: .cancel) { adDegisecek = nil }
                }
        )
    }

    // MARK: - Satır
    private func satir(_ k: VIKayit, _ accent: Color) -> some View {
        HStack(spacing: 10) {
            ZStack(alignment: .bottomTrailing) {
                VIKapakGorunum(url: kutuphane.kapakURL(k))
                    .frame(width: 54, height: 72)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                Text(k.sureMetni)
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 2)
                    .background(Color.black.opacity(0.7))
                    .clipShape(Capsule())
                    .padding(3)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(k.baslik)
                    .font(.footnote.weight(.semibold))
                    .lineLimit(2)
                Text("\(k.platform) · \(k.kalite) · \(k.boyutMetni)")
                    .font(.caption2)
                    .foregroundColor(.gray)
                Text(k.eklenme.formatted(date: .abbreviated, time: .omitted))
                    .font(.caption2)
                    .foregroundColor(.gray)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if k.sabit {
                Image(systemName: "pin.fill")
                    .font(.caption)
                    .foregroundColor(accent)
            }

            Menu {
                Button {
                    kutuphane.sabitDegistir(k.id)
                } label: {
                    Label(k.sabit ? "Sabiti kaldır" : "Sabitle",
                          systemImage: k.sabit ? "pin.slash" : "pin")
                }
                Button { kutuphane.yukariTasi(k.id) } label: {
                    Label("Yukarı taşı", systemImage: "arrow.up")
                }
                Button { kutuphane.asagiTasi(k.id) } label: {
                    Label("Aşağı taşı", systemImage: "arrow.down")
                }
                Button {
                    duzenlenecek = k
                } label: {
                    Label("Düzenle", systemImage: "scissors")
                }
                Button {
                    yeniAd = k.baslik
                    adDegisecek = k
                } label: {
                    Label("Yeniden adlandır", systemImage: "pencil")
                }
                Button(role: .destructive) {
                    silinecek = k
                } label: {
                    Label("Sil", systemImage: "trash")
                }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.title3)
                    .foregroundColor(accent)
                    .padding(6)
            }
        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(hedefID == k.id ? accent.opacity(0.25) : Color.gray.opacity(0.1))
        )
        .contentShape(Rectangle())
        .onTapGesture {
            if let i = kutuphane.kayitlar.firstIndex(where: { $0.id == k.id }) {
                oynat(i)
            }
        }
        .draggable(k.id.uuidString)
        .dropDestination(for: String.self) { ogeler, _ in
            guard let ilk = ogeler.first else { return false }
            tasi(ilk, hedef: k)
            return true
        } isTargeted: { hedefte in
            hedefID = hedefte ? k.id : nil
        }
    }

    private func oynat(_ i: Int) {
        oynatici.baslat(liste: kutuphane.kayitlar, index: i)
        oynatici.tamEkran = true
    }

    private func tasi(_ kaynakID: String, hedef: VIKayit) {
        guard let uuid = UUID(uuidString: kaynakID),
              let k = kutuphane.kayitlar.firstIndex(where: { $0.id == uuid }),
              let h = kutuphane.kayitlar.firstIndex(where: { $0.id == hedef.id }),
              k != h else { return }
        withAnimation {
            kutuphane.tasi(from: IndexSet(integer: k), to: h > k ? h + 1 : h)
        }
    }
}
