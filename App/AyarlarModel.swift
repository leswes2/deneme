// App/AyarlarModel.swift
import SwiftUI

/// Ayar ekranlarının ortak kullandığı model.
/// Bir ayar değişince otomatik olarak ortak klasördeki settings.json dosyasına yazılır.
final class AyarlarModel: ObservableObject {

    @Published var settings: KeyboardSettings {
        didSet {
            guard !yukleniyor else { return }
            kaydet()
        }
    }

    /// Son kayıt başarılı oldu mu. Ortak klasör yoksa false olur.
    @Published private(set) var sonKayitBasarili: Bool = true

    private var yukleniyor = false

    init() {
        settings = SettingsStore.load()
    }

    /// Ayarları dosyaya yazar.
    func kaydet() {
        var temiz = settings
        temiz.clamp()
        sonKayitBasarili = SettingsStore.save(temiz)
    }

    /// Dosyadaki ayarları yeniden okur.
    func yenidenYukle() {
        yukleniyor = true
        settings = SettingsStore.load()
        yukleniyor = false
    }

    /// Kurulum testi satırı için ortak klasör durumu.
    var ortakKlasorDurumu: String {
        AppGroup.statusText
    }
}
