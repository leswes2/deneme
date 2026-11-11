import SwiftUI
import UIKit
import UniformTypeIdentifiers

// MARK: - Renk paleti
enum NXPalette {
    static let names = ["Yok", "Kırmızı", "Turuncu", "Sarı", "Yeşil", "Turkuaz", "Mavi", "Mor", "Pembe"]
    static let hex = ["", "E5484D", "F0883E", "E5B93A", "46A758", "2AA9A1", "3E7BEA", "8E5CD9", "D6409F"]
    static func color(_ i: Int) -> Color? { i > 0 && i < hex.count ? Color(hex: hex[i]) : nil }
}

// MARK: - Modeller
struct NXMeta: Codable { var color = 0; var pinned = false; var trashed = false }
struct NXNote: Identifiable {
    var name: String; var text: String; var modified: Date; var created: Date; var meta: NXMeta
    var id: String { name }
}
struct NXTagCount: Identifiable { let tag: String; let count: Int; var id: String { tag } }
enum NXFilter: Hashable { case all, pinned, trash, tag(String) }

enum NXTemplate: Int, CaseIterable, Identifiable {
    case blank, tasks, meeting, idea, journal
    var id: Int { rawValue }
    var title: String {
        switch self {
        case .blank: return "Boş not"
        case .tasks: return "Görev listesi"
        case .meeting: return "Toplantı notu"
        case .idea: return "Fikir"
        case .journal: return "Günlük"
        }
    }
    var icon: String {
        switch self {
        case .blank: return "doc"
        case .tasks: return "checklist"
        case .meeting: return "person.2"
        case .idea: return "lightbulb"
        case .journal: return "book"
        }
    }
    func body(_ date: String) -> String {
        switch self {
        case .blank: return ""
        case .tasks: return "# Görevler\n\n- [ ] \n- [ ] \n- [ ] \n"
        case .meeting: return "# Toplantı \(date)\n\n**Katılımcılar:** \n\n## Gündem\n- \n\n## Notlar\n\n## Aksiyonlar\n- [ ] \n"
        case .idea: return "# Fikir\n\n#fikir\n\n## Özet\n\n## Neden\n\n## Sonraki adım\n- [ ] \n"
        case .journal: return "# \(date)\n\n#günlük\n\n## Bugün\n\n## Minnettarlık\n- \n\n## Yarın için\n- [ ] \n"
        }
    }
}

// MARK: - Metin yardımcıları
let nxLinkRx = try! NSRegularExpression(pattern: #"\[\[([^\]\|#\n]+?)(?:[#\|][^\]\n]*)?\]\]"#)
let nxWikiRx = try! NSRegularExpression(pattern: #"\[\[([^\]\|\n]+?)(?:\|([^\]\n]+))?\]\]"#)
let nxTagRx = try! NSRegularExpression(pattern: #"(?<![\p{L}\p{N}_#/])#([\p{L}\p{N}_\-/]+)"#)
let nxNumRx = try! NSRegularExpression(pattern: #"^(\d+)[\.\)]\s+(.*)$"#)
let nxHeadScale: [CGFloat] = [1.7, 1.45, 1.25, 1.12, 1.0, 0.95]

func nxLinks(_ s: String) -> [String] {
    let ns = s as NSString
    return nxLinkRx.matches(in: s, range: NSRange(location: 0, length: ns.length)).map {
        ns.substring(with: $0.range(at: 1)).trimmingCharacters(in: .whitespaces)
    }
}
func nxTags(_ s: String) -> [String] {
    let ns = s as NSString
    var seen = Set<String>(), out = [String]()
    for m in nxTagRx.matches(in: s, range: NSRange(location: 0, length: ns.length)) {
        let t = ns.substring(with: m.range(at: 1))
        if t.rangeOfCharacter(from: .letters) != nil, seen.insert(t.lowercased()).inserted { out.append(t) }
    }
    return out
}
func nxWords(_ s: String) -> Int { s.split(whereSeparator: { $0.isWhitespace || $0.isNewline }).count }
func nxDesign(_ i: Int) -> Font.Design { i == 1 ? .serif : (i == 2 ? .monospaced : .default) }
func nxUIFont(_ size: CGFloat, _ design: Int) -> UIFont {
    let base = UIFont.systemFont(ofSize: size)
    if design == 1, let d = base.fontDescriptor.withDesign(.serif) { return UIFont(descriptor: d, size: size) }
    if design == 2 { return UIFont.monospacedSystemFont(ofSize: size, weight: .regular) }
    return base
}
func nxToday() -> String {
    let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd"
    return f.string(from: Date())
}
func nxSnippet(_ text: String, _ limit: Int = 140) -> String {
    var out = [String]()
    for l in text.components(separatedBy: "\n") {
        var t = l.trimmingCharacters(in: .whitespaces)
        if t.isEmpty || t.hasPrefix("```") { continue }
        while t.hasPrefix("#") || t.hasPrefix(">") || t.hasPrefix("-") || t.hasPrefix("*") { t.removeFirst() }
        t = t.replacingOccurrences(of: "[[", with: "").replacingOccurrences(of: "]]", with: "")
            .replacingOccurrences(of: "[ ]", with: "☐").replacingOccurrences(of: "[x]", with: "☑")
            .trimmingCharacters(in: .whitespaces)
        if !t.isEmpty { out.append(t) }
        if out.joined(separator: " ").count > limit { break }
    }
    return String(out.joined(separator: " ").prefix(limit))
}
func nxWikiToMarkdown(_ s: String) -> String {
    let ns = s as NSString
    var out = "", last = 0
    for m in nxWikiRx.matches(in: s, range: NSRange(location: 0, length: ns.length)) {
        out += ns.substring(with: NSRange(location: last, length: m.range.location - last))
        let full = ns.substring(with: m.range(at: 1)).trimmingCharacters(in: .whitespaces)
        let target = full.components(separatedBy: "#")[0].trimmingCharacters(in: .whitespaces)
        var label = full
        if m.range(at: 2).location != NSNotFound { label = ns.substring(with: m.range(at: 2)) }
        let enc = target.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? ""
        out += "[\(label)](darknote://open?n=\(enc))"
        last = m.range.location + m.range.length
    }
    out += ns.substring(from: last)
    return out
}
func nxInline(_ s: String) -> Text {
    let md = nxWikiToMarkdown(s)
    if let a = try? AttributedString(markdown: md, options: AttributedString.MarkdownParsingOptions(interpretedSyntax: .inlineOnlyPreservingWhitespace)) {
        return Text(a)
    }
    return Text(s)
}

// MARK: - Markdown blokları (önizleme)
enum NXBlock {
    case h(Int, String), para(String), bullet(Int, String), numbered(Int, String, String)
    case task(Bool, String, Int), quote(String), code(String), rule, gap
}
struct NXItem: Identifiable { let id: Int; let block: NXBlock }

func nxTaskMatch(_ t: String) -> (Bool, String)? {
    for mark in ["-", "*", "+"] {
        if t.hasPrefix(mark + " [ ] ") { return (false, String(t.dropFirst(6))) }
        if t.hasPrefix(mark + " [x] ") || t.hasPrefix(mark + " [X] ") { return (true, String(t.dropFirst(6))) }
    }
    return nil
}
func nxParse(_ text: String) -> [NXItem] {
    var items = [NXItem]()
    var inCode = false, codeStart = 0
    var code = [String]()
    for (i, raw) in text.components(separatedBy: "\n").enumerated() {
        let line = raw.replacingOccurrences(of: "\r", with: "")
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix("```") {
            if inCode { items.append(NXItem(id: codeStart, block: .code(code.joined(separator: "\n")))); code = []; inCode = false }
            else { inCode = true; codeStart = i }
            continue
        }
        if inCode { code.append(line); continue }
        if trimmed.isEmpty { items.append(NXItem(id: i, block: .gap)); continue }
        let indent = line.prefix(while: { $0 == " " || $0 == "\t" }).count / 2
        var done = false
        for n in 1...6 where trimmed.hasPrefix(String(repeating: "#", count: n) + " ") {
            items.append(NXItem(id: i, block: .h(n, String(trimmed.dropFirst(n + 1))))); done = true; break
        }
        if done { continue }
        if let t = nxTaskMatch(trimmed) { items.append(NXItem(id: i, block: .task(t.0, t.1, i))); continue }
        if trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") || trimmed.hasPrefix("+ ") {
            items.append(NXItem(id: i, block: .bullet(indent, String(trimmed.dropFirst(2))))); continue
        }
        let ns = trimmed as NSString
        if let m = nxNumRx.firstMatch(in: trimmed, range: NSRange(location: 0, length: ns.length)) {
            items.append(NXItem(id: i, block: .numbered(indent, ns.substring(with: m.range(at: 1)), ns.substring(with: m.range(at: 2))))); continue
        }
        if trimmed.hasPrefix(">") { items.append(NXItem(id: i, block: .quote(String(trimmed.dropFirst(1)).trimmingCharacters(in: .whitespaces)))); continue }
        if trimmed.count >= 3, Set(trimmed).count == 1, let c = trimmed.first, "-*_".contains(c) { items.append(NXItem(id: i, block: .rule)); continue }
        items.append(NXItem(id: i, block: .para(trimmed)))
    }
    if inCode { items.append(NXItem(id: codeStart, block: .code(code.joined(separator: "\n")))) }
    return items
}

// MARK: - Depo (dosya sistemi)
final class NXStore: ObservableObject {
    @Published var notes = [NXNote]()
    private var metas = [String: NXMeta]()
    private let dir: URL

    init() {
        let base = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        dir = base.appendingPathComponent("DarkNotes", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        if let d = try? Data(contentsOf: dir.appendingPathComponent(".meta.json")),
           let m = try? JSONDecoder().decode([String: NXMeta].self, from: d) { metas = m }
        reload()
        if notes.isEmpty {
            create("Hoş geldin", text: "# Hoş geldin\n\nBu bir not defteri. Notlar telefonda `.md` dosyası olarak saklanır.\n\n## Neler yapabilirsin\n- Başka nota bağlantı: [[Fikirler]] yaz, dokununca not açılır\n- Etiket: #başlangıç\n- **kalın**, *italik*, `kod`\n\n## Görevler\n- [ ] Önizlemede bu kutuya dokun\n- [x] Bu görev tamam\n\n> Yukarıdaki çubuktan sıralama, görünüm ve yazı boyutunu ayarla.\n")
        }
    }
    func url(_ name: String) -> URL { dir.appendingPathComponent(name).appendingPathExtension("md") }
    private func saveMeta() {
        if let d = try? JSONEncoder().encode(metas) { try? d.write(to: dir.appendingPathComponent(".meta.json"), options: .atomic) }
    }
    func reload() {
        let keys: [URLResourceKey] = [.contentModificationDateKey, .creationDateKey]
        let urls = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles])) ?? []
        var out = [NXNote]()
        for u in urls where u.pathExtension.lowercased() == "md" {
            let name = u.deletingPathExtension().lastPathComponent
            let text = (try? String(contentsOf: u, encoding: .utf8)) ?? ""
            let v = try? u.resourceValues(forKeys: Set(keys))
            out.append(NXNote(name: name, text: text, modified: v?.contentModificationDate ?? Date(), created: v?.creationDate ?? Date(), meta: metas[name] ?? NXMeta()))
        }
        notes = out
    }
    static func clean(_ s: String) -> String {
        let bad = CharacterSet(charactersIn: "/\\:*?\"<>|#^[]")
        var t = s.components(separatedBy: bad).joined(separator: "-").trimmingCharacters(in: .whitespacesAndNewlines)
        while t.hasPrefix(".") { t.removeFirst() }
        return String(t.prefix(80))
    }
    func exists(_ n: String) -> Bool { notes.contains { $0.name.lowercased() == n.lowercased() } }
    func note(_ n: String) -> NXNote? { notes.first { $0.name.lowercased() == n.lowercased() } }
    func uniqueName(_ base: String) -> String {
        let c = NXStore.clean(base)
        let b = c.isEmpty ? "Adsız" : c
        var n = b, i = 2
        while exists(n) { n = "\(b) \(i)"; i += 1 }
        return n
    }
    @discardableResult
    func create(_ name: String, text: String = "") -> String {
        let n = uniqueName(name)
        try? text.write(to: url(n), atomically: true, encoding: .utf8)
        let now = Date()
        notes.append(NXNote(name: n, text: text, modified: now, created: now, meta: NXMeta()))
        return n
    }
    func save(_ name: String, _ text: String) {
        guard let i = notes.firstIndex(where: { $0.name == name }) else { return }
        if notes[i].text == text { return }
        try? text.write(to: url(name), atomically: true, encoding: .utf8)
        notes[i].text = text; notes[i].modified = Date()
    }
    func updateMeta(_ name: String, _ f: (inout NXMeta) -> Void) {
        var m = metas[name] ?? NXMeta()
        f(&m); metas[name] = m
        if let i = notes.firstIndex(where: { $0.name == name }) { notes[i].meta = m }
        saveMeta()
    }
    func rename(_ old: String, to new: String) -> String? {
        let n = NXStore.clean(new)
        if n.isEmpty || n == old { return old }
        if exists(n) && n.lowercased() != old.lowercased() { return nil }
        do { try FileManager.default.moveItem(at: url(old), to: url(n)) } catch { return nil }
        if let i = notes.firstIndex(where: { $0.name == old }) { notes[i].name = n }
        if let m = metas.removeValue(forKey: old) { metas[n] = m }
        saveMeta()
        for i in notes.indices where notes[i].name != n {
            var t = notes[i].text
            var changed = false
            for (a, b) in [("[[\(old)]]", "[[\(n)]]"), ("[[\(old)|", "[[\(n)|"), ("[[\(old)#", "[[\(n)#")] where t.contains(a) {
                t = t.replacingOccurrences(of: a, with: b); changed = true
            }
            if changed { notes[i].text = t; try? t.write(to: url(notes[i].name), atomically: true, encoding: .utf8) }
        }
        return n
    }
    func trash(_ name: String) { updateMeta(name) { $0.trashed = true; $0.pinned = false } }
    func restore(_ name: String) { updateMeta(name) { $0.trashed = false } }
    func permDelete(_ name: String) {
        try? FileManager.default.removeItem(at: url(name))
        notes.removeAll { $0.name == name }
        metas.removeValue(forKey: name); saveMeta()
    }
    func emptyTrash() {
        for n in notes.filter({ $0.meta.trashed }) { permDelete(n.name) }
    }
    @discardableResult
    func duplicate(_ name: String) -> String? {
        guard let n = note(name) else { return nil }
        return create(name + " kopya", text: n.text)
    }
    func backlinks(to name: String) -> [String] {
        let low = name.lowercased()
        var out = [String]()
        for n in notes where !n.meta.trashed && n.name.lowercased() != low {
            if nxLinks(n.text).contains(where: { $0.lowercased() == low }) { out.append(n.name) }
        }
        return out.sorted()
    }
    func tagCounts() -> [NXTagCount] {
        var d = [String: Int]()
        for n in notes where !n.meta.trashed { for t in nxTags(n.text) { d[t.lowercased(), default: 0] += 1 } }
        return d.map { NXTagCount(tag: $0.key, count: $0.value) }.sorted { $0.count != $1.count ? $0.count > $1.count : $0.tag < $1.tag }
    }
    func importFiles(_ urls: [URL]) -> Int {
        var c = 0
        for u in urls {
            let ok = u.startAccessingSecurityScopedResource()
            defer { if ok { u.stopAccessingSecurityScopedResource() } }
            if let t = try? String(contentsOf: u, encoding: .utf8) {
                create(u.deletingPathExtension().lastPathComponent, text: t); c += 1
            }
        }
        return c
    }
    func exportURLs() -> [URL] { notes.filter { !$0.meta.trashed }.map { url($0.name) } }
}

// MARK: - UITextView sarmalayıcı (imleç konumunu bilen düzenleyici)
final class NXEditorProxy: ObservableObject {
    weak var tv: UITextView?
    private func notify() { if let t = tv { t.delegate?.textViewDidChange?(t) } }
    func wrap(_ m: String) {
        guard let tv = tv else { return }
        let r = tv.selectedRange
        if r.length > 0 {
            let sel = (tv.text as NSString).substring(with: r)
            tv.insertText(m + sel + m)
        } else {
            tv.insertText(m + m)
            tv.selectedRange = NSRange(location: r.location + (m as NSString).length, length: 0)
        }
        notify()
    }
    func linePrefix(_ p: String) {
        guard let tv = tv else { return }
        let ns = tv.text as NSString
        let r = tv.selectedRange
        let lr = ns.lineRange(for: NSRange(location: min(r.location, ns.length), length: 0))
        let plen = (p as NSString).length
        if ns.substring(with: lr).hasPrefix(p) {
            tv.selectedRange = NSRange(location: lr.location, length: plen)
            tv.insertText("")
            tv.selectedRange = NSRange(location: max(lr.location, r.location - plen), length: 0)
        } else {
            tv.selectedRange = NSRange(location: lr.location, length: 0)
            tv.insertText(p)
            tv.selectedRange = NSRange(location: r.location + plen, length: 0)
        }
        notify()
    }
    func insert(_ s: String, back: Int = 0) {
        guard let tv = tv else { return }
        tv.insertText(s)
        if back > 0 { tv.selectedRange = NSRange(location: max(0, tv.selectedRange.location - back), length: 0) }
        notify()
    }
    func makeBar() -> UIView {
        let host = UIView(frame: CGRect(x: 0, y: 0, width: 320, height: 46))
        host.backgroundColor = .secondarySystemBackground
        host.autoresizingMask = [.flexibleWidth]
        let scroll = UIScrollView(frame: host.bounds)
        scroll.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        scroll.showsHorizontalScrollIndicator = false
        let stack = UIStackView()
        stack.axis = .horizontal; stack.spacing = 6; stack.alignment = .center
        stack.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor, constant: 8),
            stack.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor, constant: -8),
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
            stack.heightAnchor.constraint(equalTo: scroll.frameLayoutGuide.heightAnchor)])
        func add(_ title: String, _ act: @escaping () -> Void) {
            let b = UIButton(type: .system, primaryAction: UIAction { _ in act() })
            b.setTitle(title, for: .normal)
            b.titleLabel?.font = .systemFont(ofSize: 16, weight: .semibold)
            b.backgroundColor = .tertiarySystemFill
            b.layer.cornerRadius = 8
            b.widthAnchor.constraint(greaterThanOrEqualToConstant: 38).isActive = true
            b.heightAnchor.constraint(equalToConstant: 32).isActive = true
            stack.addArrangedSubview(b)
        }
        add("⌄") { [weak self] in self?.tv?.resignFirstResponder() }
        add("B") { [weak self] in self?.wrap("**") }
        add("I") { [weak self] in self?.wrap("*") }
        add("~~") { [weak self] in self?.wrap("~~") }
        add("H") { [weak self] in self?.linePrefix("## ") }
        add("•") { [weak self] in self?.linePrefix("- ") }
        add("☐") { [weak self] in self?.linePrefix("- [ ] ") }
        add("1.") { [weak self] in self?.linePrefix("1. ") }
        add("❝") { [weak self] in self?.linePrefix("> ") }
        add("[[ ]]") { [weak self] in self?.insert("[[]]", back: 2) }
        add("#") { [weak self] in self?.insert("#") }
        add("</>") { [weak self] in self?.wrap("`") }
        add("```") { [weak self] in self?.insert("```\n\n```", back: 4) }
        host.addSubview(scroll)
        return host
    }
}
struct NXTextView: UIViewRepresentable {
    @Binding var text: String
    var size: CGFloat
    var design: Int
    var spacing: CGFloat
    var proxy: NXEditorProxy

    func makeCoordinator() -> Coord { Coord(self) }
    final class Coord: NSObject, UITextViewDelegate {
        var parent: NXTextView
        var styleKey = ""
        init(_ p: NXTextView) { parent = p }
        func textViewDidChange(_ tv: UITextView) { parent.text = tv.text }
    }
    private var key: String { "\(size)|\(design)|\(spacing)" }
    private func applyStyle(_ tv: UITextView) {
        let p = NSMutableParagraphStyle(); p.lineSpacing = spacing
        let attrs: [NSAttributedString.Key: Any] = [.font: nxUIFont(size, design), .paragraphStyle: p, .foregroundColor: UIColor.label]
        tv.typingAttributes = attrs
        if tv.textStorage.length > 0 { tv.textStorage.setAttributes(attrs, range: NSRange(location: 0, length: tv.textStorage.length)) }
    }
    func makeUIView(context: Context) -> UITextView {
        let tv = UITextView()
        tv.delegate = context.coordinator
        tv.backgroundColor = .clear
        tv.alwaysBounceVertical = true
        tv.keyboardDismissMode = .interactive
        tv.textContainerInset = UIEdgeInsets(top: 8, left: 4, bottom: 24, right: 4)
        tv.inputAccessoryView = proxy.makeBar()
        proxy.tv = tv
        tv.text = text
        applyStyle(tv)
        context.coordinator.styleKey = key
        return tv
    }
    func updateUIView(_ tv: UITextView, context: Context) {
        context.coordinator.parent = self
        proxy.tv = tv
        if tv.markedTextRange == nil && tv.text != text {
            let sel = tv.selectedRange
            tv.text = text
            applyStyle(tv)
            tv.selectedRange = NSRange(location: min(sel.location, (text as NSString).length), length: 0)
        }
        if context.coordinator.styleKey != key { context.coordinator.styleKey = key; applyStyle(tv) }
    }
}

// MARK: - Önizleme
struct NXPreview: View {
    let text: String
    let size: CGFloat
    let design: Int
    let spacing: CGFloat
    let accent: Color
    let onToggle: (Int) -> Void
    let onOpen: (String) -> Void

    var body: some View {
        let d = nxDesign(design)
        VStack(alignment: .leading, spacing: 4 + spacing) {
            ForEach(nxParse(text)) { it in row(it.block, d) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .environment(\.openURL, OpenURLAction { url in
            guard url.scheme == "darknote" else { return .systemAction }
            let n = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "n" })?.value
            if let n = n { onOpen(n) }
            return .handled
        })
    }
    @ViewBuilder private func row(_ b: NXBlock, _ d: Font.Design) -> some View {
        let f = Font.system(size: size, design: d)
        switch b {
        case .h(let n, let s):
            nxInline(s).font(.system(size: size * nxHeadScale[min(max(n, 1), 6) - 1], weight: .bold, design: d))
                .padding(.top, n <= 2 ? 8 : 2)
        case .para(let s):
            nxInline(s).font(f)
        case .bullet(let ind, let s):
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("•").font(f).foregroundColor(accent)
                nxInline(s).font(f)
            }.padding(.leading, CGFloat(ind) * 16)
        case .numbered(let ind, let n, let s):
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(n).").font(f).foregroundColor(accent)
                nxInline(s).font(f)
            }.padding(.leading, CGFloat(ind) * 16)
        case .task(let done, let s, let line):
            Button { Haptics.light(); onToggle(line) } label: {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Image(systemName: done ? "checkmark.circle.fill" : "circle").foregroundColor(done ? accent : .gray)
                    nxInline(s).font(f).strikethrough(done).foregroundColor(done ? .gray : .primary)
                }
            }.buttonStyle(.plain)
        case .quote(let s):
            HStack(spacing: 8) {
                Rectangle().fill(accent).frame(width: 3)
                nxInline(s).font(f).italic().foregroundColor(.secondary)
            }
        case .code(let s):
            Text(s).font(.system(size: size * 0.85, design: .monospaced))
                .padding(8).frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.gray.opacity(0.18)).cornerRadius(8)
        case .rule:
            Divider().padding(.vertical, 4)
        case .gap:
            Spacer().frame(height: 4)
        }
    }
}

// MARK: - Not düzenleyici
struct NXEditorView: View {
    @ObservedObject var store: NXStore
    @State var name: String
    @State private var title: String
    @State private var text: String
    @State private var preview: Bool
    @State private var jump: String?
    @State private var showBack = false
    @State private var shareURL: URL?
    @State private var saveTask: Task<Void, Never>?
    @StateObject private var proxy = NXEditorProxy()
    @Environment(\.presentationMode) private var pm
    @AppStorage("accentHex") private var accentHex = Theme.defaultHex
    @AppStorage("nx.fontSize") private var fontSize = 17.0
    @AppStorage("nx.font") private var fontDesign = 0
    @AppStorage("nx.spacing") private var lineSpacing = 4.0

    init(store: NXStore, name: String) {
        _store = ObservedObject(wrappedValue: store)
        _name = State(initialValue: name)
        _title = State(initialValue: name)
        _text = State(initialValue: store.note(name)?.text ?? "")
        _preview = State(initialValue: UserDefaults.standard.bool(forKey: "nx.startPreview"))
    }
    private var accent: Color { Color(hex: accentHex) }
    private var current: NXNote? { store.note(name) }
    private var backs: [String] { store.backlinks(to: name) }

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 600_000_000)
            if !Task.isCancelled { store.save(name, text) }
        }
    }
    private func commitRename() {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty || t == name { title = name; return }
        store.save(name, text)
        if let n = store.rename(name, to: t) { name = n; title = n; Haptics.success() } else { title = name; Haptics.error() }
    }
    private func openLink(_ n: String) {
        store.save(name, text)
        let target = store.note(n)?.name ?? store.create(n)
        jump = target
    }
    private func toggleTask(_ line: Int) {
        var lines = text.components(separatedBy: "\n")
        guard line < lines.count else { return }
        if let r = lines[line].range(of: "[ ]") { lines[line].replaceSubrange(r, with: "[x]") }
        else if let r = lines[line].range(of: "[x]", options: .caseInsensitive) { lines[line].replaceSubrange(r, with: "[ ]") }
        text = lines.joined(separator: "\n")
    }

    var body: some View {
        VStack(spacing: 0) {
            TextField("Başlık", text: $title)
                .font(.system(size: 22, weight: .bold)).submitLabel(.done)
                .onSubmit { commitRename() }
                .padding(.horizontal, 12).padding(.top, 8)
            if preview {
                ScrollView {
                    NXPreview(text: text, size: CGFloat(fontSize), design: fontDesign, spacing: CGFloat(lineSpacing), accent: accent,
                              onToggle: { toggleTask($0) }, onOpen: { openLink($0) })
                        .padding(12)
                }
            } else {
                NXTextView(text: $text, size: CGFloat(fontSize), design: fontDesign, spacing: CGFloat(lineSpacing), proxy: proxy)
                    .padding(.horizontal, 8)
            }
            HStack {
                let w = nxWords(text)
                Text("\(w) kelime · \(text.count) karakter · ~\(max(1, w / 200)) dk").font(.caption2).foregroundColor(.gray)
                Spacer()
                Button { showBack = true } label: {
                    Label("\(backs.count)", systemImage: "arrow.turn.up.left").font(.caption)
                }.foregroundColor(backs.isEmpty ? .gray : accent)
            }.padding(.horizontal, 12).padding(.vertical, 6)
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("", selection: $preview) {
                    Text("Düzenle").tag(false)
                    Text("Önizleme").tag(true)
                }.pickerStyle(.segmented).frame(width: 190)
            }
            ToolbarItem(placement: .navigationBarTrailing) { moreMenu }
        }
        .onChange(of: text) { _ in scheduleSave() }
        .onChange(of: preview) { _ in
            UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        }
        .onDisappear { commitRename(); store.save(name, text) }
        .background(
            NavigationLink(destination: Group { if let j = jump { NXEditorView(store: store, name: j) } },
                           isActive: Binding(get: { jump != nil }, set: { if !$0 { jump = nil } })) { EmptyView() }
        )
        .sheet(isPresented: $showBack) { backSheet }
        .sheet(isPresented: Binding(get: { shareURL != nil }, set: { if !$0 { shareURL = nil } })) {
            if let u = shareURL { ActivityView(items: [u]) }
        }
    }

    private var moreMenu: some View {
        Menu {
            Button { store.updateMeta(name) { $0.pinned.toggle() } } label: {
                Label(current?.meta.pinned == true ? "Sabitlemeyi kaldır" : "Sabitle", systemImage: "pin")
            }
            Menu {
                ForEach(0..<NXPalette.names.count, id: \.self) { i in
                    Button { store.updateMeta(name) { $0.color = i } } label: {
                        Label(NXPalette.names[i], systemImage: current?.meta.color == i ? "checkmark" : "circle")
                    }
                }
            } label: { Label("Renk", systemImage: "paintpalette") }
            Button { fontSize = min(34, fontSize + 1) } label: { Label("Yazıyı büyüt", systemImage: "textformat.size.larger") }
            Button { fontSize = max(12, fontSize - 1) } label: { Label("Yazıyı küçült", systemImage: "textformat.size.smaller") }
            Button { store.save(name, text); shareURL = store.url(name) } label: { Label("Dışa aktar (.md)", systemImage: "square.and.arrow.up") }
            Button { store.save(name, text); store.duplicate(name); Haptics.success() } label: { Label("Çoğalt", systemImage: "plus.square.on.square") }
            Button(role: .destructive) {
                store.save(name, text); store.trash(name); Haptics.success()
                pm.wrappedValue.dismiss()
            } label: { Label("Çöpe at", systemImage: "trash") }
        } label: { Image(systemName: "ellipsis.circle") }
    }
    private var backSheet: some View {
        NavigationView {
            List {
                if backs.isEmpty { Text("Bu notu anan başka not yok.").foregroundColor(.gray) }
                ForEach(backs, id: \.self) { n in
                    Button {
                        showBack = false
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { jump = n }
                    } label: { Label(n, systemImage: "doc.text") }
                }
            }
            .navigationTitle("Bağlantılar")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button("Bitti") { showBack = false } } }
        }
    }
}

// MARK: - Liste satırı ve kart
struct NXRow: View {
    let note: NXNote
    let accent: Color
    var body: some View {
        HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 2).fill(NXPalette.color(note.meta.color) ?? Color.clear).frame(width: 4)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 4) {
                    if note.meta.pinned { Image(systemName: "pin.fill").font(.caption2).foregroundColor(accent) }
                    Text(note.name).font(.headline).lineLimit(1)
                }
                let s = nxSnippet(note.text)
                if !s.isEmpty { Text(s).font(.subheadline).foregroundColor(.secondary).lineLimit(2) }
                HStack(spacing: 6) {
                    Text(note.modified.formatted(date: .abbreviated, time: .shortened)).font(.caption2).foregroundColor(.gray)
                    ForEach(Array(nxTags(note.text).prefix(3)), id: \.self) { t in
                        Text("#\(t)").font(.caption2).foregroundColor(accent)
                    }
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .padding(.vertical, 4)
    }
}
struct NXCard: View {
    let note: NXNote
    let accent: Color
    var body: some View {
        let c = NXPalette.color(note.meta.color)
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 4) {
                if note.meta.pinned { Image(systemName: "pin.fill").font(.caption2).foregroundColor(accent) }
                Text(note.name).font(.headline).lineLimit(2)
            }
            Text(nxSnippet(note.text, 180)).font(.footnote).foregroundColor(.secondary).lineLimit(5)
            Spacer(minLength: 0)
            Text(note.modified.formatted(date: .abbreviated, time: .omitted)).font(.caption2).foregroundColor(.gray)
        }
        .frame(maxWidth: .infinity, minHeight: 120, alignment: .topLeading)
        .padding(12)
        .background((c ?? Color.gray).opacity(c == nil ? 0.15 : 0.28))
        .cornerRadius(14)
    }
}

// MARK: - Seçenekler
struct NXOptionsView: View {
    @ObservedObject var store: NXStore
    var onImport: () -> Void
    var onExport: () -> Void
    @Environment(\.presentationMode) private var pm
    @AppStorage("nx.fontSize") private var fontSize = 17.0
    @AppStorage("nx.font") private var fontDesign = 0
    @AppStorage("nx.spacing") private var lineSpacing = 4.0
    @AppStorage("nx.sort") private var sort = 0
    @AppStorage("nx.grid") private var grid = false
    @AppStorage("nx.startPreview") private var startPreview = false
    @State private var confirm = false

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("Yazı")) {
                    Text("Örnek metin: Hızlı kahverengi tilki.")
                        .font(.system(size: CGFloat(fontSize), design: nxDesign(fontDesign)))
                    HStack { Text("Boyut \(Int(fontSize))"); Slider(value: $fontSize, in: 12...32, step: 1) }
                    HStack { Text("Satır aralığı \(Int(lineSpacing))"); Slider(value: $lineSpacing, in: 0...14, step: 1) }
                    Picker("Yazı tipi", selection: $fontDesign) {
                        Text("Sistem").tag(0); Text("Serif").tag(1); Text("Mono").tag(2)
                    }.pickerStyle(.segmented)
                }
                Section(header: Text("Görünüm")) {
                    Toggle("Kart görünümü", isOn: $grid)
                    Toggle("Notları önizlemede aç", isOn: $startPreview)
                    Picker("Sıralama", selection: $sort) {
                        Text("Son düzenlenen").tag(0); Text("Oluşturulma").tag(1); Text("Ada göre").tag(2)
                    }
                }
                Section(header: Text("Not defteri"), footer: Text("Notlar uygulamanın Documents/DarkNotes klasöründe .md dosyası olarak durur. Yedeklemek için dışa aktar.")) {
                    Text("\(store.notes.filter { !$0.meta.trashed }.count) not · \(store.notes.filter { $0.meta.trashed }.count) çöpte")
                    Button { pm.wrappedValue.dismiss(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { onImport() } } label: {
                        Label("Dosya içe aktar (.md / .txt)", systemImage: "square.and.arrow.down")
                    }
                    Button { pm.wrappedValue.dismiss(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { onExport() } } label: {
                        Label("Tüm notları dışa aktar", systemImage: "square.and.arrow.up")
                    }
                    Button(role: .destructive) { confirm = true } label: { Label("Çöp kutusunu boşalt", systemImage: "trash") }
                }
            }
            .navigationTitle("Not seçenekleri")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button("Bitti") { pm.wrappedValue.dismiss() } } }
            .alert("Çöp kutusu boşaltılsın mı?", isPresented: $confirm) {
                Button("Boşalt", role: .destructive) { store.emptyTrash(); Haptics.success() }
                Button("Vazgeç", role: .cancel) {}
            } message: { Text("Çöpteki notlar kalıcı silinir.") }
        }
    }
}

// MARK: - Notlar sekmesi
struct NXNotesView: View {
    @StateObject private var store = NXStore()
    @AppStorage("accentHex") private var accentHex = Theme.defaultHex
    @AppStorage("nx.sort") private var sort = 0
    @AppStorage("nx.grid") private var grid = false
    @State private var filter = NXFilter.all
    @State private var query = ""
    @State private var openName: String?
    @State private var showOptions = false
    @State private var showImport = false
    @State private var showShare = false
    @State private var shareItems: [Any] = []
    @State private var confirmEmpty = false

    private var accent: Color { Color(hex: accentHex) }
    private var trashCount: Int { store.notes.filter { $0.meta.trashed }.count }

    private var visible: [NXNote] {
        var a = [NXNote]()
        for n in store.notes {
            if filter == .trash { if !n.meta.trashed { continue } } else if n.meta.trashed { continue }
            if filter == .pinned && !n.meta.pinned { continue }
            if case .tag(let t) = filter {
                if !nxTags(n.text).contains(where: { $0.lowercased() == t }) { continue }
            }
            a.append(n)
        }
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        if !q.isEmpty {
            if q.hasPrefix("#") {
                let t = String(q.dropFirst())
                a = a.filter { n in nxTags(n.text).contains(where: { $0.lowercased().hasPrefix(t) }) }
            } else {
                a = a.filter { n in n.name.lowercased().contains(q) || n.text.lowercased().contains(q) }
            }
        }
        let s = sort
        a.sort { x, y in
            if x.meta.pinned != y.meta.pinned { return x.meta.pinned }
            switch s {
            case 1: return x.created > y.created
            case 2: return x.name.localizedCaseInsensitiveCompare(y.name) == .orderedAscending
            default: return x.modified > y.modified
            }
        }
        return a
    }

    private func open(_ n: NXNote) {
        if n.meta.trashed { Haptics.light(); return }
        Haptics.light(); openName = n.name
    }
    private func newNote(_ t: NXTemplate) {
        let n = store.create(t == .blank ? "Yeni not" : t.title, text: t.body(nxToday()))
        Haptics.success(); openName = n
    }
    private func openDaily() {
        let n = nxToday()
        if let ex = store.note(n) { openName = ex.name } else { openName = store.create(n, text: NXTemplate.journal.body(n)) }
        Haptics.light()
    }
    private func share(_ urls: [URL]) { shareItems = urls; showShare = true }

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                chipBar
                if filter == .trash { trashBanner }
                if visible.isEmpty { emptyState }
                else if grid { gridBody }
                else { listBody }
            }
            .navigationTitle("Notlar")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Ara veya #etiket")
            .toolbar { toolbarContent }
            .background(
                NavigationLink(destination: Group { if let n = openName { NXEditorView(store: store, name: n) } },
                               isActive: Binding(get: { openName != nil }, set: { if !$0 { openName = nil } })) { EmptyView() }
            )
        }
        .navigationViewStyle(.stack)
        .sheet(isPresented: $showOptions) {
            NXOptionsView(store: store, onImport: { showImport = true }, onExport: { share(store.exportURLs()) })
        }
        .sheet(isPresented: $showShare) { ActivityView(items: shareItems) }
        .fileImporter(isPresented: $showImport,
                      allowedContentTypes: [.plainText, .text, UTType(filenameExtension: "md") ?? .plainText],
                      allowsMultipleSelection: true) { res in
            if case .success(let urls) = res { _ = store.importFiles(urls); Haptics.success() }
        }
        .alert("Çöp kutusu boşaltılsın mı?", isPresented: $confirmEmpty) {
            Button("Boşalt", role: .destructive) { store.emptyTrash(); Haptics.success() }
            Button("Vazgeç", role: .cancel) {}
        } message: { Text("Çöpteki notlar kalıcı silinir.") }
    }

    @ToolbarContentBuilder private var toolbarContent: some ToolbarContent {
        ToolbarItem(placement: .navigationBarLeading) {
            Menu {
                Picker("Sırala", selection: $sort) {
                    Text("Son düzenlenen").tag(0); Text("Oluşturulma").tag(1); Text("Ada göre").tag(2)
                }
                Button { grid.toggle() } label: {
                    Label(grid ? "Liste görünümü" : "Kart görünümü", systemImage: grid ? "list.bullet" : "square.grid.2x2")
                }
            } label: { Image(systemName: "arrow.up.arrow.down.circle") }
        }
        ToolbarItemGroup(placement: .navigationBarTrailing) {
            Button { openDaily() } label: { Image(systemName: "calendar") }
            Menu {
                ForEach(NXTemplate.allCases) { t in
                    Button { newNote(t) } label: { Label(t.title, systemImage: t.icon) }
                }
            } label: { Image(systemName: "square.and.pencil") } primaryAction: { newNote(.blank) }
            Button { showOptions = true } label: { Image(systemName: "slider.horizontal.3") }
        }
    }

    private var chipBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                chip("Tümü", filter == .all) { filter = .all }
                chip("Sabit", filter == .pinned) { filter = .pinned }
                ForEach(store.tagCounts()) { t in
                    chip("#\(t.tag) \(t.count)", filter == .tag(t.tag)) { filter = .tag(t.tag) }
                }
                chip("Çöp \(trashCount)", filter == .trash) { filter = .trash }
            }.padding(.horizontal, 10).padding(.vertical, 6)
        }
    }
    private func chip(_ title: String, _ on: Bool, _ action: @escaping () -> Void) -> some View {
        Button { Haptics.light(); withAnimation(Theme.spring) { action() } } label: {
            Text(title).font(.footnote.weight(.medium))
                .padding(.horizontal, 12).padding(.vertical, 6)
                .background(on ? accent : Color.gray.opacity(0.2))
                .foregroundColor(on ? .white : .primary)
                .cornerRadius(16)
        }
    }
    private var trashBanner: some View {
        HStack {
            Text("Kaydırarak geri yükle veya kalıcı sil.").font(.caption).foregroundColor(.gray)
            Spacer()
            if trashCount > 0 { Button("Boşalt") { confirmEmpty = true }.font(.caption).foregroundColor(.red) }
        }.padding(.horizontal, 12).padding(.bottom, 4)
    }
    private var emptyState: some View {
        VStack(spacing: 8) {
            Spacer()
            Image(systemName: "note.text").font(.system(size: 40)).foregroundColor(.gray)
            Text(query.isEmpty ? (filter == .trash ? "Çöp kutusu boş." : "Henüz not yok.") : "Sonuç bulunamadı.").foregroundColor(.gray)
            if query.isEmpty && filter != .trash { Text("Sağ üstteki kalem simgesine bas.").font(.caption).foregroundColor(.gray) }
            Spacer()
        }.frame(maxWidth: .infinity)
    }
    private var listBody: some View {
        List {
            ForEach(visible) { n in
                Button { open(n) } label: { NXRow(note: n, accent: accent) }
                    .buttonStyle(.plain)
                    .contextMenu { menu(n) }
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) { trailing(n) }
                    .swipeActions(edge: .leading) { leading(n) }
            }
        }.listStyle(.plain)
    }
    private var gridBody: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(visible) { n in
                    Button { open(n) } label: { NXCard(note: n, accent: accent) }
                        .buttonStyle(.plain)
                        .contextMenu { menu(n) }
                }
            }.padding(10)
        }
    }
    @ViewBuilder private func trailing(_ n: NXNote) -> some View {
        if n.meta.trashed {
            Button(role: .destructive) { store.permDelete(n.name); Haptics.success() } label: { Label("Kalıcı sil", systemImage: "trash.slash") }
        } else {
            Button(role: .destructive) { store.trash(n.name); Haptics.success() } label: { Label("Çöpe at", systemImage: "trash") }
        }
    }
    @ViewBuilder private func leading(_ n: NXNote) -> some View {
        if n.meta.trashed {
            Button { store.restore(n.name); Haptics.success() } label: { Label("Geri yükle", systemImage: "arrow.uturn.backward") }.tint(.green)
        } else {
            Button { store.updateMeta(n.name) { $0.pinned.toggle() } } label: { Label(n.meta.pinned ? "Çöz" : "Sabitle", systemImage: "pin") }.tint(.orange)
        }
    }
    @ViewBuilder private func menu(_ n: NXNote) -> some View {
        if n.meta.trashed {
            Button { store.restore(n.name); Haptics.success() } label: { Label("Geri yükle", systemImage: "arrow.uturn.backward") }
            Button(role: .destructive) { store.permDelete(n.name); Haptics.success() } label: { Label("Kalıcı sil", systemImage: "trash.slash") }
        } else {
            Button { store.updateMeta(n.name) { $0.pinned.toggle() } } label: { Label(n.meta.pinned ? "Sabitlemeyi kaldır" : "Sabitle", systemImage: "pin") }
            Menu {
                ForEach(0..<NXPalette.names.count, id: \.self) { i in
                    Button { store.updateMeta(n.name) { $0.color = i } } label: {
                        Label(NXPalette.names[i], systemImage: n.meta.color == i ? "checkmark" : "circle")
                    }
                }
            } label: { Label("Renk", systemImage: "paintpalette") }
            Button { store.duplicate(n.name); Haptics.success() } label: { Label("Çoğalt", systemImage: "plus.square.on.square") }
            Button { share([store.url(n.name)]) } label: { Label("Dışa aktar (.md)", systemImage: "square.and.arrow.up") }
            Button(role: .destructive) { store.trash(n.name); Haptics.success() } label: { Label("Çöpe at", systemImage: "trash") }
        }
    }
}
