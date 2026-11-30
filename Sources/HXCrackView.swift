// Sources/HXCrackView.swift
import SwiftUI
import Combine

// Bu ekrana özel, HXHashCekirdek.swift'teki (private) yardımcılardan bağımsız bileşenler.

private struct HKTextBox: UIViewRepresentable {
    @Binding var text: String

    func makeUIView(context: Context) -> UITextView {
        let v = UITextView()
        v.delegate = context.coordinator
        v.backgroundColor = UIColor.gray.withAlphaComponent(0.18)
        v.textColor = UIColor.white
        v.font = UIFont.monospacedSystemFont(ofSize: 13, weight: .regular)
        v.autocapitalizationType = .none
        v.autocorrectionType = .no
        v.smartQuotesType = .no
        v.smartDashesType = .no
        v.keyboardAppearance = .dark
        v.layer.cornerRadius = 10
        v.textContainerInset = UIEdgeInsets(top: 10, left: 6, bottom: 10, right: 6)
        let bar = UIToolbar()
        bar.sizeToFit()
        bar.items = [
            UIBarButtonItem(barButtonSystemItem: .flexibleSpace, target: nil, action: nil),
            UIBarButtonItem(barButtonSystemItem: .done, target: context.coordinator, action: #selector(Coordinator.done))
        ]
        v.inputAccessoryView = bar
        return v
    }

    func updateUIView(_ v: UITextView, context: Context) {
        if v.text != text { v.text = text }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: HKTextBox
        init(_ p: HKTextBox) { parent = p }
        func textViewDidChange(_ tv: UITextView) { parent.text = tv.text }
        @objc func done() {
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        }
    }
}

private struct HKLabel: View {
    let text: String
    var body: some View { Text(text).font(.caption).foregroundColor(.gray) }
}

private struct HKOutBox: View {
    let title: String
    let text: String
    let accent: Color
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title).font(.caption.bold()).foregroundColor(accent)
                Spacer()
                Button {
                    UIPasteboard.general.string = text
                    Haptics.light()
                } label: { Text("Kopyala").font(.caption) }
            }
            Text(text)
                .font(.system(.footnote, design: .monospaced))
                .foregroundColor(.white)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(10)
                .background(Color.gray.opacity(0.18))
                .cornerRadius(10)
        }
    }
}

private func hkButton(_ title: String, _ accent: Color, _ action: @escaping () -> Void) -> some View {
    Button(action: action) {
        Text(title)
            .font(.subheadline.bold())
            .foregroundColor(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .background(accent)
            .cornerRadius(10)
    }
}

struct HXCrackView: View {
    @AppStorage("accentHex") private var accentHex = Theme.defaultHex

    @State private var hashInput = ""
    @State private var extraInput = ""
    @State private var wordlistInput = ""
    @State private var mutationEnabled = true
    @State private var speed: Double = 3

    @State private var detected: HKDetectionResult?
    @State private var running = false
    @State private var error = ""
    @State private var resultWord: String?
    @State private var resultInfo: String?
    @State private var triedCount = 0
    @State private var totalCount = 0
    @State private var startDate: Date?
    @State private var elapsed: TimeInterval = 0
    @State private var job: HKCrackJob?

    private let timer = Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()

    var body: some View {
        let accent = Color(hex: accentHex)
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text("Hash Kırıcı").font(.headline).foregroundColor(accent)

                HKLabel(text: "Hash")
                HStack(spacing: 8) {
                    TextField("Kırılacak hash", text: $hashInput)
                        .autocapitalization(.none).disableAutocorrection(true)
                        .padding(10).background(Color.gray.opacity(0.18)).cornerRadius(10)
                        .onChange(of: hashInput) { _ in
                            detected = HKFormatDetector.validate(hashInput)
                        }
                    Button {
                        if let s = UIPasteboard.general.string { hashInput = s; Haptics.light() }
                    } label: { Image(systemName: "doc.on.clipboard") }
                }

                ATCard(title: "Tespit edilen biçim", accent: accent) {
                    if let d = detected {
                        ATRow(key: "", value: d.label)
                        if d.needsExtra {
                            TextField(d.extraPrompt ?? "Ek bilgi", text: $extraInput)
                                .autocapitalization(.none).disableAutocorrection(true)
                                .padding(8).background(Color.gray.opacity(0.18)).cornerRadius(8)
                                .padding(.top, 4)
                        }
                    } else {
                        Text("veri yok (desteklenmeyen hash/biçim)")
                            .font(.footnote).foregroundColor(.gray)
                    }
                }

                HKLabel(text: "Kelime listesi (her satıra bir kelime)")
                HKTextBox(text: $wordlistInput).frame(height: 150)

                Toggle("Kural tabanlı mutasyon (büyük/küçük harf, rakam/yıl eki, leet, ters)", isOn: $mutationEnabled)
                    .font(.footnote)
                    .toggleStyle(SwitchToggleStyle(tint: accent))
                    .disabled(running)

                VStack(alignment: .leading, spacing: 4) {
                    Text("Hız: \(Int(speed))").font(.footnote).foregroundColor(.gray)
                    Slider(value: $speed, in: 1...5, step: 1).disabled(running)
                }

                if estimatedWordCount > 0 {
                    HKLabel(text: "Tahmini deneme: ~\(estimatedTotal) (\(estimatedWordCount) kelime × \(estimatedMutationsPerWord) varyasyon × \(estimatedCandidateMultiplier) tür)")
                    if estimatedTotal > 2_000_000 {
                        Text("Büyük hacim: telefonda uzun sürebilir, hız/mutasyonu azaltmayı düşün.")
                            .font(.caption2).foregroundColor(.orange)
                    }
                }

                if !error.isEmpty {
                    Text(error).font(.footnote).foregroundColor(.red)
                }

                if running {
                    HStack {
                        ProgressView()
                        Text("Deneniyor… \(fmtElapsed(elapsed))  (\(triedCount)/\(totalCount))")
                            .font(.footnote).foregroundColor(.gray)
                    }
                    hkButton("Durdur", .red) { stop() }
                } else {
                    hkButton("Başlat", accent) { start() }
                }

                if let w = resultWord, let info = resultInfo {
                    HKOutBox(title: "Bulundu (\(info))", text: w, accent: .green)
                } else if !running && resultWord == nil && totalCount > 0 && triedCount >= totalCount {
                    Text("Bulunamadı. \(totalCount) deneme, \(fmtElapsed(elapsed)) sürdü.")
                        .font(.footnote).foregroundColor(.gray)
                }

                HKLabel(text: "Desteklenen saf türler: " + HKAlgo.allCases.map { $0.rawValue }.joined(separator: ", "))
                HKLabel(text: "Ayrıca: hash:tuz / tuz:hash (MD5, SHA-1, SHA-256, SHA-512), LDAP {SSHA}/{SSHA256}/{SSHA512}/{SHA}/{MD5}, PostgreSQL md5(şifre+kullanıcı).")
                HKLabel(text: "SHA-3 ailesi iOS'ta CryptoKit/CommonCrypto'da yerleşik olmadığı için desteklenmiyor. Denenen kelimeler listelenmez, her şey cihazda çalışır.")
            }
            .padding(10)
        }
        .onReceive(timer) { _ in
            if running, let sd = startDate { elapsed = Date().timeIntervalSince(sd) }
        }
    }

    // MARK: - Hesaplanan tahminler

    private func dedupedWords() -> [String] {
        var seen = Set<String>()
        var out: [String] = []
        for line in wordlistInput.components(separatedBy: .newlines) {
            let w = line.trimmingCharacters(in: .whitespaces)
            if !w.isEmpty && !seen.contains(w) {
                seen.insert(w)
                out.append(w)
            }
        }
        return out
    }

    private var estimatedWordCount: Int { dedupedWords().count }

    private var estimatedMutationsPerWord: Int {
        mutationEnabled ? HKMutation.generate("ornek", enabled: true).count : 1
    }

    private var estimatedCandidateMultiplier: Int {
        guard let d = detected else { return 1 }
        switch d.format {
        case .plain(_, let c): return c.count
        case .saltedColon(_, _, let c): return c.count * 2
        case .postgresMD5: return 1
        case .ldap: return 1
        }
    }

    private var estimatedTotal: Int {
        estimatedWordCount * estimatedMutationsPerWord * estimatedCandidateMultiplier
    }

    private func fmtElapsed(_ t: TimeInterval) -> String {
        let total = Int(t)
        return String(format: "%02d:%02d", total / 60, total % 60)
    }

    // MARK: - Başlat / durdur

    private func start() {
        error = ""
        resultWord = nil
        resultInfo = nil
        triedCount = 0
        totalCount = 0
        startDate = Date()
        elapsed = 0

        guard let d = HKFormatDetector.validate(hashInput) else {
            error = "veri yok (desteklenmeyen hash/biçim)"
            detected = nil
            return
        }
        detected = d

        let extraSnapshot = extraInput.trimmingCharacters(in: .whitespaces)
        if d.needsExtra && extraSnapshot.isEmpty {
            error = "\(d.extraPrompt ?? "Ek bilgi") girilmeden kırılamaz (bu biçim gerektiriyor)."
            return
        }

        let baseWords = dedupedWords()
        guard !baseWords.isEmpty else {
            error = "Kelime listesi boş."
            return
        }

        var expanded: [String] = []
        for w in baseWords {
            expanded.append(contentsOf: HKMutation.generate(w, enabled: mutationEnabled))
        }
        guard !expanded.isEmpty else {
            error = "Mutasyon üretildikten sonra geçerli kelime kalmadı."
            return
        }

        totalCount = expanded.count
        running = true
        Haptics.light()

        let format = d.format
        let j = HKCrackJob()
        job = j
        j.start(words: expanded, speed: Int(speed),
                test: { word in HKFormatTester.attempt(format, word: word, extra: extraSnapshot) },
                onProgress: { n in
                    DispatchQueue.main.async { self.triedCount = min(n, self.totalCount) }
                },
                onFinish: { word, info, total in
                    DispatchQueue.main.async {
                        self.running = false
                        self.triedCount = total
                        self.resultWord = word
                        self.resultInfo = info
                        if word != nil { Haptics.light() }
                    }
                })
    }

    private func stop() {
        job?.cancel()
        running = false
    }
}
