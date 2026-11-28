// App/SMSFiltreView.swift
import SwiftUI
import UIKit

struct SMSFiltreView: View {
    @State private var acik: Bool = EngelAyar.smsFiltreAcik

    var body: some View {
        List {
            Section {
                Toggle("Bilinmeyen SMS'leri Gereksiz'e at", isOn: $acik)
                    .onChange(of: acik) { _, yeni in
                        EngelAyar.smsFiltreAcik = yeni
                    }
            } footer: {
                Text(acik
                     ? "Açık: rehberinde olmayan numaralardan gelen tüm SMS'ler Gereksiz klasörüne düşer, bildirim çalmaz."
                     : "Kapalı: SMS'ler normal gelir. Sadece engelli numara listesindekiler Gereksiz'e düşer.")
            }

            Section("Nasıl çalışır") {
                Text("Mesajlar silinmez. Mesajlar uygulamasında Filtreler > Gereksiz'de durur.")
                Text("Sadece SMS ve MMS filtrelenir, iMessage filtrelenmez.")
                Text("Sadece rehberde olmayanlara uygulanır.")
                Text("Gerçek doğrulama kodları da Gereksiz'e düşer. Kod bekliyorsan Gereksiz klasörüne bak veya düğmeyi kapat.")
            }

            Section("Bir kez yapılacak kurulum") {
                Text("1. Ayarlar > Mesajlar > Bilinmeyen ve Gereksiz")
                Text("2. \"SMS Filtreleme\" bölümünden \"Klavye SMS Filtre\" seç")
                Text("3. Sonra buradan düğmeyi aç")
            }

            Section {
                Button("iPhone Ayarlar'ı aç") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
            }
        }
        .navigationTitle("SMS filtresi")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { acik = EngelAyar.smsFiltreAcik }
    }
}
