import SwiftUI
import WebKit

@MainActor final class TTWeb: NSObject, ObservableObject, WKNavigationDelegate {
    @Published var captcha = false
    private(set) var webView: WKWebView?
    private var netError: String?

    private let agent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15"

    private let script = """
    (function(){
      var s = document.getElementById('__UNIVERSAL_DATA_FOR_REHYDRATION__');
      var t = s ? s.textContent : '';
      if (t.indexOf('webapp.user-detail') > -1) return 'D' + t;
      if (document.querySelector('#captcha-verify-container-main-page, .captcha-verify-container, .captcha_verify_container, #captcha_container')) return 'C';
      return '';
    })()
    """

    func html(_ url: String) async throws -> String {
        do { return try await load(url) }
        catch TTError.parse { return try await load(url) }
    }

    private func load(_ url: String) async throws -> String {
        guard let u = URL(string: url) else { throw TTError.parse }
        let cfg = WKWebViewConfiguration()
        cfg.websiteDataStore = .default()
        cfg.mediaTypesRequiringUserActionForPlayback = .all
        cfg.allowsInlineMediaPlayback = true
        cfg.defaultWebpagePreferences.preferredContentMode = .desktop

        let w = WKWebView(frame: CGRect(x: 0, y: 0, width: 390, height: 700), configuration: cfg)
        w.customUserAgent = agent
        w.navigationDelegate = self
        w.alpha = 0.01
        w.isUserInteractionEnabled = false
        let window = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .first { $0.isKeyWindow }
        window?.insertSubview(w, at: 0)

        webView = w
        netError = nil
        defer {
            w.stopLoading()
            w.removeFromSuperview()
            webView = nil
            captcha = false
        }
        w.load(URLRequest(url: u, timeoutInterval: 20))

        var deadline = Date().addingTimeInterval(20)
        var asked = false
        while Date() < deadline {
            try await Task.sleep(nanoseconds: 500_000_000)
            if let e = netError { throw TTError.net(e) }
            let r = (try? await w.evaluateJavaScript(script)) as? String ?? ""
            if r.hasPrefix("D") {
                return "<script id=\"__UNIVERSAL_DATA_FOR_REHYDRATION__\">" + String(r.dropFirst()) + "</script>"
            }
            if asked && !captcha { throw TTError.captcha }
            if r == "C" && !asked {
                asked = true
                captcha = true
                deadline = Date().addingTimeInterval(90)
            }
        }
        if asked { throw TTError.captcha }
        throw TTError.parse
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        if (error as NSError).code != NSURLErrorCancelled { netError = error.localizedDescription }
    }
}

struct TTCaptchaView: UIViewRepresentable {
    let webView: WKWebView

    func makeUIView(context: Context) -> UIView {
        let box = UIView()
        webView.removeFromSuperview()
        webView.alpha = 1
        webView.isUserInteractionEnabled = true
        webView.frame = box.bounds
        webView.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        box.addSubview(webView)
        return box
    }

    func updateUIView(_ uiView: UIView, context: Context) {}
}
