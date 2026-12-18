// Sources/CodeRunnerView.swift
import SwiftUI
import WebKit
import UIKit

// MARK: - Konsol log modeli

struct ConsoleLine: Identifiable {
    let id = UUID()
    let level: String
    let message: String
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
        tv.backgroundColor = .clear
        tv.textColor = .label
        tv.autocorrectionType = .no
        tv.autocapitalizationType = .none
        tv.smartQuotesType = .no
        tv.smartDashesType = .no
        tv.smartInsertDeleteType = .no
        tv.spellCheckingType = .no
        tv.keyboardType = .asciiCapable
        tv.font = UIFont.monospacedSystemFont(ofSize: fontSize, weight: .regular)
        tv.textContainerInset = UIEdgeInsets(top: 8, left: 6, bottom: 8, right: 6)
        tv.text = text

        let bar = UIToolbar()
        bar.sizeToFit()
        let flex = UIBarButtonItem(barButtonSystemItem: .flexibleSpace, target: nil, action: nil)
        let done = UIBarButtonItem(title: "Kapat", style: .done, target: context.coordinator, action: #selector(Coordinator.doneTapped))
        bar.items = [flex, done]
        tv.inputAccessoryView = bar

        return tv
    }

    func updateUIView(_ uiView: UITextView, context: Context) {
        if uiView.text != text {
            uiView.text = text
        }
        if uiView.font?.pointSize != fontSize {
            uiView.font = UIFont.monospacedSystemFont(ofSize: fontSize, weight: .regular)
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: CodeEditorView
        init(_ parent: CodeEditorView) { self.parent = parent }

        func textViewDidChange(_ textView: UITextView) {
            parent.text = textView.text
        }

        @objc func doneTapped() {
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        }
    }
}

// MARK: - Önizleme (WKWebView sarmalayıcısı)

struct CodeRunnerWebView: UIViewRepresentable {
    let html: String
    let runToken: Int
    let reloadToken: Int
    let consoleStore: ConsoleLogStore

    static let consoleScriptSource = """
    (function() {
        function send(level, args) {
            try {
                var parts = [];
                for (var i = 0; i < args.length; i++) {
                    var a = args[i];
                    try { parts.push(typeof a === 'object' ? JSON.stringify(a) : String(a)); }
                    catch (e2) { parts.push(String(a)); }
                }
                window.webkit.messageHandlers.consoleLog.postMessage({ level: level, message: parts.join(' ') });
            } catch (e) {}
        }
        var orig = { log: console.log, error: console.error, warn: console.warn };
        console.log = function() { orig.log.apply(console, arguments); send('log', arguments); };
        console.error = function() { orig.error.apply(console, arguments); send('error', arguments); };
        console.warn = function() { orig.warn.apply(console, arguments); send('warn', arguments); };
        window.onerror = function(message, source, lineno, colno, error) {
            send('error', [String(message) + ' (' + (source || '') + ':' + (lineno || 0) + ':' + (colno || 0) + ')']);
            return false;
        };
    })();
    """

    func makeUIView(context: Context) -> WKWebView {
        let contentController = WKUserContentController()
        contentController.add(context.coordinator, name: "consoleLog")
        let script = WKUserScript(source: Self.consoleScriptSource, injectionTime: .atDocumentStart, forMainFrameOnly: true)
        contentController.addUserScript(script)

        let config = WKWebViewConfiguration()
        config.userContentController = contentController

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.scrollView.bounces = true
        webView.navigationDelegate = context.coordinator
        webView.loadHTMLString(html, baseURL: nil)
        context.coordinator.lastHTML = html
        context.coordinator.lastRunToken = runToken
        context.coordinator.lastReloadToken = reloadToken
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        if context.coordinator.lastRunToken != runToken {
            context.coordinator.lastRunToken = runToken
            context.coordinator.lastHTML = html
            webView.loadHTMLString(html, baseURL: nil)
        } else if context.coordinator.lastReloadToken != reloadToken {
            context.coordinator.lastReloadToken = reloadToken
            webView.reload()
        }
    }

    static func dismantleUIView(_ uiView: WKWebView, coordinator: Coordinator) {
        uiView.configuration.userContentController.removeScriptMessageHandler(forName: "consoleLog")
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(consoleStore: consoleStore)
    }

    final class Coordinator: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
        let consoleStore: ConsoleLogStore
        var lastHTML: String = ""
        var lastRunToken: Int = -1
        var lastReloadToken: Int = -1

        init(consoleStore: ConsoleLogStore) {
            self.consoleStore = consoleStore
        }

        func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
            guard message.name == "consoleLog",
                  let body = message.body as? [String: Any],
                  let level = body["level"] as? String,
                  let text = body["message"] as? String else { return }
            consoleStore.add(level: level, message: text)
        }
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

enum CRTemplate: String, Identifiable {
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
    @State private var runToken = 0
    @State private var reloadToken = 0
    @State private var runningHTML = ""
    @State private var showClearAllConfirm = false
    @State private var pendingTemplate: CRTemplate?
    @StateObject private var console = ConsoleLogStore()

    private var previewSize: CRPreviewSize { CRPreviewSize(rawValue: previewSizeRaw) ?? .small }
    private func setPreviewSize(_ s: CRPreviewSize) { previewSizeRaw = s.rawValue }

    private func combinedHTML() -> String {
        var out = "<!DOCTYPE html>\n<html>\n<head>\n<meta charset=\"utf-8\">\n"
        out += "<meta name=\"viewport\" content=\"width=device-width, initial-scale=1\">\n"
        if cssEnabled {
            out += "<style>\n\(cssCode)\n</style>\n"
        }
        out += "</head>\n<body>\n"
        if htmlEnabled {
            out += htmlCode + "\n"
        }
        if jsEnabled {
            out += "<script>\n\(jsCode)\n</script>\n"
        }
        out += "</body>\n</html>"
        return out
    }

    private func run() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        console.clear()
        runningHTML = combinedHTML()
        runToken += 1
        Haptics.light()
    }

    private func refresh() {
        reloadToken += 1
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
        console.clear()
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
            HStack {
                Picker("", selection: $currentTab) {
                    ForEach(CRTab.allCases, id: \.self) { tab in
                        Text(tab.title).tag(tab)
                    }
                }
                .pickerStyle(.segmented)

                Menu {
                    ForEach([CRTemplate.blank, .hello, .counter]) { t in
                        Button(t.title) { pendingTemplate = t }
                    }
                } label: {
                    Image(systemName: "doc.badge.plus")
                        .font(.system(size: 16, weight: .semibold))
                        .frame(width: 32, height: 32)
                }
            }

            HStack(spacing: 10) {
                Toggle(isOn: enabledBindingForCurrentTab) {
                    Text("\(currentTab.title) aktif")
                        .font(.system(size: 12, weight: .semibold))
                }
                .toggleStyle(.switch)
                .fixedSize()

                Spacer()

                HStack(spacing: 4) {
                    Text("Yazı")
                        .font(.system(size: 11))
                        .foregroundColor(.gray)
                    Button {
                        fontSize = max(10, fontSize - 1)
                    } label: {
                        Image(systemName: "minus.circle")
                    }
                    Text("\(Int(fontSize))")
                        .font(.system(size: 12, design: .monospaced))
                        .frame(width: 20)
                    Button {
                        fontSize = min(28, fontSize + 1)
                    } label: {
                        Image(systemName: "plus.circle")
                    }
                }

                Button("Temizle") { clearCurrent() }
                    .font(.system(size: 12, weight: .semibold))

                Button {
                    showClearAllConfirm = true
                } label: {
                    Text("Tümünü temizle")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(.red)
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
            .background(Color(.secondarySystemBackground))
    }

    private var consolePanel: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Konsol")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.gray)
                Spacer()
                Button("Konsolu temizle") { console.clear() }
                    .font(.system(size: 11))
            }
            .padding(.horizontal, 8)
            .padding(.top, 4)

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(console.lines) { line in
                            Text(line.message)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundColor(line.level == "error" ? .red : (line.level == "warn" ? .yellow : .gray))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .id(line.id)
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.bottom, 4)
                }
                .onChange(of: console.lines.count) { _ in
                    if let last = console.lines.last {
                        withAnimation { proxy.scrollTo(last.id, anchor: .bottom) }
                    }
                }
            }
        }
        .frame(height: 90)
        .background(Color(.secondarySystemBackground))
    }

    private var previewColumn: some View {
        VStack(spacing: 0) {
            CodeRunnerWebView(html: runningHTML, runToken: runToken, reloadToken: reloadToken, consoleStore: console)
            Divider()
            consolePanel
        }
    }

    private var fullscreenPreview: some View {
        ZStack(alignment: .topTrailing) {
            CodeRunnerWebView(html: runningHTML, runToken: runToken, reloadToken: reloadToken, consoleStore: console)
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
