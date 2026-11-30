// Sources/HXCrackView.swift
import SwiftUI

// Bu ekrana özel, HXHashCekirdek.swift'teki (private) yardımcılardan bağımsız küçük bileşenler.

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
        @objc func done() { UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil) }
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
    @State private var wordlistInput = ""
    @State private var speed: Double = 3
    @State private var running = false
    @State private var error = ""
    @State private var resultWord: String?
    @State private var resultAlgo: HKAlgo?
    @State private var triedCount = 0
    @State private var totalCount = 0
    @State private var job: HKCrackJob?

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
                    Button {
                        if let s = UIPasteboard.general.string { hashInput = s; Haptics.light() }
                    } label: { Image(systemName: "doc.on.clipboard") }
                }

                HKLabel(text: "Kelime listesi (her satıra bir kelime)")
                HKTextBox(text: $wordlistInput).frame(height: 160)

                VStack(alignment: .leading, spacing: 4) {
                    Text("Hız: \(Int(speed))").font(.footnote).foregroundColor(.gray)
                    Slider(value: $speed, in: 1...5, step: 1).disabled(running)
                }

                if !error.isEmpty {
                    Text(error).font(.footnote).foregroundColor(.red)
                }

                if running {
                    HStack {
                        ProgressView()
                        Text("Deneniyor… (\(triedCount)/\(totalCount))")
                            .font(.footnote).foregroundColor(.gray)
                    }
                    hkButton("Durdur", .red) { stop() }
                } else {
                    hkButton("Başlat", accent) { start() }
                }

                if let w = resultWord, let a = resultAlgo {
                    HKOutBox(title: "Bulundu (\(a.rawValue))", text: w, accent: .green)
                } else if !running && resultWord == nil && totalCount > 0 && triedCount >= totalCount {
                    Text("Bulunamadı (\(totalCount) kelime, \(HKAlgo.allCases.count) tür denendi).")
                        .font(.footnote).foregroundColor(.gray)
                }

                HKLabel(text: "Desteklenen türler: " + HKAlgo.allCases.map { $0.rawValue }.joined(separator: ", "))
                HKLabel(text: "Hız yalnızca eşzamanlı deneme sayısını etkiler. Denenen kelimeler listelenmez, sadece sonuç bulunduğunda gösterilir. Her şey cihazda çalışır.")
            }
            .padding(10)
        }
    }

    private func start() {
        error = ""
        resultWord = nil
        resultAlgo = nil
        triedCount = 0
        totalCount = 0

        guard let v = HKCrackEngine.validate(hashInput) else {
            error = "Bu hash desteklenmiyor (uzunluk/biçim tanınan türlerden hiçbiriyle eşleşmedi)."
            return
        }

        let words = wordlistInput
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }

        guard !words.isEmpty else {
            error = "Kelime listesi boş."
            return
        }

        totalCount = words.count
        running = true
        Haptics.light()

        let j = HKCrackJob()
        job = j
        j.start(target: v.normalizedHash, candidates: v.candidates, words: words, speed: Int(speed),
                onProgress: { n in
                    DispatchQueue.main.async { self.triedCount = min(n, self.totalCount) }
                },
                onFinish: { word, algo, total in
                    DispatchQueue.main.async {
                        self.running = false
                        self.triedCount = total
                        self.resultWord = word
                        self.resultAlgo = algo
                        if word != nil { Haptics.light() }
                    }
                })
    }

    private func stop() {
        job?.cancel()
        running = false
    }
}
