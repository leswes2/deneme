// Sources/GX/GXOturum.swift
import SwiftUI
import WebKit
import Security
import CryptoKit

// Google yardımcı hesap oturumu: WebView girişi, çerezler Keychain'de

struct GXCerez: Codable {
    var ad: String
    var deger: String
    var alan: String
    var yol: String
    var guvenli: Bool
    var bitis: Date?

    init(_ c: HTTPCookie) {
        ad = c.name
        deger = c.value
        alan = c.domain
        yol = c.path
        guvenli = c.isSecure
        bitis = c.expiresDate
    }

    var gecerli: Bool {
        if let b = bitis { return b > Date() }
        return true
    }
}

// MARK: - Keychain

enum GXKasa {
    private static let servis = "GX"
    private static let hesap = "oturum"

    static func yaz(_ veri: Data) -> Bool {
        let sorgu: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: servis,
            kSecAttrAccount as String: hesap
        ]
        SecItemDelete(sorgu as CFDictionary)
        var ekle = sorgu
        ekle[kSecValueData as String] = veri
        ekle[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(ekle as CFDictionary, nil) == errSecSuccess
    }

    static func oku() -> Data? {
        let sorgu: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: servis,
            kSecAttrAccount as String: hesap,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var sonuc: AnyObject?
        if SecItemCopyMatching(sorgu as CFDictionary, &sonuc) == errSecSuccess {
            return sonuc as? Data
        }
        return nil
    }

    static func sil() {
        let sorgu: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: servis,
            kSecAttrAccount as String: hesap
        ]
        SecItemDelete(sorgu as CFDictionary)
    }
}

// MARK: - Oturum

@MainActor
final class GXOturum: ObservableObject {
    static let shared = GXOturum()

    @Published private(set) var girisVar = false
    @Published private(set) var cerezSayisi = 0
    @Published private(set) var mesaj = ""

    private init() { yenile() }

    // Modüller ana iş parçacığı dışından da okuyabilsin diye statik ve bağımsız

    nonisolated static func cerezler() -> [GXCerez] {
        guard let d = GXKasa.oku(),
              let liste = try? JSONDecoder().decode([GXCerez].self, from: d) else { return [] }
        return liste.filter { $0.gecerli }
    }

    nonisolated static func deger(_ ad: String) -> String? {
        cerezler().first(where: { $0.ad == ad })?.deger
    }

    nonisolated static func sapisid() -> String? {
        deger("SAPISID") ?? deger("__Secure-3PAPISID") ?? deger("__Secure-1PAPISID")
    }

    nonisolated static func oturumAcik() -> Bool {
        sapisid() != nil && (deger("SID") != nil || deger("__Secure-3PSID") != nil || deger("__Secure-1PSID") != nil)
    }

    /// İstek için Cookie başlığı (sadece ilgili alan adının çerezleri)
    nonisolated static func cerezBasligi(alan: String) -> String {
        cerezler()
            .filter { c in
                let a = c.alan.hasPrefix(".") ? String(c.alan.dropFirst()) : c.alan
                return alan == a || alan.hasSuffix("." + a)
            }
            .map { $0.ad + "=" + $0.deger }
            .joined(separator: "; ")
    }

    /// Google iç API'leri için Authorization değeri
    nonisolated static func sapisidHash(origin: String) -> String? {
        guard let s = sapisid() else { return nil }
        let t = Int(Date().timeIntervalSince1970)
        let girdi = "\(t) \(s) \(origin)"
        let h = Insecure.SHA1.hash(data: Data(girdi.utf8)).map { String(format: "%02x", $0) }.joined()
        return "SAPISIDHASH \(t)_\(h)"
    }

    func yenile() {
        let l = GXOturum.cerezler()
        cerezSayisi = l.count
        girisVar = GXOturum.oturumAcik()
    }

    func kaydet(_ cerezler: [HTTPCookie]) {
        let ilgili = cerezler.filter {
            let a = $0.domain.lowercased()
            return a.contains("google.") || a.contains("youtube.com")
        }
        let liste = ilgili.map { GXCerez($0) }
        guard !liste.isEmpty, let veri = try? JSONEncoder().encode(liste) else {
            mesaj = "veri yok (çerez alınamadı)"
            return
        }
        if GXKasa.yaz(veri) {
            mesaj = ""
        } else {
            mesaj = "hata (Keychain'e yazılamadı)"
        }
        yenile()
    }

    func cikis() {
        GXKasa.sil()
        let depo = WKWebsiteDataStore.default()
        depo.fetchDataRecords(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes()) { kayitlar in
            let google = kayitlar.filter {
                $0.displayName.contains("google") || $0.displayName.contains("youtube")
            }
            depo.removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), for: google) {}
        }
        mesaj = ""
        yenile()
    }
}

// MARK: - Giriş WebView

struct GXGirisWebView: UIViewRepresentable {
    let bitince: ([HTTPCookie]) -> Void

    func makeCoordinator() -> Koordinator { Koordinator(bitince) }

    func makeUIView(context: Context) -> WKWebView {
        let ayar = WKWebViewConfiguration()
        ayar.websiteDataStore = WKWebsiteDataStore.default()
        let w = WKWebView(frame: .zero, configuration: ayar)
        w.customUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_5 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.5 Mobile/15E148 Safari/604.1"
        w.navigationDelegate = context.coordinator
        if let url = URL(string: "https://accounts.google.com/ServiceLogin?continue=https%3A%2F%2Fmyaccount.google.com%2F") {
            w.load(URLRequest(url: url))
        }
        return w
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    final class Koordinator: NSObject, WKNavigationDelegate {
        let bitince: ([HTTPCookie]) -> Void
        private var gonderildi = false

        init(_ b: @escaping ([HTTPCookie]) -> Void) { bitince = b }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            guard !gonderildi, let host = webView.url?.host, host.contains("myaccount.google.com") else { return }
            webView.configuration.websiteDataStore.httpCookieStore.getAllCookies { [weak self] cerezler in
                guard let self = self else { return }
                let var1 = cerezler.contains { $0.name == "SAPISID" || $0.name == "__Secure-3PAPISID" }
                if var1 && !self.gonderildi {
                    self.gonderildi = true
                    DispatchQueue.main.async { self.bitince(cerezler) }
                }
            }
        }
    }
}

// MARK: - Ekran

struct GXOturumView: View {
    @StateObject private var oturum = GXOturum.shared
    @State private var girisAcik = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Google oturumu").font(.title3).bold()
            Text("Sadece yardımcı hesapla giriş yap, ana hesabınla değil.")
                .font(.footnote).foregroundColor(.secondary)

            HStack {
                Circle().fill(oturum.girisVar ? Color.green : Color.red).frame(width: 10, height: 10)
                Text(oturum.girisVar ? "Oturum açık (\(oturum.cerezSayisi) çerez)" : "Oturum yok")
            }

            if !oturum.mesaj.isEmpty {
                Text(oturum.mesaj).foregroundColor(.red).font(.footnote)
            }

            Button(action: { girisAcik = true }) {
                Text(oturum.girisVar ? "Yeniden giriş yap" : "Google ile giriş yap")
                    .frame(maxWidth: .infinity).padding(10)
                    .background(Color.blue).foregroundColor(.white).cornerRadius(10)
            }

            if oturum.girisVar {
                Button(action: { oturum.cikis() }) {
                    Text("Çıkış yap ve çerezleri sil")
                        .frame(maxWidth: .infinity).padding(10)
                        .background(Color.red.opacity(0.85)).foregroundColor(.white).cornerRadius(10)
                }
            }
            Text("Çerezler Keychain'de durur, sadece bu cihazda kalır.")
                .font(.caption2).foregroundColor(.secondary)
        }
        .padding()
        .sheet(isPresented: $girisAcik) {
            NavigationView {
                GXGirisWebView { cerezler in
                    oturum.kaydet(cerezler)
                    girisAcik = false
                }
                .navigationBarTitle("Google girişi", displayMode: .inline)
                .navigationBarItems(trailing: Button("Kapat") { girisAcik = false })
            }
        }
    }
}
