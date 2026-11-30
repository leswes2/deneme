// Sources/XSSWebViewVerifier.swift
import Foundation
import WebKit
import UIKit

/// Payload'ın yanıt gövdesinde görünmesi tek başına "çalıştı" anlamına gelmez.
/// Bu sınıf, gerçek bir WKWebView içinde sayfayı açar ve window.alert/confirm/prompt
/// gerçekten tetiklenirse bunu yakalar. Simülasyon değildir, gerçek motor çalıştırması.
/// WKWebView hiç bir window hiyerarşisine eklenmeden kullanılırsa iOS'ta bazı sayfalar
/// güvenilir yüklenmeyebilir / JS çalışmayabilir — bu yüzden görünmez, dokunulamaz,
/// kullanıcıyı hiç etkilemeyen gerçek bir UIWindow'a ekleniyor.
final class XSSWebViewVerifier: NSObject, WKScriptMessageHandler, WKNavigationDelegate {

    private var continuation: CheckedContinuation<Bool, Never>?
    private var webView: WKWebView?
    private var hostWindow: UIWindow?
    private var finished = false

    private static let hookScript = """
    (function() {
        try {
            var send = function(kind, arg) {
                try {
                    window.webkit.messageHandlers.xssExec.postMessage(kind + ':' + String(arg).slice(0, 200));
                } catch (e) {}
            };
            var origAlert = window.alert;
            window.alert = function(msg) { send('alert', msg); if (origAlert) { try { origAlert.call(window, msg); } catch (e) {} } };
            var origConfirm = window.confirm;
            window.confirm = function(msg) { send('confirm', msg); return true; };
            var origPrompt = window.prompt;
            window.prompt = function(msg) { send('prompt', msg); return ''; };
        } catch (e) {}
    })();
    """

    /// url'yi WKWebView'da açar. Fragment (#...) içeren bir url verilirse bu, sunucuya
    /// hiç gitmeyen DOM-tabanlı XSS testleri için de kullanılabilir (aynı fonksiyon).
    func verifyExecution(url: URL, timeout: TimeInterval = 6) async -> Bool {
        finished = false
        let config = WKWebViewConfiguration()
        let controller = WKUserContentController()
        controller.add(self, name: "xssExec")
        let userScript = WKUserScript(source: Self.hookScript, injectionTime: .atDocumentStart, forMainFrameOnly: false)
        controller.addUserScript(userScript)
        config.userContentController = controller
        config.websiteDataStore = .nonPersistent()

        let wv = WKWebView(frame: CGRect(x: 0, y: 0, width: 1, height: 1), configuration: config)
        wv.navigationDelegate = self
        self.webView = wv
        attachToHiddenWindow(wv)

        var request = URLRequest(url: url)
        request.timeoutInterval = timeout
        request.setValue("Mozilla/5.0 (DarkTools-XSS-Verifier)", forHTTPHeaderField: "User-Agent")

        return await withCheckedContinuation { cont in
            self.continuation = cont
            Task { @MainActor in
                wv.load(request)
            }
            Task {
                try? await Task.sleep(nanoseconds: UInt64(timeout * 1_000_000_000))
                await MainActor.run { self.resolve(false) }
            }
        }
    }

    /// WKWebView'ı gerçek (ama görünmez) bir UIWindow'a ekler. Pencere çok küçük,
    /// neredeyse tamamen saydam, dokunmaya kapalı ve ana pencereyi "key" yapmaktan
    /// kaçınır (ana ekranı/klavyeyi etkilemesin diye makeKeyAndVisible çağrılmıyor).
    @MainActor
    private func attachToHiddenWindow(_ wv: WKWebView) {
        guard let scene = UIApplication.shared.connectedScenes
            .first(where: { $0.activationState == .foregroundActive }) as? UIWindowScene else { return }
        let window = UIWindow(windowScene: scene)
        window.frame = CGRect(x: 0, y: 0, width: 1, height: 1)
        window.windowLevel = .normal
        window.isUserInteractionEnabled = false
        window.alpha = 0.01
        let root = UIViewController()
        root.view.addSubview(wv)
        window.rootViewController = root
        window.isHidden = false
        self.hostWindow = window
    }

    @MainActor
    private func detachWindow() {
        webView?.removeFromSuperview()
        hostWindow?.isHidden = true
        hostWindow?.rootViewController = nil
        hostWindow = nil
    }

    private func resolve(_ executed: Bool) {
        guard !finished else { return }
        finished = true
        webView?.navigationDelegate = nil
        webView?.configuration.userContentController.removeScriptMessageHandler(forName: "xssExec")
        Task { @MainActor in self.detachWindow() }
        webView = nil
        continuation?.resume(returning: executed)
        continuation = nil
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.name == "xssExec" else { return }
        Task { await MainActor.run { self.resolve(true) } }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        Task {
            try? await Task.sleep(nanoseconds: 800_000_000)
            await MainActor.run { self.resolve(false) }
        }
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        Task { await MainActor.run { self.resolve(false) } }
    }
}
