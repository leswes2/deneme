import Foundation

private let obLinkRx = try! NSRegularExpression(pattern: #"\[\[([^\]\|#\n]+?)(?:[#\|][^\]\n]*)?\]\]"#)
private let obTagRx = try! NSRegularExpression(pattern: #"(?<![\p{L}\p{N}_#/])#([\p{L}\p{N}_\-/]+)"#)

enum OBText {
    static func links(_ s: String) -> [String] {
        let ns = s as NSString
        var seen = Set<String>(), out = [String]()
        for m in obLinkRx.matches(in: s, range: NSRange(location: 0, length: ns.length)) {
            let t = ns.substring(with: m.range(at: 1)).trimmingCharacters(in: .whitespaces)
            if !t.isEmpty, seen.insert(t.lowercased()).inserted { out.append(t) }
        }
        return out
    }

    /// Gövdedeki #etiketler + frontmatter etiketleri
    static func tags(_ text: String) -> [String] {
        let p = OBFrontmatter.parse(text)
        var seen = Set<String>(), out = [String]()
        for t in p.tags where seen.insert(t.lowercased()).inserted { out.append(t) }
        let ns = p.body as NSString
        for m in obTagRx.matches(in: p.body, range: NSRange(location: 0, length: ns.length)) {
            let t = ns.substring(with: m.range(at: 1))
            if t.rangeOfCharacter(from: .letters) != nil, seen.insert(t.lowercased()).inserted { out.append(t) }
        }
        return out
    }
}

/// Tüm notların bağlantı ve etiket indeksi (bellekte). Not kaydedilince update() çağrılır.
final class OBLinkIndex: ObservableObject {
    @Published private(set) var version = 0

    private var names: [String: String] = [:]          // küçük harf -> gerçek ad
    private var rawLinks: [String: [String]] = [:]     // not -> yazıldığı haliyle hedefler
    private var tagsByNote: [String: [String]] = [:]
    private(set) var outgoing: [String: [String]] = [:] // not -> çözülmüş hedef adlar
    private(set) var incoming: [String: [String]] = [:] // not -> kendisini anan notlar
    private(set) var unresolved: [String: [String]] = [:] // not -> var olmayan hedefler

    func rebuild(notes: [(name: String, text: String)]) {
        names = [:]; rawLinks = [:]; tagsByNote = [:]
        for n in notes {
            names[n.name.lowercased()] = n.name
            rawLinks[n.name] = OBText.links(n.text)
            tagsByNote[n.name] = OBText.tags(n.text)
        }
        resolve()
    }

    func update(name: String, text: String) {
        names[name.lowercased()] = name
        rawLinks[name] = OBText.links(text)
        tagsByNote[name] = OBText.tags(text)
        resolve()
    }

    func remove(name: String) {
        names.removeValue(forKey: name.lowercased())
        rawLinks.removeValue(forKey: name)
        tagsByNote.removeValue(forKey: name)
        resolve()
    }

    private func resolve() {
        var out: [String: [String]] = [:], inc: [String: [String]] = [:], unr: [String: [String]] = [:]
        for (src, targets) in rawLinks {
            for raw in targets {
                if let real = names[raw.lowercased()] {
                    if real == src { continue }
                    out[src, default: []].append(real)
                    inc[real, default: []].append(src)
                } else {
                    unr[src, default: []].append(raw)
                }
            }
        }
        outgoing = out
        incoming = inc.mapValues { Array(Set($0)).sorted() }
        unresolved = unr
        version += 1
    }

    func backlinks(to name: String) -> [String] { incoming[name] ?? [] }
    func linkCount(_ name: String) -> Int { (outgoing[name]?.count ?? 0) + (incoming[name]?.count ?? 0) }
    func tags(of name: String) -> [String] { tagsByNote[name] ?? [] }
    var allNames: [String] { Array(rawLinks.keys).sorted() }

    /// Graf için kenarlar (yönlü, tekrarsız)
    func edges() -> [(String, String)] {
        var seen = Set<String>(), out = [(String, String)]()
        for (a, list) in outgoing {
            for b in list where seen.insert(a + "\u{1}" + b).inserted { out.append((a, b)) }
        }
        return out
    }

    func tagCounts() -> [(tag: String, count: Int)] {
        var d = [String: Int]()
        for (_, list) in tagsByNote { for t in list { d[t.lowercased(), default: 0] += 1 } }
        return d.map { (tag: $0.key, count: $0.value) }
            .sorted { $0.count != $1.count ? $0.count > $1.count : $0.tag < $1.tag }
    }
}
