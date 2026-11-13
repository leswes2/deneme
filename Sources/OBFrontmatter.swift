import Foundation

enum OBFrontmatter {
    struct Parsed {
        var tags: [String] = []
        var created: String?
        var extra: [String] = []
        var body: String = ""
    }

    static func now() -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm"
        return f.string(from: Date())
    }

    private static func cleanTag(_ s: String) -> String {
        var t = s.trimmingCharacters(in: .whitespaces)
        t = t.trimmingCharacters(in: CharacterSet(charactersIn: "[]\"'"))
        while t.hasPrefix("#") { t.removeFirst() }
        return t.trimmingCharacters(in: .whitespaces)
    }

    private static func splitList(_ s: String) -> [String] {
        s.split(whereSeparator: { $0 == "," || $0 == " " && !s.contains(",") })
            .map { cleanTag(String($0)) }
            .filter { !$0.isEmpty }
    }

    static func parse(_ text: String) -> Parsed {
        var p = Parsed()
        let t = text.replacingOccurrences(of: "\r\n", with: "\n")
        p.body = t
        guard t.hasPrefix("---\n") else { return p }
        let lines = String(t.dropFirst(4)).components(separatedBy: "\n")
        var head: [String] = []
        var idx = 0
        var closed = false
        while idx < lines.count {
            if lines[idx].trimmingCharacters(in: .whitespaces) == "---" { closed = true; break }
            head.append(lines[idx])
            idx += 1
        }
        guard closed else { return p }
        p.body = lines[(idx + 1)...].joined(separator: "\n")

        var i = 0
        while i < head.count {
            let l = head[i]
            let lower = l.lowercased()
            let value: String = {
                guard let c = l.firstIndex(of: ":") else { return "" }
                return String(l[l.index(after: c)...]).trimmingCharacters(in: .whitespaces)
            }()
            if lower.hasPrefix("tags:") || lower.hasPrefix("tag:") {
                if value.isEmpty {
                    var j = i + 1
                    while j < head.count, head[j].trimmingCharacters(in: .whitespaces).hasPrefix("- ") {
                        let item = String(head[j].trimmingCharacters(in: .whitespaces).dropFirst(2))
                        let c = cleanTag(item)
                        if !c.isEmpty { p.tags.append(c) }
                        j += 1
                    }
                    i = j
                    continue
                } else {
                    p.tags += splitList(value)
                }
            } else if lower.hasPrefix("created:") || lower.hasPrefix("date:") {
                p.created = value
            } else if !l.trimmingCharacters(in: .whitespaces).isEmpty {
                p.extra.append(l)
            }
            i += 1
        }
        return p
    }

    static func build(tags: [String], created: String?, extra: [String], body: String) -> String {
        var out = "---\n"
        if !tags.isEmpty { out += "tags: [" + tags.joined(separator: ", ") + "]\n" }
        if let c = created, !c.isEmpty { out += "created: \(c)\n" }
        for e in extra { out += e + "\n" }
        out += "---\n"
        out += body
        return out
    }

    /// Frontmatter'daki etiketleri değiştirir, gövdeyi ve diğer alanları korur.
    static func settingTags(_ tags: [String], in text: String) -> String {
        let p = parse(text)
        return build(tags: tags, created: p.created ?? now(), extra: p.extra, body: p.body)
    }

    // MARK: - Graf düğüm rengi ("graphcolor: #RRGGBB")

    private static func isColorLine(_ l: String) -> Bool {
        l.trimmingCharacters(in: .whitespaces).lowercased().hasPrefix("graphcolor:")
    }

    /// Notta kayıtlı graf rengini döndürür (yoksa nil).
    static func graphColor(in text: String) -> String? {
        let p = parse(text)
        for l in p.extra where isColorLine(l) {
            guard let c = l.firstIndex(of: ":") else { continue }
            let v = String(l[l.index(after: c)...])
                .trimmingCharacters(in: .whitespaces)
                .trimmingCharacters(in: CharacterSet(charactersIn: "\"'"))
            if !v.isEmpty { return v }
        }
        return nil
    }

    /// Graf rengini yazar; hex nil ise rengi kaldırır. Diğer alanlar korunur.
    static func settingGraphColor(_ hex: String?, in text: String) -> String {
        let p = parse(text)
        var extra = p.extra.filter { !isColorLine($0) }
        if let h = hex, !h.isEmpty { extra.append("graphcolor: \(h)") }
        return build(tags: p.tags, created: p.created ?? now(), extra: extra, body: p.body)
    }
}

// MARK: - Bağlantı ekleme / silme yardımcıları
enum OBLinkEdit {
    private static func pattern(_ name: String) -> String {
        "\\[\\[" + NSRegularExpression.escapedPattern(for: name) + "(#[^\\]|]*)?(\\|[^\\]]*)?\\]\\]"
    }

    static func hasLink(to name: String, in text: String) -> Bool {
        guard let re = try? NSRegularExpression(pattern: pattern(name), options: [.caseInsensitive]) else { return false }
        let r = NSRange(text.startIndex..., in: text)
        return re.firstMatch(in: text, options: [], range: r) != nil
    }

    /// Eksik olan [[Ad]] bağlantılarını notun sonuna ekler.
    static func addingLinks(_ names: [String], to text: String) -> String {
        var add = [String]()
        for n in names where !hasLink(to: n, in: text) && !add.contains(n) { add.append(n) }
        if add.isEmpty { return text }
        var out = text
        if !out.hasSuffix("\n") { out += "\n" }
        for n in add { out += "[[\(n)]]\n" }
        return out
    }

    /// [[Ad]] bağlantılarını siler; sadece bağlantıdan oluşan satır da kalkar.
    static func removingLinks(to names: [String], from text: String) -> String {
        var out = text
        for n in names {
            guard let re = try? NSRegularExpression(pattern: pattern(n), options: [.caseInsensitive]) else { continue }
            var lines = [String]()
            for line in out.components(separatedBy: "\n") {
                let r = NSRange(line.startIndex..., in: line)
                if re.firstMatch(in: line, options: [], range: r) != nil {
                    let nl = re.stringByReplacingMatches(in: line, options: [], range: r, withTemplate: "")
                    let tr = nl.trimmingCharacters(in: .whitespaces)
                    if tr.isEmpty || tr == "-" || tr == "*" { continue }
                    lines.append(nl)
                } else {
                    lines.append(line)
                }
            }
            out = lines.joined(separator: "\n")
        }
        return out
    }
}
