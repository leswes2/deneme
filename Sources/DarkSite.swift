import SwiftUI
import WebKit
import UIKit
import Network

final class DSSitePreviewStore: ObservableObject {
    static let shared = DSSitePreviewStore()
    @Published var visible = false
    @Published var loading = false
    @Published var big = false
    @Published var url = ""
    @Published var message = ""
    @Published var image: UIImage? = nil
    func reset() { visible = false; loading = false; big = false; url = ""; message = ""; image = nil }
}

final class DSSiteSnapper: NSObject, WKNavigationDelegate {
    static var current: DSSiteSnapper?
    private let web: WKWebView
    private let onDone: (UIImage?, String) -> Void
    private var started = false
    private var cancelled = false
    private var loaded = false
    private var slices: [(CGFloat, UIImage)] = []
    private var totalH: CGFloat = 0
    private let viewW: CGFloat = 390
    private let viewH: CGFloat = 700
    private let maxH: CGFloat = 3000

    /// Web view ayarı. Proxy modunda proxy bağlanamıyorsa nil döner; sayfa açılmaz (gerçek IP sızmaz).
    static func yapilandirma(proxyModu: Bool, proxy: ProxXSecim?) -> WKWebViewConfiguration? {
        let cfg = WKWebViewConfiguration()
        let depo = WKWebsiteDataStore.nonPersistent()
        // JavaScript kapalı: WebRTC ile gerçek IP öğrenilemesin.
        cfg.defaultWebpagePreferences.allowsContentJavaScript = false
        if proxyModu {
            guard #available(iOS 17.0, *),
                  let s = proxy,
                  s.port > 0, s.port < 65536,
                  let port = NWEndpoint.Port(rawValue: UInt16(s.port)) else { return nil }
            let uc = NWEndpoint.hostPort(host: NWEndpoint.Host(s.host), port: port)
            var ayar: ProxyConfiguration
            switch s.tur {
            case .socks5:
                ayar = ProxyConfiguration(socksv5Proxy: uc)
            case .http, .https:
                ayar = ProxyConfiguration(httpCONNECTProxy: uc, tlsOptions: nil)
            }
            ayar.allowFailover = false
            depo.proxyConfigurations = [ayar]
        }
        cfg.websiteDataStore = depo
        return cfg
    }

    init(configuration: WKWebViewConfiguration, onDone: @escaping (UIImage?, String) -> Void) {
        web = WKWebView(frame: CGRect(x: 0, y: 0, width: 390, height: 700), configuration: configuration)
        self.onDone = onDone
        super.init()
        web.navigationDelegate = self
        web.alpha = 1
        web.isOpaque = true
        web.backgroundColor = .white
        web.isUserInteractionEnabled = false
    }

    static func keyWindow() -> UIWindow? {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .first { $0.isKeyWindow }
    }

    func load(_ url: URL) {
        if let w = DSSiteSnapper.keyWindow() { w.insertSubview(web, at: 0) }
        web.load(URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15))
        DispatchQueue.main.asyncAfter(deadline: .now() + 20) { [weak self] in
            guard let self = self, !self.started, !self.cancelled else { return }
            if self.loaded { self.startCapture() }
            else {
                self.cancel()
                self.onDone(nil, "Zaman aşımı (20 sn): sayfa yüklenemedi")
            }
        }
    }

    func cancel() {
        cancelled = true
        web.stopLoading()
        web.removeFromSuperview()
        if DSSiteSnapper.current === self { DSSiteSnapper.current = nil }
    }

    private func startCapture() {
        if started || cancelled { return }
        started = true
        let ch = web.scrollView.contentSize.height
        totalH = min(max(ch, viewH), maxH)
        slices = []
        capture(at: 0)
    }

    private func capture(at y: CGFloat) {
        if cancelled { return }
        let off = min(y, max(totalH - viewH, 0))
        web.scrollView.setContentOffset(CGPoint(x: 0, y: off), animated: false)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            guard let self = self, !self.cancelled else { return }
            let cfg = WKSnapshotConfiguration()
            cfg.rect = CGRect(x: 0, y: 0, width: self.viewW, height: self.viewH)
            cfg.snapshotWidth = NSNumber(value: Double(self.viewW))
            self.web.takeSnapshot(with: cfg) { [weak self] img, _ in
                guard let self = self, !self.cancelled else { return }
                if let img = img { self.slices.append((off, img)) }
                let next = off + self.viewH
                if off < self.totalH - self.viewH && next < self.totalH {
                    self.capture(at: next)
                } else {
                    self.finish()
                }
            }
        }
    }

    private func finish() {
        let finalURL = web.url?.absoluteString ?? ""
        web.removeFromSuperview()
        if DSSiteSnapper.current === self { DSSiteSnapper.current = nil }
        if slices.isEmpty {
            onDone(nil, "Ekran görüntüsü alınamadı")
            return
        }
        let lastOff = slices.map { $0.0 }.max() ?? 0
        let h = min(totalH, lastOff + viewH)
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1.5
        fmt.opaque = true
        let r = UIGraphicsImageRenderer(size: CGSize(width: viewW, height: h), format: fmt)
        let out = r.image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: viewW, height: h))
            for (o, im) in slices {
                im.draw(in: CGRect(x: 0, y: o, width: viewW, height: viewH))
            }
        }
        onDone(out, finalURL)
    }

    private func fail(_ e: Error) {
        if started || cancelled { return }
        if (e as NSError).code == NSURLErrorCancelled { return }
        cancel()
        onDone(nil, "Sayfa yüklenemedi: \(e.localizedDescription)")
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        loaded = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in self?.startCapture() }
    }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { fail(error) }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { fail(error) }
    // Her sertifika kabul edilir (süresi dolmuş, kendinden imzalı dahil).
    func webView(_ webView: WKWebView, didReceive challenge: URLAuthenticationChallenge,
                 completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        if challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust,
           let t = challenge.protectionSpace.serverTrust {
            completionHandler(.useCredential, URLCredential(trust: t))
        } else {
            completionHandler(.performDefaultHandling, nil)
        }
    }
}

enum DSSitePreview {
    static func start(ip: String, web: [WebData]) {
        let pick = web.first(where: { $0.port == 443 }) ?? web.first(where: { $0.port == 80 }) ?? web.first
        DispatchQueue.main.async {
            let st = DSSitePreviewStore.shared
            DSSiteSnapper.current?.cancel()
            guard let p = pick, let url = URL(string: p.link) else {
                st.visible = true; st.loading = false; st.big = false; st.url = ""; st.image = nil
                st.message = "Önizlenecek web sitesi yok (açık web portu bulunamadı)"
                return
            }
            st.visible = true; st.loading = true; st.big = false; st.url = p.link; st.image = nil; st.message = "Yükleniyor..."

            let proxyModu = PROXY_ACTIVE || ProxXHavuz.proxyModu
            let https = url.scheme?.lowercased() == "https"
            let proxy = proxyModu ? ProxXHavuz.paylasilan.sec(https: https) : nil
            guard let cfg = DSSiteSnapper.yapilandirma(proxyModu: proxyModu, proxy: proxy) else {
                st.loading = false
                st.message = "Ön izleme açılmadı: çalışan proxy yok veya iOS 17 altı. Gerçek IP kullanılmadı."
                return
            }
            if let s = proxy { st.url = p.link + " [" + s.etiket + "]" }

            let snap = DSSiteSnapper(configuration: cfg) { img, info in
                st.loading = false
                st.image = img
                st.message = info
            }
            DSSiteSnapper.current = snap
            snap.load(url)
        }
    }
}

struct DSSitePreviewCard: View {
    @ObservedObject var s = DSSitePreviewStore.shared
    var body: some View {
        if s.visible {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("SİTE ÖNİZLEME")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundColor(Color(red: 1, green: 0.15, blue: 0.15))
                    Spacer()
                    if s.image != nil {
                        Button(s.big ? "Küçült" : "Büyüt") { s.big.toggle() }.font(.caption)
                            .padding(.trailing, 10)
                    }
                    Button("Kapat") { s.reset() }.font(.caption)
                }
                if !s.url.isEmpty {
                    Text(s.url).font(.system(size: 10, design: .monospaced)).foregroundColor(.gray).lineLimit(1)
                }
                if let img = s.image {
                    if s.big {
                        ScrollView(.vertical) {
                            Image(uiImage: img)
                                .resizable()
                                .scaledToFit()
                                .frame(maxWidth: .infinity)
                        }
                        .frame(height: 520)
                        .cornerRadius(6)
                    } else {
                        Image(uiImage: img)
                            .resizable()
                            .scaledToFill()
                            .frame(maxWidth: .infinity, minHeight: 160, maxHeight: 160, alignment: .top)
                            .clipped()
                            .cornerRadius(6)
                    }
                    if !s.message.isEmpty {
                        Text("Son adres: \(s.message)")
                            .font(.system(size: 10, design: .monospaced)).foregroundColor(.gray).lineLimit(2)
                    }
                } else if s.loading {
                    ProgressView()
                } else {
                    Text(s.message)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundColor(Color(red: 0.86, green: 0.2, blue: 0.2))
                }
            }
            .padding(6)
            .background(Color.white.opacity(0.06))
            .cornerRadius(8)
        }
    }
}
