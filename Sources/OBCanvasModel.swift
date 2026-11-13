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

    /// "straight" (düz), "elbow" (dirsekli), "curve" (eğri). raw içinde "obStyle" olarak saklanır.
    var style: String { (raw["obStyle"] as? String) ?? "straight" }
}

struct OBEditTarget: Identifiable {
    let id: String
    let isEdge: Bool
}

struct OBCSnap {
    var nodes: [OBCNode]
    var edges: [OBCEdge]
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
    @Published private(set) var undoCount = 0
    @Published private(set) var redoCount = 0
    let store: OBVaultStore
    let path: String
    private(set) var dirty = false
    private var saveWork: DispatchWorkItem?
    private var snippets = [String: String]()
    private var existing = Set<String>()
    private var undoStack = [OBCSnap]()
    private var redoStack = [OBCSnap]()
    private var dragOrigins = [String: CGPoint]()
    private var dragPrimary: String?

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

    // MARK: Geri al / yinele
    private func checkpoint() {
        undoStack.append(OBCSnap(nodes: nodes, edges: edges))
        if undoStack.count > 60 { undoStack.removeFirst() }
        redoStack = []
        undoCount = undoStack.count
        redoCount = 0
    }

    private func dropCheckpoint() {
        _ = undoStack.popLast()
        undoCount = undoStack.count
    }

    func undo() {
        guard let s = undoStack.popLast() else { return }
        redoStack.append(OBCSnap(nodes: nodes, edges: edges))
        nodes = s.nodes
        edges = s.edges
        undoCount = undoStack.count
        redoCount = redoStack.count
        refreshFiles()
        touch()
    }

    func redo() {
        guard let s = redoStack.popLast() else { return }
        undoStack.append(OBCSnap(nodes: nodes, edges: edges))
        nodes = s.nodes
        edges = s.edges
        undoCount = undoStack.count
        redoCount = redoStack.count
        refreshFiles()
        touch()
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
        checkpoint()
        let n = OBCNode(id: newID(), type: "text", x: obSnap(p.x - 120), y: obSnap(p.y - 60), w: 240, h: 120)
        nodes.append(n)
        touch()
        return n.id
    }

    func addFile(_ name: String, at p: CGPoint) -> String {
        checkpoint()
        var n = OBCNode(id: newID(), type: "file", x: obSnap(p.x - 130), y: obSnap(p.y - 70), w: 260, h: 140)
        n.file = name + ".md"
        nodes.append(n)
        touch()
        refreshFiles()
        return n.id
    }

    func addGroup(at p: CGPoint) -> String {
        checkpoint()
        var n = OBCNode(id: newID(), type: "group", x: obSnap(p.x - 200), y: obSnap(p.y - 140), w: 400, h: 280)
        n.label = "Grup"
        nodes.append(n)
        touch()
        return n.id
    }

    // Sürükleme: grup taşınınca içindeki kartlar da taşınır
    func beginDrag(_ id: String) {
        guard let n = node(id) else { return }
        checkpoint()
        dragPrimary = id
        dragOrigins = [id: CGPoint(x: n.x, y: n.y)]
        if n.isGroup {
            let box = n.rect.insetBy(dx: -1, dy: -1)
            for m in nodes where m.id != id && box.contains(m.rect) {
                dragOrigins[m.id] = CGPoint(x: m.x, y: m.y)
            }
        }
    }

    func dragBy(dx: CGFloat, dy: CGFloat) {
        guard let pid = dragPrimary, let o = dragOrigins[pid] else { return }
        let sx = obSnap(o.x + dx) - o.x
        let sy = obSnap(o.y + dy) - o.y
        var arr = nodes
        for i in arr.indices {
            if let p = dragOrigins[arr[i].id] {
                arr[i].x = p.x + sx
                arr[i].y = p.y + sy
            }
        }
        nodes = arr
        touch()
    }

    func endDrag() {
        dragOrigins = [:]
        dragPrimary = nil
    }

    // Yeniden boyutlandırma
    func beginResize() { checkpoint() }

    func resize(_ id: String, w: CGFloat, h: CGFloat) {
        guard let i = nodes.firstIndex(where: { $0.id == id }) else { return }
        nodes[i].w = max(80, obSnap(w))
        nodes[i].h = max(40, obSnap(h))
        touch()
    }

    func deleteNode(_ id: String) {
        checkpoint()
        nodes.removeAll { $0.id == id }
        edges.removeAll { $0.from == id || $0.to == id }
        touch()
    }

    func deleteEdge(_ id: String) {
        checkpoint()
        edges.removeAll { $0.id == id }
        touch()
    }

    // Renkler (1-6)
    func setColor(_ id: String, _ c: String?, isEdge: Bool) {
        checkpoint()
        if isEdge {
            if let i = edges.firstIndex(where: { $0.id == id }) { edges[i].color = c }
        } else {
            if let i = nodes.firstIndex(where: { $0.id == id }) { nodes[i].color = c }
        }
        touch()
    }

    // Ok türü: düz -> dirsekli -> eğri
    func cycleStyle(_ id: String) {
        guard let i = edges.firstIndex(where: { $0.id == id }) else { return }
        checkpoint()
        let order = ["straight", "elbow", "curve"]
        let cur = order.firstIndex(of: edges[i].style) ?? 0
        let next = order[(cur + 1) % 3]
        if next == "straight" {
            edges[i].raw.removeValue(forKey: "obStyle")
        } else {
            edges[i].raw["obStyle"] = next
        }
        touch()
    }

    // MARK: Geometri
    func anchor(_ n: OBCNode, _ side: String) -> CGPoint {
        switch side {
        case "top": return CGPoint(x: n.x + n.w / 2, y: n.y)
        case "bottom": return CGPoint(x: n.x + n.w / 2, y: n.y + n.h)
        case "left": return CGPoint(x: n.x, y: n.y + n.h / 2)
        default: return CGPoint(x: n.x + n.w, y: n.y + n.h / 2)
        }
    }

    private func dir(_ side: String) -> CGPoint {
        switch side {
        case "top": return CGPoint(x: 0, y: -1)
        case "bottom": return CGPoint(x: 0, y: 1)
        case "left": return CGPoint(x: -1, y: 0)
        default: return CGPoint(x: 1, y: 0)
        }
    }

    private func bestSides(_ a: OBCNode, _ b: OBCNode) -> (String, String) {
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
        return (bestA, bestB)
    }

    @discardableResult
    private func insertEdge(from: String, to: String) -> Bool {
        guard let a = node(from), let b = node(to), from != to else { return false }
        if edges.contains(where: { $0.from == from && $0.to == to }) { return false }
        let s = bestSides(a, b)
        edges.append(OBCEdge(id: newID(), from: from, to: to, fromSide: s.0, toSide: s.1))
        return true
    }

    /// En yakın kenarlardan ok ekler
    func addEdge(from: String, to: String) {
        checkpoint()
        if insertEdge(from: from, to: to) { touch() } else { dropCheckpoint() }
    }

    func edgeEnds(_ e: OBCEdge) -> (CGPoint, CGPoint)? {
        guard let a = node(e.from), let b = node(e.to) else { return nil }
        return (anchor(a, e.fromSide), anchor(b, e.toSide))
    }

    /// Okun dünya koordinatlarındaki çizgi noktaları (düz / dirsekli / eğri)
    func edgePolyline(_ e: OBCEdge) -> [CGPoint]? {
        guard let ends = edgeEnds(e) else { return nil }
        let p = ends.0
        let q = ends.1
        switch e.style {
        case "elbow":
            let h1 = (e.fromSide == "left" || e.fromSide == "right")
            let h2 = (e.toSide == "left" || e.toSide == "right")
            if h1 && h2 {
                let mx = (p.x + q.x) / 2
                return [p, CGPoint(x: mx, y: p.y), CGPoint(x: mx, y: q.y), q]
            }
            if !h1 && !h2 {
                let my = (p.y + q.y) / 2
                return [p, CGPoint(x: p.x, y: my), CGPoint(x: q.x, y: my), q]
            }
            if h1 { return [p, CGPoint(x: q.x, y: p.y), q] }
            return [p, CGPoint(x: p.x, y: q.y), q]
        case "curve":
            let k = max(40, hypot(q.x - p.x, q.y - p.y) * 0.4)
            let d1 = dir(e.fromSide)
            let d2 = dir(e.toSide)
            let c1 = CGPoint(x: p.x + d1.x * k, y: p.y + d1.y * k)
            let c2 = CGPoint(x: q.x + d2.x * k, y: q.y + d2.y * k)
            var pts = [CGPoint]()
            for i in 0...24 {
                let t = CGFloat(i) / 24
                let u = 1 - t
                let ka = u * u * u
                let kb = 3 * u * u * t
                let kc = 3 * u * t * t
                let kd = t * t * t
                let px = ka * p.x + kb * c1.x + kc * c2.x + kd * q.x
                let py = ka * p.y + kb * c1.y + kc * c2.y + kd * q.y
                pts.append(CGPoint(x: px, y: py))
            }
            return pts
        default:
            return [p, q]
        }
    }

    // MARK: Otomatik düzenle (katmanlı, soldan sağa)
    func autoLayout() {
        let list = nodes.filter { !$0.isGroup }
        let n = list.count
        if n < 2 { return }
        checkpoint()

        var idx = [String: Int]()
        for (i, m) in list.enumerated() { idx[m.id] = i }
        var out = [[Int]](repeating: [], count: n)
        for e in edges {
            if let a = idx[e.from], let b = idx[e.to], a != b { out[a].append(b) }
        }

        let order = Array(0..<n).sorted { (a: Int, b: Int) -> Bool in
            if list[a].y != list[b].y { return list[a].y < list[b].y }
            return list[a].x < list[b].x
        }

        // döngüleri kır
        var state = [Int](repeating: 0, count: n)
        var fwd = [[Int]](repeating: [], count: n)
        func visit(_ u: Int) {
            state[u] = 1
            for v in out[u] {
                if state[v] == 1 { continue }
                fwd[u].append(v)
                if state[v] == 0 { visit(v) }
            }
            state[u] = 2
        }
        for u in order where state[u] == 0 { visit(u) }

        // katmanlar
        var layer = [Int](repeating: 0, count: n)
        var changed = true
        var rounds = 0
        while changed && rounds <= n {
            changed = false
            rounds += 1
            for u in 0..<n {
                for v in fwd[u] where layer[v] < layer[u] + 1 {
                    layer[v] = layer[u] + 1
                    changed = true
                }
            }
        }
        var inc = [[Int]](repeating: [], count: n)
        for u in 0..<n { for v in fwd[u] { inc[v].append(u) } }

        // sütunlar
        let maxL = layer.max() ?? 0
        var cols = [[Int]](repeating: [], count: maxL + 1)
        for i in order { cols[layer[i]].append(i) }
        var rank = [Int](repeating: 0, count: n)
        for col in cols {
            for (r, i) in col.enumerated() { rank[i] = r }
        }
        if maxL >= 1 {
            for l in 1...maxL {
                var keyed = [(Int, Double)]()
                for i in cols[l] {
                    let ps = inc[i]
                    if ps.isEmpty {
                        keyed.append((i, Double(rank[i])))
                    } else {
                        var s = 0.0
                        for p in ps { s += Double(rank[p]) }
                        keyed.append((i, s / Double(ps.count)))
                    }
                }
                keyed.sort { $0.1 < $1.1 }
                cols[l] = keyed.map { $0.0 }
                for (r, i) in cols[l].enumerated() { rank[i] = r }
            }
        }

        // konumlar
        let gapX: CGFloat = 100
        let gapY: CGFloat = 40
        var colX: CGFloat = 0
        var newPos = [Int: CGPoint]()
        for l in 0...maxL {
            let col = cols[l]
            var w: CGFloat = 0
            var total: CGFloat = 0
            for i in col {
                w = max(w, list[i].w)
                total += list[i].h
            }
            total += gapY * CGFloat(max(col.count - 1, 0))
            var y = -total / 2
            for i in col {
                newPos[i] = CGPoint(x: colX, y: y)
                y += list[i].h + gapY
            }
            colX += w + gapX
        }

        var oldBox = CGRect.null
        for m in list { oldBox = oldBox.union(m.rect) }
        var newBox = CGRect.null
        for (i, p) in newPos {
            newBox = newBox.union(CGRect(x: p.x, y: p.y, width: list[i].w, height: list[i].h))
        }
        let dx = oldBox.midX - newBox.midX
        let dy = oldBox.midY - newBox.midY

        var arr = nodes
        for k in arr.indices {
            if let i = idx[arr[k].id], let p = newPos[i] {
                arr[k].x = obSnap(p.x + dx)
                arr[k].y = obSnap(p.y + dy)
            }
        }
        nodes = arr

        var es = edges
        for k in es.indices {
            if let a = node(es[k].from), let b = node(es[k].to) {
                let s = bestSides(a, b)
                es[k].fromSide = s.0
                es[k].toSide = s.1
            }
        }
        edges = es
        touch()
    }

    // MARK: [[wikilink]] bağı
    private func wikiTargets(_ text: String) -> [String] {
        guard let re = try? NSRegularExpression(pattern: "\\[\\[([^\\]\\|#]+)") else { return [] }
        let ns = text as NSString
        var out = [String]()
        let ms = re.matches(in: text, options: [], range: NSRange(location: 0, length: ns.length))
        for m in ms {
            let s = ns.substring(with: m.range(at: 1)).trimmingCharacters(in: .whitespaces)
            if !s.isEmpty && !out.contains(s) { out.append(s) }
        }
        return out
    }

    /// Not kartının içindeki [[bağlantıları]] kart + ok olarak canvas'a getirir. Eklenen ok sayısını döner.
    func addLinkedCards(for id: String) -> Int {
        guard let src = node(id), src.type == "file",
              let real = store.actualName(fileName(src.file)) else { return 0 }
        let targets = wikiTargets(store.readNote(real))
        checkpoint()
        var made = 0
        var y = src.y
        for t in targets {
            guard let name = store.actualName(t), !store.isTrashed(name), name != real else { continue }
            var targetID: String?
            for m in nodes where m.type == "file" {
                if fileName(m.file).lowercased() == name.lowercased() { targetID = m.id; break }
            }
            if targetID == nil {
                var nn = OBCNode(id: newID(), type: "file", x: obSnap(src.x + src.w + 80), y: obSnap(y), w: 240, h: 120)
                nn.file = name + ".md"
                nodes.append(nn)
                y += 160
                targetID = nn.id
            }
            if let tid = targetID, insertEdge(from: id, to: tid) { made += 1 }
        }
        if made == 0 {
            dropCheckpoint()
        } else {
            touch()
            refreshFiles()
        }
        return made
    }

    /// İki ucu da not kartı olan ok mu?
    func edgeLinkable(_ e: OBCEdge) -> Bool {
        guard let a = node(e.from), let b = node(e.to) else { return false }
        return a.type == "file" && b.type == "file"
    }

    /// Kaynak notun içine [[Hedef]] bağlantısını yazar (yoksa ekler).
    func writeLinkToNote(_ edgeID: String) -> Bool {
        guard let e = edges.first(where: { $0.id == edgeID }), edgeLinkable(e),
              let a = node(e.from), let b = node(e.to),
              let src = store.actualName(fileName(a.file)),
              let dst = store.actualName(fileName(b.file)), src != dst else { return false }
        let text = store.readNote(src)
        let new = OBLinkEdit.addingLinks([dst], to: text)
        if new != text { store.saveNote(src, new) }
        refreshFiles()
        return true
    }

    // MARK: Metin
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
            if let i = edges.firstIndex(where: { $0.id == t.id }) {
                checkpoint()
                edges[i].label = s
                touch()
            }
            return
        }
        guard let i = nodes.firstIndex(where: { $0.id == t.id }) else { return }
        if nodes[i].type == "file" { return }
        checkpoint()
        switch nodes[i].type {
        case "group": nodes[i].label = s
        case "link": nodes[i].url = s
        default: nodes[i].text = s
        }
        touch()
    }
}
