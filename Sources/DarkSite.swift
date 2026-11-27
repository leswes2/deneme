// Sources/DarkSite.swift
import SwiftUI
import WebKit
import UIKit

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
    private var finished = false
    private var loaded = false

    init(onDone: @escaping (UIImage?, String) -> Void) {
        let cfg = WKWebViewConfiguration()
        cfg.websiteDataStore = WKWebsiteDataStore.nonPersistent()
        cfg.defaultWebpagePreferences.allowsContentJavaScript = false
        web = WKWebView(frame: CGRect(x: 0, y: 0, width: 390, height: 700), configuration: cfg)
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
        DispatchQueue.main.asyncAfter(deadline: .now() + 20) { [weak self] in self?.snap(timedOut: true) }
    }

    func cancel() {
        finished = true
        web.removeFromSuperview()
        if DSSiteSnapper.current === self { DSSiteSnapper.current = nil }
    }

    private func expandToFullPage() {
        if finished { return }
        let h = web.scrollView.contentSize.height
        let fullH = min(max(h, 700), 4000)
        web.frame = CGRect(x: 0, y: 0, width: 390, height: fullH)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in self?.snap(timedOut: false) }
    }

    private func snap(timedOut: Bool) {
        if finished { return }
        if timedOut && !loaded {
            cancel()
            onDone(nil, "Zaman aşımı (20 sn): sayfa yüklenemedi")
            return
        }
        finished = true
        let cfg = WKSnapshotConfiguration()
        cfg.rect = web.bounds
        cfg.snapshotWidth = 600
        web.takeSnapshot(with: cfg) { [weak self] img, err in
            guard let self = self else { return }
            let finalURL = self.web.url?.absoluteString ?? ""
            self.web.removeFromSuperview()
            if DSSiteSnapper.current === self { DSSiteSnapper.current = nil }
            if let img = img { self.onDone(img, finalURL) }
            else { self.onDone(nil, "Ekran görüntüsü alınamadı: \(err?.localizedDescription ?? "bilinmiyor")") }
        }
    }

    private func fail(_ e: Error) {
        if finished { return }
        if (e as NSError).code == NSURLErrorCancelled { return }
        cancel()
        onDone(nil, "Sayfa yüklenemedi: \(e.localizedDescription)")
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        loaded = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in self?.expandToFullPage() }
    }
    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) { fail(error) }
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) { fail(error) }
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
            let snap = DSSiteSnapper { img, info in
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
