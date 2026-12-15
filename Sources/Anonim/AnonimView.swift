import SwiftUI
import AVFoundation
import CoreLocation
import Photos
import CoreBluetooth

struct AnonimView: View {
    @Environment(\.scenePhase) private var phase
    @State private var saglayici: DNSSaglayici = .adguard
    @State private var kimlik = ""
    @State private var dosya: URL?
    @State private var hata: String?
    @State private var izinler: [(String, String)] = []

    var body: some View {
        NavigationStack {
            Form {
                Section("DNS profili") {
                    Picker("Sağlayıcı", selection: $saglayici) {
                        ForEach(DNSSaglayici.allCases) { s in
                            Text(s.ad).tag(s)
                        }
                    }
                    Text(saglayici.aciklama)
                        .font(.footnote)
                        .foregroundColor(.secondary)
                    if saglayici.kimlikGerekli {
                        TextField("NextDNS yapılandırma kimliği", text: $kimlik)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    }
                    Button("Profili oluştur") { olustur() }
                    if let dosya {
                        ShareLink(item: dosya) {
                            Label("Profili paylaş / kaydet", systemImage: "square.and.arrow.up")
                        }
                    }
                    if let hata {
                        Text(hata)
                            .font(.footnote)
                            .foregroundColor(.red)
                    }
                }

                Section("Kurulum adımları") {
                    Text("1. Profili oluştur, paylaş menüsünden Dosyalar'a kaydet (ya da AirDrop / Safari ile aç).")
                    Text("2. Ayarlar > Genel > VPN ve Aygıt Yönetimi > profili yükle.")
                    Text("3. Ayarlar > Genel > VPN, DNS ve Aygıt Yönetimi > DNS > DarkTools DNS'i seç.")
                    Text("Bu yalnızca alan adı sorgularını şifreler. IP adresin ve bağlandığın sunucuların IP'leri modemde görünmeye devam eder.")
                        .font(.footnote)
                        .foregroundColor(.secondary)
                }

                Section("Bu uygulamanın izinleri") {
                    ForEach(izinler, id: \.0) { satir in
                        HStack {
                            Text(satir.0)
                            Spacer()
                            Text(satir.1).foregroundColor(.secondary)
                        }
                    }
                    Button("iOS Ayarları'nı aç") { ayarlariAc() }
                }
            }
            .navigationTitle("Anonim")
            .onAppear { izinleriYenile() }
            .onChange(of: phase) { p in
                if p == .active { izinleriYenile() }
            }
            .onChange(of: saglayici) { _ in
                dosya = nil
                hata = nil
            }
        }
    }

    private func olustur() {
        hata = nil
        dosya = nil
        do {
            dosya = try DNSProfilUretici.dosyaYaz(saglayici: saglayici, kimlik: kimlik)
        } catch {
            hata = error.localizedDescription
        }
    }

    private func ayarlariAc() {
        guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
        UIApplication.shared.open(url)
    }

    private func izinleriYenile() {
        var l: [(String, String)] = []
        l.append(("Kamera", kameraDurumu()))
        l.append(("Konum", konumDurumu()))
        l.append(("Fotoğraflar", fotoDurumu()))
        l.append(("Bluetooth", bluetoothDurumu()))
        izinler = l
    }

    private func kameraDurumu() -> String {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .notDetermined: return "Sorulmadı"
        case .restricted: return "Kısıtlı"
        case .denied: return "Reddedildi"
        case .authorized: return "İzin verildi"
        @unknown default: return "Bilinmiyor"
        }
    }

    private func konumDurumu() -> String {
        switch CLLocationManager().authorizationStatus {
        case .notDetermined: return "Sorulmadı"
        case .restricted: return "Kısıtlı"
        case .denied: return "Reddedildi"
        case .authorizedAlways: return "Her zaman"
        case .authorizedWhenInUse: return "Kullanırken"
        @unknown default: return "Bilinmiyor"
        }
    }

    private func fotoDurumu() -> String {
        switch PHPhotoLibrary.authorizationStatus(for: .readWrite) {
        case .notDetermined: return "Sorulmadı"
        case .restricted: return "Kısıtlı"
        case .denied: return "Reddedildi"
        case .authorized: return "Tam erişim"
        case .limited: return "Sınırlı"
        @unknown default: return "Bilinmiyor"
        }
    }

    private func bluetoothDurumu() -> String {
        switch CBCentralManager.authorization {
        case .notDetermined: return "Sorulmadı"
        case .restricted: return "Kısıtlı"
        case .denied: return "Reddedildi"
        case .allowedAlways: return "İzin verildi"
        @unknown default: return "Bilinmiyor"
        }
    }
}
