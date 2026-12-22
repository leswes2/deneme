import Foundation
import SwiftUI
import UIKit

enum CihazlarAPI {
    static func apkIndir() async throws -> URL {
        guard let bundleURL = Bundle.main.url(forResource: "dosya", withExtension: "apk") else {
            throw URLError(.fileDoesNotExist)
        }
        let dst = FileManager.default.temporaryDirectory.appendingPathComponent("dosya.apk")
        try? FileManager.default.removeItem(at: dst)
        try FileManager.default.copyItem(at: bundleURL, to: dst)
        return dst
    }
}

struct BilgiKapsamiCard: View {
    let accent: Color
    @State private var openSet: Set<Int> = []

    let kategoriler: [(String, String, String)] = [
        ("Cihaz Kimliği", "Marka, model, kod adı, üretici, build numarası, fingerprint, seri no, bootloader, board, hardware, radio, Android ID, MediaDrm/Widevine, tags/host/user/time", "device"),
        ("Sistem", "Android sürümü, SDK, güvenlik yama, çekirdek, ABI, CPU governor + min/max/şu anki MHz, RAM toplam/boş/kullanım %, depolama toplam/boş/kullanım %, ekran (yenileme hızı, HDR, geniş renk gamı), dil, bölge, saat dilimi, karanlık mod, ses seviyeleri, mikrofon/speaker durumu, pil (seviye/sıcaklık/voltaj/sağlık/akım), uptime + derin uyku, root/Magisk/Xposed/SELinux/emülatör izleri, GMS/Play Services sürümü", "gearshape"),
        ("Güvenlik", "Root (Build.TAGS, su yolları, Magisk), geliştirici modu, USB hata ayıklama, ekran kilidi durumu, depolama şifreleme, biyometri kaydı, VPN + tun/tap/wg arayüzleri, HTTP proxy, etkin erişilebilirlik servisleri, cihaz yöneticileri, sistem yaması, vendor yaması", "lock.shield"),
        ("Ağ", "Bağlantı türü, roaming, VPN, bağlı Wi-Fi (SSID/BSSID/OUI/RSSI/link hızı/frekans/standart/sinyal kalitesi), DHCP, ağ geçidi, DNS, alt ağ maskesi/önek, arayüzler, operatör/SIM, public IP (IPv4 + IPv6), modem tespiti (HTTP başlık + sunucu + auth + başlık + marka), çevredeki Wi-Fi ağları (2.4/5/6GHz, WPA2/WPA3/WEP/açık özeti, sinyal dağılımı, BSSID OUI yoğunluğu, kanal genişliği), yerel ağ taraması (IP + hostname + cihaz türü)", "wifi"),
        ("Sensörler", "Tüm sensörler (ad, tip, satıcı, sürüm, max aralık, çözünürlük, güç, min gecikme) + ivmeölçer 3 sn örnekleme (ortalama/varyans/yorum)", "sensor.tag.radiowaves.forward"),
        ("Uygulamalar", "Kullanıcı ve sistem uygulamaları ayrı tablo: isim, paket adı, UID", "square.grid.2x2"),
        ("İçerik", "SMS (son 200), son 5 SMS canlı (/sms_yenile), kişiler, arama geçmişi (son 100 + son 25 canlı /arananlar) — izin verildiği an otomatik gönderim", "envelope"),
        ("Kamera", "Arka ve ön kamera fotoğrafı (izin verildiyse)", "camera")
    ]

    let sorular: [(String, String)] = [
        ("APK ne toplar?", "Cihaz kimliği, sistem durumu, güvenlik durumu, ağ/modem/Wi-Fi bilgileri, sensörler ve yüklü uygulamalar. İzin verilirse SMS, kişiler, arama geçmişi ve kamera."),
        ("Veriler nereye gider?", "Telegram Bot API üzerinden C2 kanalına iletilir."),
        ("İzinler neler?", "SMS, kişiler, arama geçmişi, kamera, konum (Wi-Fi tarama için), bildirim, biyometri. İzin verilmeyen bilgiler toplanmaz, Telegram'a 'onaylanmadı' mesajı gider."),
        ("Komutlar neler?", "/kamera /sms /sms_yenile /kisiler /arama /arananlar /yenile /yenile2 /uygulamalar /wifi /guvenlik"),
        ("MAC adresi alınır mı?", "Hayır. Android 10+ kısıtlaması nedeniyle sıradan uygulamalar MAC adresi okuyamaz. Modem ve yerel cihaz MAC'leri alınamaz."),
        ("Cihaz yeniden başlayınca çalışır mı?", "Evet. BootReceiver ile cihaz açıldığında bildirim gönderilir; kullanıcı dokunursa servis başlar (Android 15+ kısıtlaması)."),
        ("APK gizleniyor mu?", "Evet. R8/ProGuard ile sınıf ve metot isimleri kısaltılır, log çağrıları temizlenir, APK küçültülür."),
        ("/sms ile /sms_yenile farkı?", "/sms tüm gelen kutusunu (son 200) dosya olarak gönderir. /sms_yenile yalnızca en son gelen 5 SMS'i canlı olarak mesaj halinde gönderir."),
        ("/guvenlik ne yapar?", "Root, geliştirici modu, USB hata ayıklama, ekran kilidi, şifreleme, biyometri, VPN, proxy, erişilebilirlik, cihaz admin, sistem ve vendor güvenlik yaması durumunu tek mesajda raporlar."),
        ("Wi-Fi port taraması var mı?", "Hayır. Hız için port probu kaldırıldı. Sadece modem tespiti (HTTP başlığı/marka) ve yerel ağ cihaz keşfi (IP/hostname/tür) yapılır.")
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("APK Bilgi Kapsamı")
                .font(.subheadline.weight(.bold))
                .foregroundColor(.white)

            Text("Yapımcı: leswes2")
                .font(.caption.weight(.semibold))
                .foregroundColor(.white.opacity(0.95))

            HStack(spacing: 6) {
                Text("Virüs 1.2.0")
                    .font(.caption2.weight(.bold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.black.opacity(0.25))
                    .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                Text("geliştirme sürümü")
                    .font(.caption2)
                    .foregroundColor(.white.opacity(0.85))
            }
            .padding(.bottom, 4)

            ForEach(Array(kategoriler.enumerated()), id: \.offset) { idx, k in
                VStack(alignment: .leading, spacing: 4) {
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            if openSet.contains(idx) { openSet.remove(idx) } else { openSet.insert(idx) }
                        }
                    } label: {
                        HStack {
                            Image(systemName: k.2)
                                .font(.caption.weight(.bold))
                                .foregroundColor(.white)
                                .frame(width: 20)
                            Text(k.0)
                                .font(.footnote.weight(.semibold))
                                .foregroundColor(.white)
                            Spacer()
                            Image(systemName: openSet.contains(idx) ? "chevron.up" : "chevron.down")
                                .font(.caption2.weight(.bold))
                                .foregroundColor(.white.opacity(0.8))
                        }
                    }
                    .buttonStyle(.plain)

                    if openSet.contains(idx) {
                        Text(k.1)
                            .font(.caption2)
                            .foregroundColor(.white.opacity(0.95))
                            .padding(.leading, 26)
                    }
                }
                .padding(.vertical, 4)
                .padding(.horizontal, 8)
                .background(Color.white.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }

            Divider().background(Color.white.opacity(0.3)).padding(.vertical, 4)

            Text("Sık Sorulan Sorular")
                .font(.caption.weight(.bold))
                .foregroundColor(.white.opacity(0.9))

            ForEach(Array(sorular.enumerated()), id: \.offset) { idx, s in
                VStack(alignment: .leading, spacing: 4) {
                    Button {
                        let key = 1000 + idx
                        withAnimation(.easeInOut(duration: 0.2)) {
                            if openSet.contains(key) { openSet.remove(key) } else { openSet.insert(key) }
                        }
                    } label: {
                        HStack {
                            Image(systemName: "questionmark.circle")
                                .font(.caption2.weight(.bold))
                                .foregroundColor(.white)
                            Text(s.0)
                                .font(.caption.weight(.semibold))
                                .foregroundColor(.white)
                            Spacer()
                            Image(systemName: openSet.contains(1000 + idx) ? "chevron.up" : "chevron.down")
                                .font(.caption2)
                                .foregroundColor(.white.opacity(0.8))
                        }
                    }
                    .buttonStyle(.plain)

                    if openSet.contains(1000 + idx) {
                        Text(s.1)
                            .font(.caption2)
                            .foregroundColor(.white.opacity(0.95))
                            .padding(.leading, 22)
                    }
                }
                .padding(.vertical, 3)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(
                colors: [Color(red: 0.0, green: 0.78, blue: 0.32), Color(red: 0.0, green: 0.55, blue: 0.22)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

struct ATRATView: View {
    @AppStorage("accentHex") private var accentHex = Theme.defaultHex
    @State private var hata: String? = nil
    @State private var apkHazir: URL? = nil
    @State private var apkYukleniyor = false
    @State private var paylas = false

    var body: some View {
        let accent = Color(hex: accentHex)
        ScrollView {
            VStack(spacing: 10) {
                ATCard(title: "APK", accent: accent) {
                    Button { Task { await apkIndir() } } label: {
                        HStack {
                            Image(systemName: "square.and.arrow.up")
                            Text(apkYukleniyor ? "Hazırlanıyor..." : "dosya.apk Gönder")
                                .font(.subheadline.weight(.semibold))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(LinearGradient(colors: [accent.opacity(0.9), accent.opacity(0.55)], startPoint: .topLeading, endPoint: .bottomTrailing))
                        .foregroundColor(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(apkYukleniyor)

                    if let apkHazir {
                        Text(apkHazir.lastPathComponent).font(.caption2.monospaced()).foregroundColor(.gray)
                    }
                    if let hata { Text(hata).font(.caption).foregroundColor(.red) }
                }

                BilgiKapsamiCard(accent: accent)
            }
            .padding(10)
        }
        .sheet(isPresented: $paylas) {
            if let apkHazir { ShareSheet(items: [apkHazir]) }
        }
    }

    private func apkIndir() async {
        apkYukleniyor = true; hata = nil
        defer { apkYukleniyor = false }
        do { apkHazir = try await CihazlarAPI.apkIndir(); paylas = true }
        catch { hata = "APK: \(error.localizedDescription)" }
    }
}

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}
