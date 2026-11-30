// Sources/HXCrackView.swift
import SwiftUI

// Bu ekrana özel, HXHashCekirdek.swift'teki (private) yardımcılardan bağımsız bileşenler.

private struct HKTextBox: UIViewRepresentable {
    @Binding var text: String
    var isEnabled: Bool = true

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
        v.isEditable = isEnabled
        v.alpha = isEnabled ? 1.0 : 0.55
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

private struct HKTargetLine: Identifiable {
    let id: UUID
    let raw: String
    let detection: HKDetectionResult?
}

struct HXCrackView: View {
    @AppStorage("accentHex") private var accentHex = Theme.defaultHex

    @State private var hashInput = ""
    @State private var targetLines: [HKTargetLine] = []
    @State private var sharedExtra = ""

    @State private var mode = 0
    @State private var wordlistInput = ""
    @State private var mutationEnabled = true
    @State private var customSuffixInput = ""
    @State private var customPrefixInput = ""

    @State private var maskInput = "?u?l?l?l?d?d?d?d"

    @State private var combListAInput = ""
    @State private var combListBInput = ""
    @State private var combSepIdx = 0
    private let combSeparators = ["", " ", "-", "_"]
    private let combSepNames = ["yok", "boşluk", "tire", "alt çizgi"]

    @State private var speed: Double = 3

    @State private var running = false
    @State private var paused = false
    @State private var error = ""
    @State private var foundByTarget: [UUID: HKMultiMatch] = [:]
    @State private var triedCount = 0
    @State private var totalCount = 0
    @State private var startDate: Date?
    @State private var elapsed: TimeInterval = 0
    @State private var lastRateTried = 0
    @State private var lastRateDate = Date()
    @State private var rate: Double = 0
    @State private var job: HKCrackJob?
    @State private var finished = false

    @State private var showHistory = false
    @State private var history: [HKHistoryEntry] = []

    private let maxCandidates = 2_000_000
    private let timer = Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()

    var body: some View {
        let accent = Color(hex: accentHex)
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Hash Kırıcı").font(.headline).foregroundColor(accent)
                    Spacer()
                    Button {
                        history = HKHistory.load()
                        showHistory.toggle()
                    } label: {
                        Text("Geçmiş (\(HKHistory.load().count))").font(.caption).foregroundColor(accent)
                    }
                }

                if showHistory {
                    historySection(accent)
                }

                HKLabel(text: "Hash(ler) — her satıra bir tane, aynı anda hepsi denenir")
                HKTextBox(text: $hashInput, isEnabled: !running)
                    .frame(height: 90)
                    .onChange(of: hashInput) { _, _ in
                        if !running { recomputeTargets() }
                    }

                targetsSection(accent)

                if targetLines.contains(where: { $0.detection?.needsExtra == true }) {
                    HKLabel(text: "Ek bilgi (ör. PostgreSQL kullanıcı adı — bunu gerektiren tüm hedeflere uygulanır)")
                    TextField("Ek bilgi", text: $sharedExtra)
                        .autocapitalization(.none).disableAutocorrection(true)
                        .padding(10).background(Color.gray.opacity(0.18)).cornerRadius(10)
                        .disabled(running)
                }

                Picker("", selection: $mode) {
                    Text("Wordlist").tag(0)
                    Text("Maske").tag(1)
                    Text("Kombinasyon").tag(2)
                }.pickerStyle(.segmented).disabled(running)

                Group {
                    switch mode {
                    case 0: wordlistSection(accent)
                    case 1: maskSection(accent)
                    default: combinationSection(accent)
                    }
                }

                VStack(alignment: .leading, spacing: 4) {
                    Text("Hız: \(Int(speed))").font(.footnote).foregroundColor(.gray)
                    Slider(value: $speed, in: 1...5, step: 1).disabled(running)
                }

                if let n = estimatedTotal {
                    HKLabel(text: "Tahmini deneme: ~\(n)")
                    if n > maxCandidates {
                        Text("Çok büyük (limit \(maxCandidates)): kalıbı/listeyi/mutasyonu daralt, yoksa başlatılamaz.")
                            .font(.caption2).foregroundColor(.orange)
                    }
                } else {
                    HKLabel(text: "veri yok (kalıp/liste geçersiz veya boş)")
                }

                if !error.isEmpty {
                    Text(error).font(.footnote).foregroundColor(.red)
                }

                controlSection(accent)
                resultsSection(accent)

                HKLabel(text: "Desteklenen saf türler: " + HKAlgo.allCases.map { $0.rawValue }.joined(separator: ", "))
                HKLabel(text: "Ayrıca: hash:tuz / tuz:hash, LDAP {SSHA}/{SSHA256}/{SSHA512}/{SHA}/{MD5}, PostgreSQL md5(şifre+kullanıcı).")
                HKLabel(text: "bcrypt / $1$ / $5$ / $6$ desteklenmiyor (iOS'ta hazır/doğru bir implementasyonu yok). Denenen kelimeler listelenmez, her şey cihazda çalışır.")
            }
            .padding(10)
        }
        .onReceive(timer) { _ in
            guard running, let sd = startDate else { return }
            elapsed = Date().timeIntervalSince(sd)
            let now = Date()
            let dt = now.timeIntervalSince(lastRateDate)
            if dt >= 0.5 {
                rate = Double(triedCount - lastRateTried) / dt
                lastRateTried = triedCount
                lastRateDate = now
            }
        }
    }

    // MARK: - Alt bölümler

    @ViewBuilder private func targetsSection(_ accent: Color) -> some View {
        if !targetLines.isEmpty {
            ATCard(title: "Hedefler (\(targetLines.count))", accent: accent) {
                ForEach(targetLines) { t in
                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Text(shortHash(t.raw)).font(.system(.caption, design: .monospaced))
                            Spacer()
                            if let m = foundByTarget[t.id] {
                                Label(m.word, systemImage: "checkmark.seal.fill").foregroundColor(.green).font(.caption)
                            } else if t.detection == nil {
                                Text("desteklenmiyor").font(.caption2).foregroundColor(.red)
                            } else if finished {
                                Text("bulunamadı").font(.caption2).foregroundColor(.gray)
                            }
                        }
                        if let d = t.detection, foundByTarget[t.id] == nil {
                            Text(d.label).font(.caption2).foregroundColor(.gray)
                        }
                        if let m = foundByTarget[t.id] {
                            Text(m.info).font(.caption2).foregroundColor(.green)
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
    }

    @ViewBuilder private func wordlistSection(_ accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HKLabel(text: "Kelime listesi (her satıra bir kelime)")
            HKTextBox(text: $wordlistInput, isEnabled: !running).frame(height: 130)

            Toggle("Kural tabanlı mutasyon (büyük/küçük harf, rakam/yıl eki, leet, ters)", isOn: $mutationEnabled)
                .font(.footnote).toggleStyle(SwitchToggleStyle(tint: accent)).disabled(running)

            HKLabel(text: "Özel ekler (her satıra bir tane, ör. _2026)")
            HKTextBox(text: $customSuffixInput, isEnabled: !running).frame(height: 50)
            HKLabel(text: "Özel ön ekler (her satıra bir tane)")
            HKTextBox(text: $customPrefixInput, isEnabled: !running).frame(height: 50)
        }
    }

    @ViewBuilder private func maskSection(_ accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HKLabel(text: "Maske — ?l küçük, ?u büyük, ?d rakam, ?s sembol, ?a hepsi; sabit karakterler olduğu gibi kalır")
            TextField("?u?l?l?l?d?d?d?d", text: $maskInput)
                .autocapitalization(.none).disableAutocorrection(true)
                .padding(10).background(Color.gray.opacity(0.18)).cornerRadius(10)
                .disabled(running)
            HKLabel(text: "Örnek: dört haneli PIN için ?d?d?d?d")
        }
    }

    @ViewBuilder private func combinationSection(_ accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HKLabel(text: "Liste 1")
            HKTextBox(text: $combListAInput, isEnabled: !running).frame(height: 100)
            HKLabel(text: "Liste 2")
            HKTextBox(text: $combListBInput, isEnabled: !running).frame(height: 100)
            HStack {
                Text("Ayraç").font(.footnote).foregroundColor(.gray)
                Spacer()
                Picker("", selection: $combSepIdx) {
                    ForEach(0..<combSepNames.count, id: \.self) { i in
                        Text(combSepNames[i]).tag(i)
                    }
                }.pickerStyle(.menu).disabled(running)
            }
            HKLabel(text: "Örnek: isim listesi + yıl listesi → isim2026, isim-2026 vb.")
        }
    }

    @ViewBuilder private func controlSection(_ accent: Color) -> some View {
        if running {
            HStack {
                ProgressView()
                VStack(alignment: .leading, spacing: 1) {
                    Text("Deneniyor… \(fmtElapsed(elapsed))  (\(triedCount)/\(totalCount))")
                    Text(String(format: "%.0f deneme/sn", rate)).font(.caption2).foregroundColor(.gray)
                }
                .font(.footnote).foregroundColor(.gray)
            }
            HStack(spacing: 8) {
                hkButton(paused ? "Devam Et" : "Duraklat", accent) { togglePause() }
                hkButton("Durdur", .red) { stop() }
            }
        } else {
            hkButton("Başlat", accent) { start() }
        }
    }

    @ViewBuilder private func resultsSection(_ accent: Color) -> some View {
        if !foundByTarget.isEmpty {
            ATCard(title: "Bulunanlar (\(foundByTarget.count)/\(targetLines.count))", accent: .green) {
                ForEach(targetLines.filter { foundByTarget[$0.id] != nil }) { t in
                    if let m = foundByTarget[t.id] {
                        HKOutBox(title: "\(shortHash(t.raw)) — \(m.info)", text: m.word, accent: .green)
                    }
                }
            }
        } else if finished && !running {
            Text("Hiçbiri bulunamadı. \(totalCount) deneme, \(fmtElapsed(elapsed)) sürdü.")
                .font(.footnote).foregroundColor(.gray)
        }
    }

    @ViewBuilder private func historySection(_ accent: Color) -> some View {
        ATCard(title: "Son bulunanlar", accent: accent) {
            if history.isEmpty {
                Text("veri yok (henüz kayıt yok)").font(.footnote).foregroundColor(.gray)
            } else {
                ForEach(history.prefix(20)) { h in
                    VStack(alignment: .leading, spacing: 1) {
                        Text(shortHash(h.hash)).font(.caption2).foregroundColor(.gray)
                        HStack {
                            Text(h.word).font(.footnote.bold())
                            Spacer()
                            Text(h.info).font(.caption2).foregroundColor(.gray)
                        }
                        Text(fmtDate(h.date)).font(.caption2).foregroundColor(.gray)
                    }
                    .padding(.vertical, 2)
                    .onTapGesture { UIPasteboard.general.string = h.word; Haptics.light() }
                }
                Button("Geçmişi temizle") {
                    HKHistory.clear()
                    history = []
                }.font(.caption).foregroundColor(.red)
            }
        }
    }

    // MARK: - Yardımcılar

    private func shortHash(_ s: String) -> String {
        s.count > 24 ? String(s.prefix(24)) + "…" : s
    }

    private func fmtElapsed(_ t: TimeInterval) -> String {
        let total = Int(t)
        return String(format: "%02d:%02d", total / 60, total % 60)
    }

    private func fmtDate(_ d: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "dd.MM HH:mm"
        f.locale = Locale(identifier: "tr_TR")
        return f.string(from: d)
    }

    private func dedupedLines(_ text: String) -> [String] {
        var seen = Set<String>()
        var out: [String] = []
        for line in text.components(separatedBy: .newlines) {
            let w = line.trimmingCharacters(in: .whitespaces)
            if !w.isEmpty && !seen.contains(w) {
                seen.insert(w)
                out.append(w)
            }
        }
        return out
    }

    private func recomputeTargets() {
        let lines = dedupedLines(hashInput)
        targetLines = lines.map { HKTargetLine(id: UUID(), raw: $0, detection: HKFormatDetector.validate($0)) }
        foundByTarget = [:]
        finished = false
    }

    // MARK: - Üretim / tahmin (cap dahil — Wordlist da artık sınırlı)

    private var estimatedTotal: Int? {
        switch mode {
        case 0:
            let words = dedupedLines(wordlistInput)
            guard !words.isEmpty else { return nil }
            let suf = dedupedLines(customSuffixInput)
            let pre = dedupedLines(customPrefixInput)
            let per = HKMutation.generate("ornek", enabled: mutationEnabled, customSuffixes: suf, customPrefixes: pre).count
            let (total, overflow) = words.count.multipliedReportingOverflow(by: per)
            return overflow ? Int.max : total
        case 1:
            return HKMaskGenerator.estimatedCount(maskInput)
        default:
            let a = dedupedLines(combListAInput)
            let b = dedupedLines(combListBInput)
            guard !a.isEmpty, !b.isEmpty else { return nil }
            let (total, overflow) = a.count.multipliedReportingOverflow(by: b.count)
            return overflow ? Int.max : total
        }
    }

    private func buildCandidateWords() -> [String]? {
        switch mode {
        case 0:
            let words = dedupedLines(wordlistInput)
            guard !words.isEmpty else { return nil }
            let suf = dedupedLines(customSuffixInput)
            let pre = dedupedLines(customPrefixInput)
            let per = HKMutation.generate("ornek", enabled: mutationEnabled, customSuffixes: suf, customPrefixes: pre).count
            let (total, overflow) = words.count.multipliedReportingOverflow(by: per)
            guard !overflow, total <= maxCandidates else { return nil }
            var expanded: [String] = []
            expanded.reserveCapacity(total)
            for w in words {
                expanded.append(contentsOf: HKMutation.generate(w, enabled: mutationEnabled, customSuffixes: suf, customPrefixes: pre))
            }
            return expanded.isEmpty ? nil : expanded
        case 1:
            return HKMaskGenerator.generate(maskInput, cap: maxCandidates)
        default:
            let a = dedupedLines(combListAInput)
            let b = dedupedLines(combListBInput)
            return HKCombinationGenerator.combine(a, b, separator: combSeparators[combSepIdx], cap: maxCandidates)
        }
    }

    // MARK: - Başlat / duraklat / durdur

    private func start() {
        error = ""
        finished = false
        foundByTarget = [:]
        triedCount = 0
        totalCount = 0
        startDate = Date()
        elapsed = 0
        lastRateTried = 0
        lastRateDate = Date()
        rate = 0

        recomputeTargets()
        let activeTargets = targetLines.compactMap { line -> HKMultiTarget? in
            guard let d = line.detection else { return nil }
            return HKMultiTarget(id: line.id, rawLabel: line.raw, detection: d, extra: sharedExtra.trimmingCharacters(in: .whitespaces))
        }
        guard !activeTargets.isEmpty else {
            error = "veri yok (geçerli/desteklenen hiç hash yok)"
            return
        }
        let needsExtraMissing = activeTargets.contains { $0.detection.needsExtra && $0.extra.isEmpty }
        if needsExtraMissing {
            error = "Bazı hedefler ek bilgi istiyor (ör. kullanıcı adı), doldurulmadan kırılamaz."
            return
        }

        guard let words = buildCandidateWords() else {
            error = "Kelime/kalıp/liste boş, geçersiz veya limiti (\(maxCandidates)) aşıyor."
            return
        }

        totalCount = words.count
        running = true
        paused = false
        Haptics.light()

        let j = HKCrackJob()
        job = j
        j.start(words: words, targets: activeTargets, speed: Int(speed),
                onMatch: { match in
                    DispatchQueue.main.async {
                        self.foundByTarget[match.targetId] = match
                        if let t = self.targetLines.first(where: { $0.id == match.targetId }) {
                            HKHistory.add(hash: t.raw, word: match.word, info: match.info)
                        }
                        Haptics.light()
                    }
                },
                onProgress: { n in
                    DispatchQueue.main.async { self.triedCount = min(n, self.totalCount) }
                },
                onFinish: { total in
                    DispatchQueue.main.async {
                        self.running = false
                        self.paused = false
                        self.triedCount = total
                        self.finished = true
                    }
                })
    }

    private func togglePause() {
        guard let j = job else { return }
        if paused {
            j.resume(); paused = false
        } else {
            j.pause(); paused = true
        }
    }

    private func stop() {
        job?.cancel()
        running = false
        paused = false
        finished = true
    }
}
