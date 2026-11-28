// App/RehberView.swift
import SwiftUI

/// Rehber sekmesi: kurulum adımları ve Tam Erişim açıklaması.
struct RehberView: View {

    var body: some View {
        NavigationStack {
            List {
                Section(header: Text("1. Uygulamayı kurma")) {
                    AdimSatiri(
                        numara: 1,
                        metin: "IPA'yı SideStore ile kur. Uygulama kurulurken \"Keep app extensions - use main profile\" seçeneğini seç. \"Remove App Extensions\" seçilirse klavye hiç görünmez."
                    )
                    AdimSatiri(
                        numara: 2,
                        metin: "Klavye, LiveContainer içinde çalışmaz. SideStore ile doğrudan kurulmalı."
                    )
                    AdimSatiri(
                        numara: 3,
                        metin: "Ücretsiz Apple ID ile kurulan uygulamalar süre sonunda kapanır. SideStore'dan yenilemen gerekir."
                    )
                }

                Section(header: Text("2. Klavyeyi ekleme")) {
                    AdimSatiri(numara: 1, metin: "Ayarlar > Genel > Klavye > Klavyeler > Yeni Klavye Ekle")
                    AdimSatiri(numara: 2, metin: "Listeden \"Klavye\" seç")
                    AdimSatiri(numara: 3, metin: "Eklenen klavyeye dokun ve \"Tam Erişime İzin Ver\" seçeneğini aç")
                    AdimSatiri(numara: 4, metin: "Herhangi bir yazı alanında dünya simgesine basılı tutup bu klavyeyi seç")
                }

                Section(
                    header: Text("3. Tam Erişim neden gerekli?"),
                    footer: Text("Tam Erişim kapalıyken klavye çalışır ama aşağıdakiler çalışmaz.")
                ) {
                    MaddeSatiri(simge: "square.and.arrow.down", metin: "Ayarların, notların ve panonun uygulamayla klavye arasında paylaşılması")
                    MaddeSatiri(simge: "iphone.radiowaves.left.and.right", metin: "Titreşim")
                    MaddeSatiri(simge: "speaker.wave.2", metin: "Tuş sesi")
                }

                Section(header: Text("Sorun olursa")) {
                    AdimSatiri(numara: 1, metin: "Durum sekmesindeki \"Testi yenile\" düğmesine bas. Kayıt \"Başarısız\" ise Tam Erişim'in açık olduğunu kontrol et.")
                    AdimSatiri(numara: 2, metin: "Klavye listede yoksa uygulamayı SideStore'dan silip \"Keep app extensions\" seçeneğiyle yeniden kur.")
                }

                Section {
                    Button {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            UIApplication.shared.open(url)
                        }
                    } label: {
                        Label("iPhone Ayarlar'ı aç", systemImage: "gearshape")
                    }
                }
            }
            .navigationTitle("Kurulum Rehberi")
        }
    }
}

/// Numaralı adım satırı.
private struct AdimSatiri: View {

    let numara: Int
    let metin: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(numara)")
                .font(.footnote.bold())
                .foregroundColor(.white)
                .frame(width: 22, height: 22)
                .background(Circle().fill(Color.accentColor))
            Text(metin)
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 2)
    }
}

/// Simgeli madde satırı.
private struct MaddeSatiri: View {

    let simge: String
    let metin: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: simge)
                .frame(width: 22)
                .foregroundColor(.accentColor)
            Text(metin)
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 2)
    }
}
