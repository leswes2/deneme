import SwiftUI

// MARK: - Veri
struct OBCNode: Identifiable {
    var id: String
    var type: String            // text, file, group, link
    var x: CGFloat
    var y: CGFloat
    var w: CGFloat
    var h: CGFloat
    var text = ""
    var file = ""
    var label = ""
    var url = ""
    var color: String?
    var raw: [String: Any] = [:]   // bilinmeyen alanlar korunur (Obsidian uyumu)

    var isGroup: Bool { type == "group" }
    var rect: CGRect { CGRect(x: x, y: y, width: w, height: h) }
}

struct OBCEdge: Identifiable {
    var id: String
    var from: String
    var to: String
    var fromSide: String
    var toSide: String
    var label = ""
    var color: String?
    var arrow = true
    var raw: [String: Any] = [:]
}

struct OBEditTarget: Identifiable {
    let id: String
    let isEdge: Bool
}

func obSnap(_ v: CGFloat) -> CGFloat { (v / 20).rounded() * 20 }

func obCanvasColor(_ s: String?) -> Color? {
    guard let s = s, !s.isEmpty else { return nil }
    switch s {
    case "1": return Color.red
    case "2": return Color.orange
    case "3": return Color.yellow
    case "4": return Color.green
    case "5": return Color.cyan
    case "6": return Color.purple
    default: return Color(hex: s.replacingOccurrences(of: "#", with: ""))
    }
}

// MARK: - Model
final class OBCanvasModel: ObservableObject {
    @Published var nodes = [OBCNode]()
    @Published var edges = [OBCEdge]()
    let store: OBVaultStore
    let path: String
    private(set) var dirty = false
    private var saveWork: DispatchWorkItem?
    private var snippets = [String: String]()
    private var existing = Set<String>()

    init(store: OBVaultStore, name: String) {
        self.store = store
        self.path = name + ".canvas"
        load()
    }

    // MARK: Okuma / yazma
    private func num(_ v: Any?, _ d: CGFloat) -> CGFloat {
        if let n = v as? NSNumber { return CGFloat(n.doubleValue) }
        return d
    }

    func load() {
        nodes = []; edges = []
        if let d = store.read(path),
           let obj = try? JSONSerialization.jsonObject(with: d) as? [String: Any] {
            for case let n as [String: Any] in (obj["nodes"] as? [Any]) ?? [] {
                guard let id = n["id"] as? String else { continue }
                let type = (n["type"] as? String) ?? "text"
                var node = OBCNode(id: id, type: type,
                                   x: num(n["x"], 0), y: num(n["y"], 0),
                                   w: num(n["width"], 250), h: num(n["height"], 60))
                node.text = (n["text"] as? String) ?? ""
                node.file = (n["file"] as? String) ?? ""
                node.label = (n["label"] as? String) ?? ""
                node.url = (n["url"] as? String) ?? ""
                node.color = n["color"] as? String
                node.raw = n
                nodes.append(node)
            }
            for case let e as [String: Any] in (obj["edges"] as? [Any]) ?? [] {
                guard let id = e["id"] as? String,
                      let f = e["fromNode"] as? String,
                      let t = e["toNode"] as? String else { continue }
                var ed = OBCEdge(id: id, from: f, to: t,
                                 fromSide: (e["fromSide"] as? String) ?? "right",
                                 toSide: (e["toSide"] as? String) ?? "left")
                ed.label = (e["label"] as? String) ?? ""
                ed.color = e["color"] as? String
                ed.arrow = (e["toEnd"] as? String) != "none"
                ed.raw = e
                edges.append(ed)
            }
        }
        refreshFiles()
    }

    func json() -> Data {
        var ns = [[String: Any]]()
        for n in nodes {
            var d = n.raw
            d["id"] = n.id
            d["type"] = n.type
            d["x"] = Int(n.x.rounded())
            d["y"] = Int(n.y.rounded())
            d["width"] = Int(n.w.rounded())
            d["height"] = Int(n.h.rounded())
            switch n.type {
            case "text": d["text"] = n.text
            case "file": d["file"] = n.file
            case "link": d["url"] = n.url
            case "group":
                if n.label.isEmpty { d.removeValue(forKey: "label") } else { d["label"] = n.label }
            default: break
            }
            if let c = n.color { d["color"] = c } else { d.removeValue(forKey: "color") }
            ns.append(d)
        }
        var es = [[String: Any]]()
        for e in edges {
            var d = e.raw
            d["id"] = e.id
            d["fromNode"] = e.from
            d["fromSide"] = e.fromSide
            d["toNode"] = e.to
            d["toSide"] = e.toSide
            d["toEnd"] = e.arrow ? "arrow" : "none"
            if e.label.isEmpty { d.removeValue(forKey: "label") } else { d["label"] = e.label }
            if let c = e.color { d["color"] = c } else { d.removeValue(forKey: "color") }
            es.append(d)
        }
        let obj: [String: Any] = ["nodes": ns, "edges": es]
        let opts: JSONSerialization.WritingOptions = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return (try? JSONSerialization.data(withJSONObject: obj, options: opts)) ?? Data("{}".utf8)
    }

    func save() {
        saveWork?.cancel()
        store.write(path, json())
        dirty = false
    }

    private func touch() {
        dirty = true
        saveWork?.cancel()
        let w = DispatchWorkItem { [weak self] in self?.save() }
        saveWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: w)
    }

    // MARK: Dosya kartları
    func fileName(_ f: String) -> String {
        var s = (f as NSString).lastPathComponent
        if s.lowercased().hasSuffix(".md") { s = String(s.dropLast(3)) }
        return s
    }

    func refreshFiles() {
        snippets = [:]
        existing = []
        for n in nodes where n.type == "file" {
            if let real = store.actualName(fileName(n.file)), !store.isTrashed(real) {
                existing.insert(n.id)
                snippets[n.id] = nxSnippet(obStripFrontmatter(store.readNote(real)))
            }
        }
        objectWillChange.send()
    }

    func fileExists(_ n: OBCNode) -> Bool { existing.contains(n.id) }

    func title(_ n: OBCNode) -> String { n.type == "file" ? fileName(n.file) : "" }

    func content(_ n: OBCNode) -> String {
        switch n.type {
        case "file": return fileExists(n) ? (snippets[n.id] ?? "") : "Not bulunamadı"
        case "link": return n.url
        case "group": return ""
        default: return n.text
        }
    }

    // MARK: Düzenleme
    func node(_ id: String) -> OBCNode? { nodes.first { $0.id == id } }

    private func newID() -> String {
        String(UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased().prefix(16))
    }

    func addText(at p: CGPoint) -> String {
        let n = OBCNode(id: newID(), type: "text", x: obSnap(p.x - 120), y: obSnap(p.y - 60), w: 240, h: 120)
        nodes.append(n)
        touch()
        return n.id
    }

    func addFile(_ name: String, at p: CGPoint) -> String {
        var n = OBCNode(id: newID(), type: "file", x: obSnap(p.x - 130), y: obSnap(p.y - 70), w: 260, h: 140)
        n.file = name + ".md"
        nodes.append(n)
        touch()
        refreshFiles()
        return n.id
    }

    func move(_ id: String, x: CGFloat, y: CGFloat) {
        guard let i = nodes.firstIndex(where: { $0.id == id }) else { return }
        if nodes[i].x == x && nodes[i].y == y { return }
        nodes[i].x = x
        nodes[i].y = y
        touch()
    }

    func deleteNode(_ id: String) {
        nodes.removeAll { $0.id == id }
        edges.removeAll { $0.from == id || $0.to == id }
        touch()
    }

    func deleteEdge(_ id: String) {
        edges.removeAll { $0.id == id }
        touch()
    }

    func anchor(_ n: OBCNode, _ side: String) -> CGPoint {
        switch side {
        case "top": return CGPoint(x: n.x + n.w / 2, y: n.y)
        case "bottom": return CGPoint(x: n.x + n.w / 2, y: n.y + n.h)
        case "left": return CGPoint(x: n.x, y: n.y + n.h / 2)
        default: return CGPoint(x: n.x + n.w, y: n.y + n.h / 2)
        }
    }

    /// En yakın kenarlardan ok ekler
    func addEdge(from: String, to: String) {
        guard let a = node(from), let b = node(to) else { return }
        if edges.contains(where: { $0.from == from && $0.to == to }) { return }
        let sides = ["top", "right", "bottom", "left"]
        var bestA = "right", bestB = "left"
        var bd = CGFloat.greatestFiniteMagnitude
        for s1 in sides {
            for s2 in sides {
                let p = anchor(a, s1)
                let q = anchor(b, s2)
                let d = hypot(p.x - q.x, p.y - q.y)
                if d < bd { bd = d; bestA = s1; bestB = s2 }
            }
        }
        edges.append(OBCEdge(id: newID(), from: from, to: to, fromSide: bestA, toSide: bestB))
        touch()
    }

    func edgeEnds(_ e: OBCEdge) -> (CGPoint, CGPoint)? {
        guard let a = node(e.from), let b = node(e.to) else { return nil }
        return (anchor(a, e.fromSide), anchor(b, e.toSide))
    }

    func textFor(_ t: OBEditTarget) -> String {
        if t.isEdge { return edges.first { $0.id == t.id }?.label ?? "" }
        guard let n = node(t.id) else { return "" }
        switch n.type {
        case "group": return n.label
        case "link": return n.url
        default: return n.text
        }
    }

    func setText(_ t: OBEditTarget, _ s: String) {
        if t.isEdge {
            if let i = edges.firstIndex(where: { $0.id == t.id }) { edges[i].label = s; touch() }
            return
        }
        guard let i = nodes.firstIndex(where: { $0.id == t.id }) else { return }
        switch nodes[i].type {
        case "group": nodes[i].label = s
        case "link": nodes[i].url = s
        case "file": return
        default: nodes[i].text = s
        }
        touch()
    }
}
