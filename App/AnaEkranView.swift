// App/AnaEkranView.swift
import SwiftUI

struct AnaEkranView: View {
    @StateObject private var model = AyarlarModel()

    var body: some View {
        TabView {
            DurumSekmesi(model: model)
                .tabItem { Label("Durum", systemImage: "checkmark.seal") }

            AyarlarListesi(model: model)
                .tabItem { Label("Ayarlar", systemImage: "slider.horizontal.3") }

            AraclarListesi()
                .tabItem { Label("Araçlar", systemImage: "wrench.and.screwdriver") }

            RehberView()
                .tabItem { Label("Rehber", systemImage: "book") }
        }
    }
}

// MARK: - Durum sekmesi (kurulum testi)

private struct DurumSekmesi: View {
    @ObservedObject var model: AyarlarModel

    var body: some View {
        NavigationStack {
            List {
                Section("Ortak klasör testi") {
                    Text(model.ortakKlasorDurumu)
                        .font(.callout)
                        .textSelection(.enabled)

                    HStack {
                        Text("Ayar dosyası kaydı")
                        Spacer()
                        Text(model.sonKayitBasarili ? "Başarılı" : "Başarısız")
                            .foregroundColor(model.sonKayitBasarili ? .green : .red)
                    }

                    Button("Testi yenile") {
                        model.yenidenYukle()
                        model.kaydet()
                    }
                }

                Section("Klavyeyi etkinleştirme") {
                    Text("1. Ayarlar > Genel > Klavye > Klavyeler > Yeni Klavye Ekle")
                    Text("2. Listeden Klavye'yi seç")
                    Text("3. Eklediğin klavyeye dokun ve \"Tam Erişime İzin Ver\" seçeneğini aç")
                }

                Section {
                    Button("iPhone Ayarlar'ı aç") {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            UIApplication.shared.open(url)
                        }
                    }
                }
            }
            .navigationTitle("Klavye")
        }
    }
}

// MARK: - Ayarlar listesi

private struct AyarlarListesi: View {
    @ObservedObject var model: AyarlarModel

    var body: some View {
        NavigationStack {
            List {
                NavigationLink("Tema ve renkler") { TemaView(model: model) }
                NavigationLink("Neon ve ölçüler") { OlculerView(model: model) }
                NavigationLink("Efekt, titreşim, ses") { EfektView(model: model) }
            }
            .navigationTitle("Ayarlar")
        }
    }
}

// MARK: - Araçlar listesi

private struct AraclarListesi: View {
    var body: some View {
        NavigationStack {
            List {
                NavigationLink("Başlatıcı") { BaslaticiView() }
                NavigationLink("Not defteri") { NotlarView() }
                NavigationLink("Pano geçmişi") { PanoView() }
                NavigationLink("Hızlı yazılar") { YakindaView(baslik: "Hızlı yazılar") }
                NavigationLink("Semboller") { SembolView() }
                NavigationLink("SMS filtresi") { SMSFiltreView() }
                NavigationLink("Numara engelleme") { EngelListeView() }
            }
            .navigationTitle("Araçlar")
        }
    }
}

// MARK: - Geçici sayfa (sonraki dosyalarda değişecek)

private struct YakindaView: View {
    let baslik: String

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "hammer")
                .font(.largeTitle)
                .foregroundColor(.secondary)
            Text("Bu ekran henüz yazılmadı")
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .navigationTitle(baslik)
        .navigationBarTitleDisplayMode(.inline)
    }
}
