// Sources/CodeRunnerView.swift
import SwiftUI
import WebKit
import UIKit
import Combine

// MARK: - Konsol modeli

struct ConsoleLine: Identifiable {
    let id = UUID()
    let level: String
    let message: String

    var tag: String {
        switch level {
        case "error": return "ERR"
        case "warn": return "WARN"
        case "info": return "INFO"
        case "sys": return "SYS"
        default: return "LOG"
        }
    }
}

final class ConsoleLogStore: ObservableObject {
    @Published var lines: [ConsoleLine] = []

    func add(level: String, message: String) {
        lines.append(ConsoleLine(level: level, message: message))
        if lines.count > 500 {
            lines.removeFirst(lines.count - 500)
        }
    }

    func clear() {
        lines.removeAll()
    }
}

// MARK: - Kod editörü (UITextView sarmalayıcısı)

struct CodeEditorView: UIViewRepresentable {
    @Binding var text: String
    var fontSize: CGFloat

    func makeUIView(context: Context) -> UITextView {
        let tv = UITextView()
        tv.delegate = context.coordinator
        context.coordinator.textView = tv
        tv.backgroundColor = .clear
        tv.textColor = .label
        tv.autocorrectionType = .no
        tv.autocapitalizationType = .none
        tv.smartQuotesType = .no
        tv.smartDashesType = .no
        tv.smartInsertDeleteType = .no
        tv.spellCheckingType = .no
        tv.keyboardType = .default
        tv.keyboardDismissMode = .interactive
        tv.alwaysBounceVertical = true
        tv.font = UIFont.monospacedSystemFont(ofSize: fontSize, weight: .regular)
        tv.textContainerInset = UIEdgeInsets(top: 8, left: 6, bottom: 8, right: 6)
        tv.text = text

        let bar = UIToolbar()
        bar.sizeToFit()
        let keys = ["Tab", "{", "}", "(", ")", "<", ">", ";"]
        var items: [UIBarButtonItem] = keys.map {
            UIBarButtonItem(title: $0, style: .plain, target: context.coordinator, action: #selector(Coordinator.insertTapped(_:)))
        }
        items.append(UIBarButtonItem(barButtonSystemItem: .flexibleSpace, target: nil, action: nil))
        items.append(UIBarButtonItem(title: "Kapat", style: .done, target: context.coordinator, action: #selector(Coordinator.doneTapped)))
        bar.items = items
        tv.inputAccessoryView = bar

        return tv
    }

    func updateUIView(_ uiView: UITextView, context: Context) {
        // Sekme değişince binding de değişir; coordinator'ın eski binding'e yazmaması için şart.
        context.coordinator.parent = self
        if uiView.markedTextRange == nil, uiView.text != text {
            uiView.text = text
        }
        uiView.textColor = .label
        if uiView.font?.pointSize != fontSize {
            uiView.font = UIFont.monospacedSystemFont(ofSize: fontSize, weight: .regular)
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: CodeEditorView
        weak var textView: UITextView?

        init(_ parent: CodeEditorView) { self.parent = parent }

        func textViewDidChange(_ textView: UITextView) {
            parent.text = textView.text
        }

        @objc func doneTapped() {
            textView?.resignFirstResponder()
        }

        @objc func insertTapped(_ sender: UIBarButtonItem) {
            guard let tv = textView, let title = sender.title else { return }
            tv.insertText(title == "Tab" ? "  " : title)
            parent.text = tv.text
        }
    }
}

// MARK: - Önizleme sahibi (tek WKWebView, boyut değişse de yeniden yaratılmaz)

final class WeakScriptHandler: NSObject, WKScriptMessageHandler {
    weak var target: WKScriptMessageHandler?

    init(_ target: WKScriptMessageHandler) {
        self.target = target
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.userContentController(userContentController, didReceive: message)
    }
}

final class PreviewHost: NSObject, ObservableObject {
    let console = ConsoleLogStore()
    let webView: WKWebView
    private var lastHTML = ""

    static let consoleScriptSource = """
    (function () {
        if (window.__dtConsoleHooked) return;
        window.__dtConsoleHooked = true;
        function fmt(a) {
            try {
                if (a instanceof Error) return a.stack || (a.name + ': ' + a.message);
                if (a === undefined) return 'undefined';
                if (a === null) return 'null';
                if (typeof a === 'function') return String(a);
                if (typeof a === 'object') return JSON.stringify(a);
                return String(a);
            } catch (e) {
                try { return String(a); } catch (e2) { return '[okunamadi]'; }
            }
        }
        function send(level, args) {
            try {
                var parts = [];
                for (var i = 0; i < args.length; i++) parts.push(fmt(args[i]));
                window.webkit.messageHandlers.consoleLog.postMessage({ level: level, message: parts.join(' ') });
            } catch (e) {}
        }
        ['log', 'info', 'debug', 'warn', 'error'].forEach(function (name) {
            var orig = console[name];
            console[name] = function () {
                try { orig.apply(console, arguments); } catch (e) {}
                send(name === 'debug' ? 'log' : name, arguments);
            };
        });
        window.addEventListener('error', function (ev) {
            var t = ev && ev.target;
            if (t && t !== window && (t.src || t.href)) {
                send('error', ['Kaynak yuklenemedi: ' + (t.src || t.href)]);
                return;
            }
            send('error', [String(ev.message) + ' (satir ' + (ev.lineno || 0) + ':' + (ev.colno || 0) + ')']);
        }, true);
        window.addEventListener('unhandledrejection', function (ev) {
            send('error', ['Promise reddedildi: ' + fmt(ev.reason)]);
        });
    })();
    """

    override init() {
        let controller = WKUserContentController()
        let config = WKWebViewConfiguration()
        config.userContentController = controller
        webView = WKWebView(frame: .zero, configuration: config)
        super.init()
        controller.add(WeakScriptHandler(self), name: "consoleLog")
        controller.addUserScript(WKUserScript(source: Self.consoleScriptSource, injectionTime: .atDocumentStart, forMainFrameOnly: true))
        webView.scrollView.bounces = true
        webView.navigationDelegate = self
        webView.uiDelegate = self
    }

    func load(_ html: String) {
        lastHTML = html
        webView.loadHTMLString(html, baseURL: nil)
    }

    func reload() {
        console.clear()
        webView.loadHTMLString(lastHTML, baseURL: nil)
    }

    static func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let window = scenes.flatMap { $0.windows }.first { $0.isKeyWindow }
        var top = window?.rootViewController
        while let presented = top?.presentedViewController {
            top = presented
        }
        return top
    }
}

extension PreviewHost: WKScriptMessageHandler {
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard message.name == "consoleLog",
              let body = message.body as? [String: Any],
              let level = body["level"] as? String,
              let text = body["message"] as? String else { return }
        console.add(level: level, message: text)
    }
}

extension PreviewHost: WKNavigationDelegate {
    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        if (error as NSError).code == NSURLErrorCancelled { return }
        console.add(level: "sys", message: "Yukleme hatasi: \(error.localizedDescription)")
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        if (error as NSError).code == NSURLErrorCancelled { return }
        console.add(level: "sys", message: "Yukleme hatasi: \(error.localizedDescription)")
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        console.add(level: "sys", message: "Onizleme sureci sonlandi, yeniden yukleniyor")
        webView.loadHTMLString(lastHTML, baseURL: nil)
    }
}

extension PreviewHost: WKUIDelegate {
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if navigationAction.targetFrame == nil {
            webView.load(navigationAction.request)
        }
        return nil
    }

    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping () -> Void) {
        guard let top = Self.topViewController() else {
            completionHandler()
            return
        }
        let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Tamam", style: .default) { _ in completionHandler() })
        top.present(alert, animated: true)
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (Bool) -> Void) {
        guard let top = Self.topViewController() else {
            completionHandler(false)
            return
        }
        let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "Vazgeç", style: .cancel) { _ in completionHandler(false) })
        alert.addAction(UIAlertAction(title: "Tamam", style: .default) { _ in completionHandler(true) })
        top.present(alert, animated: true)
    }

    func webView(_ webView: WKWebView, runJavaScriptTextInputPanelWithPrompt prompt: String, defaultText: String?, initiatedByFrame frame: WKFrameInfo, completionHandler: @escaping (String?) -> Void) {
        guard let top = Self.topViewController() else {
            completionHandler(nil)
            return
        }
        let alert = UIAlertController(title: nil, message: prompt, preferredStyle: .alert)
        alert.addTextField { field in field.text = defaultText }
        alert.addAction(UIAlertAction(title: "Vazgeç", style: .cancel) { _ in completionHandler(nil) })
        alert.addAction(UIAlertAction(title: "Tamam", style: .default) { [weak alert] _ in
            completionHandler(alert?.textFields?.first?.text)
        })
        top.present(alert, animated: true)
    }
}

struct PreviewWebView: UIViewRepresentable {
    let webView: WKWebView

    func makeUIView(context: Context) -> WKWebView {
        webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
}

// MARK: - Konsol paneli

struct ConsolePanel: View {
    @ObservedObject var store: ConsoleLogStore

    private func color(for level: String) -> Color {
        switch level {
        case "error": return .red
        case "warn": return .yellow
        case "info": return .cyan
        case "sys": return .orange
        default: return .gray
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 14) {
                Text("Konsol (\(store.lines.count))")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.gray)
                Spacer()
                Button("Kopyala") {
                    UIPasteboard.general.string = store.lines
                        .map { "[\($0.tag)] \($0.message)" }
                        .joined(separator: "\n")
                }
                .font(.system(size: 11))
                Button("Temizle") { store.clear() }
                    .font(.system(size: 11))
            }
            .padding(.horizontal, 8)
            .padding(.top, 4)

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(store.lines) { line in
                            Text("[\(line.tag)] \(line.message)")
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundColor(color(for: line.level))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .id(line.id)
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.bottom, 4)
                }
                .onReceive(store.$lines) { lines in
                    guard let last = lines.last else { return }
                    DispatchQueue.main.async {
                        proxy.scrollTo(last.id, anchor: .bottom)
                    }
                }
            }
        }
        .frame(height: 110)
        .background(Color(.secondarySystemBackground))
    }
}

// MARK: - Sekme / önizleme modları / şablonlar

enum CRTab: Int, CaseIterable, Hashable {
    case html = 0, css = 1, js = 2
    var title: String {
        switch self {
        case .html: return "HTML"
        case .css: return "CSS"
        case .js: return "JS"
        }
    }
}

enum CRPreviewSize: Int, Hashable {
    case small = 0, large = 1, fullscreen = 2
}

enum CRTemplate: String, Identifiable, CaseIterable {
    case blank, hello, counter
    var id: String { rawValue }

    var title: String {
        switch self {
        case .blank: return "Boş sayfa"
        case .hello: return "Merhaba Dünya"
        case .counter: return "Sayaç"
        }
    }

    var html: String {
        switch self {
        case .blank: return ""
        case .hello: return "<h1>Merhaba Dünya</h1>\n<p>Bu basit bir HTML sayfasıdır.</p>"
        case .counter: return "<div id=\"app\">\n  <h1 id=\"count\">0</h1>\n  <button id=\"inc\">+1</button>\n  <button id=\"dec\">-1</button>\n</div>"
        }
    }

    var css: String {
        switch self {
        case .blank: return ""
        case .hello: return "body { font-family: -apple-system, sans-serif; text-align: center; margin-top: 40px; color: #222; }\nh1 { color: #2a6; }"
        case .counter: return "body { font-family: -apple-system, sans-serif; text-align: center; margin-top: 60px; }\nbutton { font-size: 20px; margin: 0 8px; padding: 8px 16px; }\n#count { font-size: 48px; }"
        }
    }

    var js: String {
        switch self {
        case .blank: return ""
        case .hello: return ""
        case .counter:
            return """
            let count = 0;
            const countEl = document.getElementById('count');
            function render() { countEl.textContent = String(count); }
            document.getElementById('inc').addEventListener('click', function () {
                count += 1;
                render();
                console.log('Sayac:', count);
            });
            document.getElementById('dec').addEventListener('click', function () {
                count -= 1;
                render();
                console.log('Sayac:', count);
            });
            render();
            """
        }
    }
}

// MARK: - Ana görünüm

struct CodeRunnerView: View {
    @AppStorage("cr_htmlCode") private var htmlCode: String = ""
    @AppStorage("cr_cssCode") private var cssCode: String = ""
    @AppStorage("cr_jsCode") private var jsCode: String = ""
    @AppStorage("cr_htmlEnabled") private var htmlEnabled: Bool = true
    @AppStorage("cr_cssEnabled") private var cssEnabled: Bool = true
    @AppStorage("cr_jsEnabled") private var jsEnabled: Bool = true
    @AppStorage("cr_fontSize") private var fontSize: Double = 14
    @AppStorage("cr_previewSizeRaw") private var previewSizeRaw: Int = 0

    @State private var currentTab: CRTab = .html
    @State private var showClearAllConfirm = false
    @State private var pendingTemplate: CRTemplate?
    @StateObject private var host = PreviewHost()

    private var previewSize: CRPreviewSize { CRPreviewSize(rawValue: previewSizeRaw) ?? .small }
    private func setPreviewSize(_ s: CRPreviewSize) { previewSizeRaw = s.rawValue }

    private func isEnabled(_ tab: CRTab) -> Bool {
        switch tab {
        case .html: return htmlEnabled
        case .css: return cssEnabled
        case .js: return jsEnabled
        }
    }

    private func combinedHTML() -> String {
        var out = "<!DOCTYPE html>\n<html>\n<head>\n<meta charset=\"utf-8\">\n"
        out += "<meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">\n"
        if cssEnabled {
            let css = cssCode.replacingOccurrences(of: "</style", with: "<\\/style", options: .caseInsensitive)
            out += "<style>\n\(css)\n</style>\n"
        }
        out += "</head>\n<body>\n"
        if htmlEnabled {
            out += htmlCode + "\n"
        }
        if jsEnabled {
            let js = jsCode.replacingOccurrences(of: "</script", with: "<\\/script", options: .caseInsensitive)
            out += "<script>\n\(js)\n</script>\n"
        }
        out += "</body>\n</html>"
        return out
    }

    private func wrongPlaceHint() -> String? {
        guard htmlEnabled else { return nil }
        let h = htmlCode.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !h.isEmpty, !h.contains("<") else { return nil }
        let jsLike = ["function", "console.", "document.", "=>", "let ", "const ", "var "]
        if jsLike.contains(where: { h.contains($0) }) {
            return "HTML alaninda etiket yok ama JS gibi gorunuyor. Kodu JS sekmesine mi yapistirmak istedin?"
        }
        return nil
    }

    private func run() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        host.console.clear()
        if let hint = wrongPlaceHint() {
            host.console.add(level: "sys", message: hint)
        }
        host.load(combinedHTML())
        Haptics.light()
    }

    private func refresh() {
        host.reload()
        Haptics.light()
    }

    private func clearCurrent() {
        switch currentTab {
        case .html: htmlCode = ""
        case .css: cssCode = ""
        case .js: jsCode = ""
        }
    }

    private func clearAll() {
        htmlCode = ""
        cssCode = ""
        jsCode = ""
        host.console.clear()
    }

    private func applyTemplate(_ t: CRTemplate) {
        htmlCode = t.html
        cssCode = t.css
        jsCode = t.js
    }

    private func copyCombined() {
        UIPasteboard.general.string = combinedHTML()
        Haptics.light()
    }

    private var bindingForCurrentTab: Binding<String> {
        switch currentTab {
        case .html: return $htmlCode
        case .css: return $cssCode
        case .js: return $jsCode
        }
    }

    private var enabledBindingForCurrentTab: Binding<Bool> {
        switch currentTab {
        case .html: return $htmlEnabled
        case .css: return $cssEnabled
        case .js: return $jsEnabled
        }
    }

    var body: some View {
        GeometryReader { geo in
            let isLandscape = geo.size.width > geo.size.height
            VStack(spacing: 0) {
                if previewSize != .fullscreen {
                    controlsHeader
                    Divider()
                }
                if previewSize == .fullscreen {
                    fullscreenPreview
                } else if isLandscape {
                    HStack(spacing: 0) {
                        editorColumn
                            .frame(width: geo.size.width * (previewSize == .small ? 0.5 : 0.28))
                        Divider()
                        previewColumn
                    }
                } else {
                    VStack(spacing: 0) {
                        editorColumn
                            .frame(height: geo.size.height * (previewSize == .small ? 0.42 : 0.16))
                        Divider()
                        previewColumn
                    }
                }
            }
        }
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .confirmationDialog("Tüm alanları ve konsolu sil?", isPresented: $showClearAllConfirm, titleVisibility: .visible) {
            Button("Tümünü temizle", role: .destructive) { clearAll() }
            Button("Vazgeç", role: .cancel) {}
        }
        .confirmationDialog(
            pendingTemplate.map { "\($0.title) şablonu mevcut kodun üstüne yazılsın mı?" } ?? "",
            isPresented: Binding(get: { pendingTemplate != nil }, set: { if !$0 { pendingTemplate = nil } }),
            titleVisibility: .visible
        ) {
            Button("Üzerine yaz", role: .destructive) {
                if let t = pendingTemplate { applyTemplate(t) }
                pendingTemplate = nil
            }
            Button("Vazgeç", role: .cancel) { pendingTemplate = nil }
        }
    }

    private var controlsHeader: some View {
        VStack(spacing: 6) {
            HStack(spacing: 8) {
                Picker("", selection: $currentTab) {
                    ForEach(CRTab.allCases, id: \.self) { tab in
                        Text(isEnabled(tab) ? tab.title : tab.title + " ○").tag(tab)
                    }
                }
                .pickerStyle(.segmented)

                Menu {
                    ForEach(CRTemplate.allCases) { t in
                        Button(t.title) { pendingTemplate = t }
                    }
                } label: {
                    Image(systemName: "doc.badge.plus")
                        .font(.system(size: 16, weight: .semibold))
                        .frame(width: 32, height: 32)
                }

                Menu {
                    Button("Bu alanı temizle (\(currentTab.title))") { clearCurrent() }
                    Button("Tümünü temizle", role: .destructive) { showClearAllConfirm = true }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.system(size: 18, weight: .semibold))
                        .frame(width: 32, height: 32)
                }
            }

            HStack(spacing: 10) {
                Toggle(isOn: enabledBindingForCurrentTab) {
                    Text("\(currentTab.title) aktif")
                        .font(.system(size: 12, weight: .semibold))
                        .lineLimit(1)
                }
                .toggleStyle(.switch)
                .fixedSize()

                Spacer()

                HStack(spacing: 6) {
                    Text("Yazı")
                        .font(.system(size: 11))
                        .foregroundColor(.gray)
                        .lineLimit(1)
                        .fixedSize()
                    Button {
                        fontSize = max(10, fontSize - 1)
                    } label: {
                        Image(systemName: "minus.circle")
                    }
                    Text("\(Int(fontSize))")
                        .font(.system(size: 12, design: .monospaced))
                        .frame(width: 22)
                    Button {
                        fontSize = min(28, fontSize + 1)
                    } label: {
                        Image(systemName: "plus.circle")
                    }
                }
            }

            HStack(spacing: 10) {
                Picker("", selection: Binding(get: { previewSize }, set: { setPreviewSize($0) })) {
                    Text("Küçük").tag(CRPreviewSize.small)
                    Text("Büyük").tag(CRPreviewSize.large)
                    Text("Tam ekran").tag(CRPreviewSize.fullscreen)
                }
                .pickerStyle(.segmented)

                Button { run() } label: {
                    Image(systemName: "play.fill")
                }
                Button { refresh() } label: {
                    Image(systemName: "arrow.clockwise")
                }
                Button { copyCombined() } label: {
                    Image(systemName: "doc.on.doc")
                }
            }
        }
        .padding(.horizontal, 10)
        .padding(.top, 8)
        .padding(.bottom, 4)
    }

    private var editorColumn: some View {
        CodeEditorView(text: bindingForCurrentTab, fontSize: CGFloat(fontSize))
            .id(currentTab)
            .background(Color(.secondarySystemBackground))
    }

    private var previewColumn: some View {
        VStack(spacing: 0) {
            PreviewWebView(webView: host.webView)
            Divider()
            ConsolePanel(store: host.console)
        }
    }

    private var fullscreenPreview: some View {
        ZStack(alignment: .topTrailing) {
            PreviewWebView(webView: host.webView)
                .ignoresSafeArea()
            Button {
                setPreviewSize(.large)
            } label: {
                Image(systemName: "xmark.circle.fill")
                    .font(.system(size: 26))
                    .foregroundColor(.white)
                    .shadow(radius: 4)
            }
            .padding(14)
        }
    }
}
