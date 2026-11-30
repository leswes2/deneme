// Sources/XSSWebViewVerifier.swift
import Foundation
import WebKit

/// Payload'ın yanıt gövdesinde görünmesi tek başına "çalıştı" anlamına gelmez.
/// Bu sınıf, gerçek bir WKWebView içinde sayfayı açar ve window.alert/confirm/prompt
/// gerçekten tetiklenirse bunu yakalar. Simülasyon değildir, gerçek motor çalıştırması.
final class XSSWebViewVerifier: NSObject, WKScriptMessageHandler, WKNavigationDelegate {

    private var continuation: CheckedContinuation<Bool, Never>?
    private var webView: WKWebView?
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

    @MainActor
    private func resolve(_ executed: Bool) {
        guard !finished else { return }
        finished = true
        webView?.navigationDelegate = nil
        webView?.configuration.userContentController.removeScriptMessageHandler(forName: "xssExec")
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
