// Sources/GX/GXView.swift
import SwiftUI
import UIKit

struct GXView: View {
    @StateObject private var rapor = GXRapor()
    @State private var eposta = ""
    @State private var calisiyor = false
    @State private var hataMetni: String? = nil
    @State private var jsonGoster = false
    @State private var kopyalandi = false
    @State private var modulSirasi: [String] = []

    var body: some View {
        NavigationStack {
            List {
                Section("Hedef") {
                    TextField("E-posta", text: $eposta)
                        .keyboardType(.emailAddress)
                        .textContentType(.emailAddress)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button {
                        Task { await sorgula() }
                    } label: {
                        HStack {
                            if calisiyor { ProgressView() }
                            Text(calisiyor ? "Çalışıyor…" : "Sorgula")
                        }
                    }
                    .disabled(calisiyor)
                    if let h = hataMetni {
                        Text(h).font(.footnote).foregroundStyle(.red)
                    }
                }

                Section("Google oturumu") {
                    GXOturumView()
                }

                if !modulSirasi.isEmpty {
                    Section("Modüller") {
                        ForEach(modulSirasi, id: \.self) { m in
                            HStack {
                                Text(m)
                                Spacer()
                                Text((rapor.durumlar[m] ?? .bekliyor).metin)
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                                    .multilineTextAlignment(.trailing)
                            }
                        }
                    }
                }

                let liste = rapor.sirali
                if !liste.isEmpty {
                    Section("Bulgular (\(liste.count))") {
                        ForEach(liste) { b in
                            satir(b)
                        }
                    }
                    Section("Çıktı") {
                        Button(kopyalandi ? "Kopyalandı" : "Kopyala (metin)") {
                            UIPasteboard.general.string = rapor.metin()
                            kopyalandi = true
                            Task {
                                try? await Task.sleep(nanoseconds: 2_000_000_000)
                                kopyalandi = false
                            }
                        }
                        Button("JSON göster") { jsonGoster = true }
                    }
                } else if !modulSirasi.isEmpty && !calisiyor {
                    Section {
                        Text("veri yok (hiçbir modül bulgu üretmedi)")
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("GX")
            .sheet(isPresented: $jsonGoster) {
                NavigationStack {
                    ScrollView {
                        Text(rapor.json())
                            .font(.system(.footnote, design: .monospaced))
                            .textSelection(.enabled)
                            .padding()
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .navigationTitle("JSON")
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .topBarLeading) {
                            Button("Kopyala") { UIPasteboard.general.string = rapor.json() }
                        }
                        ToolbarItem(placement: .topBarTrailing) {
                            Button("Kapat") { jsonGoster = false }
                        }
                    }
                }
            }
        }
    }

    // MARK: - Bulgu satırı

    @ViewBuilder
    private func satir(_ b: GXBulgu) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(b.tur.baslik)
                    .font(.caption.bold())
                Spacer()
                Text(b.guven.etiket)
                    .font(.caption2.bold())
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(renk(b.guven).opacity(0.2))
                    .foregroundStyle(renk(b.guven))
                    .clipShape(Capsule())
            }
            if b.tur == .foto, let u = URL(string: b.deger) {
                AsyncImage(url: u) { faz in
                    switch faz {
                    case .success(let img):
                        img.resizable().scaledToFit()
                            .frame(maxHeight: 220)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    case .failure:
                        Text("foto yüklenemedi").font(.footnote).foregroundStyle(.secondary)
                    default:
                        ProgressView()
                    }
                }
                Text(b.deger).font(.caption2).foregroundStyle(.secondary)
                    .lineLimit(2).textSelection(.enabled)
            } else {
                Text(b.deger).textSelection(.enabled)
            }
            Text("\(b.modul)" + (b.aciklama.isEmpty ? "" : " · \(b.aciklama)"))
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 2)
    }

    private func renk(_ g: GXGuven) -> Color {
        switch g {
        case .zayif: return .red
        case .orta: return .orange
        case .guclu: return .green
        }
    }

    // MARK: - Koordinatör

    private func sorgula() async {
        hataMetni = nil
        guard let temiz = GXGiris.epostaTemizle(eposta) else {
            hataMetni = "Geçersiz e-posta"
            return
        }
        calisiyor = true
        defer { calisiyor = false }

        let giris = GXGiris(eposta: temiz, gaiaID: nil)

        // 1. aşama: birbirinden bağımsız modüller (paralel)
        let paralel: [any GXModul] = [GXEposta(), GXGoogle()]
        // 2. aşama: Gaia ID'ye ihtiyaç duyanlar (sırayla)
        let sirali: [any GXModul] = [GXHarita()]
        // 3. aşama: tüm bulguları eşleştiren
        let esle = GXEsle()

        let adlar = (paralel + sirali).map { $0.ad } + [esle.ad]
        modulSirasi = adlar
        rapor.sifirla(giris, modulAdlari: adlar)

        await withTaskGroup(of: Void.self) { grup in
            for m in paralel {
                grup.addTask { await m.calistir(giris, rapor) }
            }
        }
        for m in sirali {
            await m.calistir(giris, rapor)
        }
        await esle.calistir(giris, rapor)
    }
}
