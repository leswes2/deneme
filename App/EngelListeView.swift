// App/EngelListeView.swift
import SwiftUI
import CallKit
import UIKit

struct EngelListeView: View {
    @State private var yazilan: String = ""
    @State private var liste: [String] = EngelAyar.engelliListe
    @State private var hataGoster = false
    @State private var uzantiDurumu: String = "Kontrol ediliyor..."

    private let uzantiKimligi = "com.leswes.klavye.calldirectory"

    var body: some View {
        List {
            Section("Numara ekle") {
                TextField("05xx xxx xx xx veya +90...", text: $yazilan)
                    .keyboardType(.phonePad)
                Button("Ekle") { ekle() }
                    .disabled(yazilan.trimmingCharacters(in: .whitespaces).isEmpty)
            }

            Section("Engelli numaralar (\(liste.count))") {
                if liste.isEmpty {
                    Text("Liste boş")
                        .foregroundColor(.secondary)
                } else {
                    ForEach(liste, id: \.self) { numara in
                        Text(numara).textSelection(.enabled)
                    }
                    .onDelete { indeksler in
                        for i in indeksler { EngelAyar.sil(liste[i]) }
                        liste = EngelAyar.engelliListe
                        yenile()
                    }
                }
            }

            Section("Arama engelleme durumu") {
                Text(uzantiDurumu)
                Button("Durumu yenile") { durumuOku() }
            }

            Section("Bir kez yapılacak kurulum") {
                Text("1. Ayarlar > Telefon > Arama Engelleme ve Kimlik")
                Text("2. \"Klavye Arama Engelleme\" düğmesini aç")
            }

            Section("Nasıl çalışır") {
                Text("Listedeki numaradan arama gelirse telefon çalmaz. Arama kaydı Telefon > Son Aramalar'da görünür.")
                Text("Listedeki numaradan SMS gelirse Gereksiz klasörüne düşer. Mesajlar > Filtreler > Gereksiz'de görünür. SMS filtresi uzantısı açık olmalı.")
                Text("Sadece tam numara engellenir. Rehberdeki numaralarda engel atlanabilir. Engellenen arama veya SMS uygulamaya bildirilmez, bu yüzden burada kayıt yok.")
            }

            Section {
                Button("iPhone Ayarlar'ı aç") {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
            }
        }
        .navigationTitle("Numara engelleme")
        .navigationBarTitleDisplayMode(.inline)
        .alert("Geçersiz numara", isPresented: $hataGoster) {
            Button("Tamam", role: .cancel) {}
        } message: {
            Text("05xx xxx xx xx veya +90 ile başlayan tam numara yaz.")
        }
        .onAppear {
            liste = EngelAyar.engelliListe
            durumuOku()
        }
    }

    private func ekle() {
        if EngelAyar.ekle(yazilan) {
            yazilan = ""
            liste = EngelAyar.engelliListe
            yenile()
        } else {
            hataGoster = true
        }
    }

    private func yenile() {
        CXCallDirectoryManager.sharedInstance.reloadExtension(withIdentifier: uzantiKimligi) { hata in
            DispatchQueue.main.async {
                if let hata = hata {
                    uzantiDurumu = "Yenileme hatası: \(hata.localizedDescription)"
                } else {
                    durumuOku()
                }
            }
        }
    }

    private func durumuOku() {
        CXCallDirectoryManager.sharedInstance.getEnabledStatusForExtension(withIdentifier: uzantiKimligi) { durum, hata in
            DispatchQueue.main.async {
                if let hata = hata {
                    uzantiDurumu = "Durum okunamadı: \(hata.localizedDescription)"
                    return
                }
                switch durum {
                case .enabled: uzantiDurumu = "Açık"
                case .disabled: uzantiDurumu = "Kapalı. Yukarıdaki kurulumu yap."
                default: uzantiDurumu = "Bilinmiyor"
                }
            }
        }
    }
}
