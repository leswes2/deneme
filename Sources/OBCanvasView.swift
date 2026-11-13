import SwiftUI

// MARK: - Canvas listesi
struct OBCanvasNameSheet: Identifiable {
    let id = UUID()
    let old: String?
}

struct OBCanvasListView: View {
    @ObservedObject var store: OBVaultStore
    @State private var sheet: OBCanvasNameSheet?
    @State private var deleteName = ""
    @State private var showDelete = false

    var body: some View {
        Group {
            if store.canvasNames.isEmpty {
                VStack(spacing: 8) {
                    Spacer()
                    Image(systemName: "square.grid.2x2").font(.system(size: 40)).foregroundColor(.gray)
                    Text("Henüz canvas yok.").foregroundColor(.gray)
                    Text("Sağ üstteki + simgesine bas.").font(.caption).foregroundColor(.gray)
                    Spacer()
                }.frame(maxWidth: .infinity)
            } else {
                List {
                    ForEach(store.canvasNames, id: \.self) { n in
                        NavigationLink(destination: OBCanvasView(store: store, name: n)) {
                            Label(n, systemImage: "square.grid.2x2")
                        }
                        .contextMenu {
                            Button { sheet = OBCanvasNameSheet(old: n) } label: { Label("Yeniden adlandır", systemImage: "pencil") }
                            Button(role: .destructive) { deleteName = n; showDelete = true } label: { Label("Sil", systemImage: "trash") }
                        }
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) { deleteName = n; showDelete = true } label: { Label("Sil", systemImage: "trash") }
                        }
                    }
                }.listStyle(.plain)
            }
        }
        .navigationTitle("Canvas")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button { sheet = OBCanvasNameSheet(old: nil) } label: { Image(systemName: "plus") }
            }
        }
        .sheet(item: $sheet) { s in OBCanvasNameView(old: s.old, store: store) }
        .alert("Canvas silinsin mi?", isPresented: $showDelete, presenting: deleteName) { n in
            Button("Sil", role: .destructive) { store.delete(n + ".canvas"); Haptics.success() }
            Button("Vazgeç", role: .cancel) {}
        } message: { n in Text("\"\(n)\" kalıcı silinir.") }
    }
}

struct OBCanvasNameView: View {
    let old: String?
    @ObservedObject var store: OBVaultStore
    @State private var name: String
    @Environment(\.presentationMode) private var pm

    init(old: String?, store: OBVaultStore) {
        self.old = old
        self.store = store
        _name = State(initialValue: old ?? "")
    }

    var body: some View {
        NavigationView {
            Form { TextField("Canvas adı", text: $name) }
                .navigationTitle(old == nil ? "Yeni canvas" : "Yeniden adlandır")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .navigationBarLeading) { Button("Vazgeç") { pm.wrappedValue.dismiss() } }
                    ToolbarItem(placement: .navigationBarTrailing) { Button("Kaydet") { save() } }
                }
        }
    }

    private func save() {
        let c = OBVaultStore.clean(name)
        if c.isEmpty { return }
        let taken = store.canvasNames.map { $0.lowercased() }
        if let o = old {
            if c.lowercased() == o.lowercased() { pm.wrappedValue.dismiss(); return }
            if taken.contains(c.lowercased()) { Haptics.error(); return }
            if let d = store.read(o + ".canvas") {
                store.write(c + ".canvas", d)
                store.delete(o + ".canvas")
            }
        } else {
            if taken.contains(c.lowercased()) { Haptics.error(); return }
            store.write(c + ".canvas", Data("{\"nodes\":[],\"edges\":[]}".utf8))
        }
        Haptics.success()
        pm.wrappedValue.dismiss()
    }
}

// MARK: - Kart görünümü
struct OBCardView: View {
    let node: OBCNode
    let borderColor: Color
    let lineWidth: CGFloat
    let title: String
    let content: String
    let missing: Bool

    var body: some View {
        if node.isGroup { groupView } else { cardView }
    }

    private var tint: Color {
        (obCanvasColor(node.color) ?? Color.clear).opacity(0.2)
    }

    private var groupView: some View {
        let col = obCanvasColor(node.color) ?? Color.gray
        return ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 14).fill(col.opacity(0.10))
            RoundedRectangle(cornerRadius: 14).stroke(borderColor, lineWidth: lineWidth)
            Text(node.label.isEmpty ? "Grup" : node.label)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(col)
                .padding(8)
        }
        .frame(width: node.w, height: node.h)
    }

    private var cardView: some View {
        VStack(alignment: .leading, spacing: 4) {
            if !title.isEmpty {
                Text(title)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(missing ? Color.red : Color.white)
                    .lineLimit(1)
            }
            Text(content)
                .font(.system(size: 13))
                .foregroundColor(Color.white.opacity(0.9))
                .frame(maxWidth: .infinity, alignment: .leading)
            Spacer(minLength: 0)
        }
        .padding(10)
        .frame(width: node.w, height: node.h, alignment: .topLeading)
        .background(ZStack { Color(white: 0.13); tint })
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(borderColor, lineWidth: lineWidth))
    }
}

// MARK: - Yardımcı sheet'ler
struct OBCanvasTextSheet: View {
    let title: String
    let onSave: (String) -> Void
    @State private var text: String
    @Environment(\.presentationMode) private var pm

    init(title: String, initial: String, onSave: @escaping (String) -> Void) {
        self.title = title
        self.onSave = onSave
        _text = State(initialValue: initial)
    }

    var body: some View {
        NavigationView {
            TextEditor(text: $text)
                .padding(8)
                .navigationTitle(title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .navigationBarLeading) { Button("Vazgeç") { pm.wrappedValue.dismiss() } }
                    ToolbarItem(placement: .navigationBarTrailing) {
                        Button("Kaydet") { onSave(text); pm.wrappedValue.dismiss() }
                    }
                }
        }
    }
}

struct OBCanvasFilePicker: View {
    let names: [String]
    let onPick: (String) -> Void
    @Environment(\.presentationMode) private var pm

    var body: some View {
        NavigationView {
            List {
                if names.isEmpty { Text("Henüz not yok.").foregroundColor(.gray) }
                ForEach(names, id: \.self) { n in
                    Button { onPick(n); pm.wrappedValue.dismiss() } label: { Label(n, systemImage: "doc.text") }
                }
            }
            .navigationTitle("Not seç")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) { Button("Bitti") { pm.wrappedValue.dismiss() } }
            }
        }
    }
}

// MARK: - Canvas görünümü
struct OBCanvasView: View {
    @ObservedObject var store: OBVaultStore
    let name: String
    @StateObject private var model: OBCanvasModel
    @AppStorage("accentHex") private var accentHex = Theme.defaultHex

    @State private var scale: CGFloat = 1
    @State private var offset = CGSize.zero
    @State private var baseOffset = CGSize.zero
    @State private var viewSize = CGSize(width: 390, height: 700)
    @State private var didFit = false

    @State private var selNode: String?
    @State private var selEdge: String?
    @State private var linkFrom: String?
    @State private var editing: OBEditTarget?
    @State private var pickFile = false
    @State private var showAddMenu = false
    @State private var showNodeMenu = false
    @State private var showColors = false
    @State private var pendingWorld = CGPoint.zero
    @State private var openNote: String?

    @State private var began = false
    @State private var moved = false
    @State private var target: String?
    @State private var lpWork: DispatchWorkItem?
    @State private var lpFired = false
    @State private var zooming = false
    @State private var ignoreDrag = false
    @State private var resizing = false
    @State private var resizeOrig = CGSize.zero
    @State private var dragStarted = false
    @State private var zoomBaseScale: CGFloat = 1
    @State private var zoomBaseOffset = CGSize.zero
    @State private var lastTapID: String?
    @State private var lastTapTime = Date.distantPast

    /// Alt eylem çubuğunu sekme çubuğunun üstüne almak için boşluk.
    /// Hâlâ arkada kalıyorsa bu sayıyı büyüt (örn. 90).
    private let bottomInset: CGFloat = 64

    init(store: OBVaultStore, name: String) {
        _store = ObservedObject(wrappedValue: store)
        self.name = name
        _model = StateObject(wrappedValue: OBCanvasModel(store: store, name: name))
    }

    private var accent: Color { Color(hex: accentHex) }
    private var groupNodes: [OBCNode] { model.nodes.filter { $0.isGroup } }
    private var cardNodes: [OBCNode] { model.nodes.filter { !$0.isGroup } }

    // MARK: Koordinat
    private func sp(_ w: CGPoint) -> CGPoint {
        CGPoint(x: w.x * scale + offset.width, y: w.y * scale + offset.height)
    }
    private func wp(_ s: CGPoint) -> CGPoint {
        CGPoint(x: (s.x - offset.width) / scale, y: (s.y - offset.height) / scale)
    }
    private func centerWorld() -> CGPoint {
        wp(CGPoint(x: viewSize.width / 2, y: viewSize.height / 2))
    }

    private func fit(_ size: CGSize) {
        if model.nodes.isEmpty {
            scale = 1
            offset = CGSize(width: size.width / 2, height: size.height / 2)
            baseOffset = offset
            return
        }
        var r = model.nodes[0].rect
        for n in model.nodes { r = r.union(n.rect) }
        let sx = (size.width - 40) / max(r.width, 1)
        let sy = (size.height - 160) / max(r.height, 1)
        let s = max(0.15, min(1.2, min(sx, sy)))
        scale = s
        offset = CGSize(width: size.width / 2 - r.midX * s, height: size.height / 2 - r.midY * s)
        baseOffset = offset
    }

    // MARK: Hit test
    private func hitNode(_ p: CGPoint) -> String? {
        let w = wp(p)
        for n in model.nodes.reversed() where !n.isGroup {
            if n.rect.contains(w) { return n.id }
        }
        for n in model.nodes.reversed() where n.isGroup {
            let head = CGRect(x: n.x, y: n.y, width: n.w, height: min(n.h, 36))
            if head.contains(w) { return n.id }
        }
        return nil
    }

    private func segDist(_ p: CGPoint, _ a: CGPoint, _ b: CGPoint) -> CGFloat {
        let dx = b.x - a.x
        let dy = b.y - a.y
        let l2 = dx * dx + dy * dy
        if l2 < 0.0001 { return hypot(p.x - a.x, p.y - a.y) }
        let t = max(0, min(1, ((p.x - a.x) * dx + (p.y - a.y) * dy) / l2))
        return hypot(p.x - (a.x + t * dx), p.y - (a.y + t * dy))
    }

    private func hitEdge(_ p: CGPoint) -> String? {
        var best: String?
        var bd: CGFloat = 16
        for e in model.edges {
            guard let wpts = model.edgePolyline(e), wpts.count >= 2 else { continue }
            let pts = wpts.map { sp($0) }
            for k in 1..<pts.count {
                let d = segDist(p, pts[k - 1], pts[k])
                if d < bd { bd = d; best = e.id }
            }
        }
        return best
    }

    // MARK: Hareketler
    private var dragGesture: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { v in dragChanged(v) }
            .onEnded { v in dragEnded(v) }
    }

    private var zoomGesture: some Gesture {
        MagnificationGesture()
            .onChanged { v in
                if !zooming {
                    zooming = true
                    zoomBaseScale = scale
                    zoomBaseOffset = offset
                }
                let ns = max(0.15, min(3, zoomBaseScale * v))
                let cx = viewSize.width / 2
                let cy = viewSize.height / 2
                let wx = (cx - zoomBaseOffset.width) / zoomBaseScale
                let wy = (cy - zoomBaseOffset.height) / zoomBaseScale
                scale = ns
                offset = CGSize(width: cx - wx * ns, height: cy - wy * ns)
            }
            .onEnded { _ in
                zooming = false
                ignoreDrag = true
                baseOffset = offset
            }
    }

    private func handlePoint(_ n: OBCNode) -> CGPoint {
        sp(CGPoint(x: n.x + n.w, y: n.y + n.h))
    }

    private func dragChanged(_ v: DragGesture.Value) {
        if !began {
            began = true
            moved = false
            lpFired = false
            ignoreDrag = false
            resizing = false
            dragStarted = false
            if linkFrom == nil, let id = selNode, let n = model.node(id) {
                let h = handlePoint(n)
                if hypot(v.startLocation.x - h.x, v.startLocation.y - h.y) < 26 {
                    resizing = true
                    target = id
                    resizeOrig = CGSize(width: n.w, height: n.h)
                }
            }
            if !resizing {
                target = hitNode(v.startLocation)
                scheduleLongPress(v.startLocation)
            }
        }
        if zooming || ignoreDrag { return }
        let d = hypot(v.translation.width, v.translation.height)
        if !moved && d > 6 { moved = true; lpWork?.cancel() }
        guard moved else { return }

        if resizing {
            if let id = target {
                if !dragStarted { dragStarted = true; model.beginResize() }
                model.resize(id,
                             w: resizeOrig.width + v.translation.width / scale,
                             h: resizeOrig.height + v.translation.height / scale)
            }
            return
        }
        if let id = target, linkFrom == nil {
            if !dragStarted {
                dragStarted = true
                selNode = id
                selEdge = nil
                model.beginDrag(id)
            }
            model.dragBy(dx: v.translation.width / scale, dy: v.translation.height / scale)
        } else {
            offset = CGSize(width: baseOffset.width + v.translation.width,
                            height: baseOffset.height + v.translation.height)
        }
    }

    private func dragEnded(_ v: DragGesture.Value) {
        lpWork?.cancel()
        if dragStarted { model.endDrag() }
        if !moved && !lpFired && !ignoreDrag && !zooming && !resizing { handleTap(v.startLocation) }
        baseOffset = offset
        began = false
        moved = false
        target = nil
        lpFired = false
        resizing = false
        dragStarted = false
    }

    private func scheduleLongPress(_ p: CGPoint) {
        lpWork?.cancel()
        let w = DispatchWorkItem { fireLongPress(p) }
        lpWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.55, execute: w)
    }

    private func fireLongPress(_ p: CGPoint) {
        guard began, !moved, !zooming, !resizing else { return }
        lpFired = true
        Haptics.light()
        if let id = target {
            if linkFrom == nil { selNode = id; selEdge = nil; showNodeMenu = true }
        } else {
            pendingWorld = wp(p)
            showAddMenu = true
        }
    }

    private func handleTap(_ p: CGPoint) {
        let hit = hitNode(p)
        if let src = linkFrom {
            if let id = hit, id != src { model.addEdge(from: src, to: id); Haptics.success() }
            linkFrom = nil
            return
        }
        if let id = hit {
            let now = Date()
            if lastTapID == id && now.timeIntervalSince(lastTapTime) < 0.4 {
                lastTapID = nil
                primaryAction(id)
            } else {
                lastTapID = id
                lastTapTime = now
            }
            selNode = id
            selEdge = nil
            Haptics.light()
        } else if let e = hitEdge(p) {
            selEdge = e
            selNode = nil
            Haptics.light()
        } else {
            selNode = nil
            selEdge = nil
        }
    }

    // MARK: Eylemler
    private func primaryAction(_ id: String) {
        guard let n = model.node(id) else { return }
        if n.type == "file" { openFile(n) } else { editing = OBEditTarget(id: id, isEdge: false) }
    }

    private func openFile(_ n: OBCNode) {
        if let real = store.actualName(model.fileName(n.file)) { openNote = real }
        else { Haptics.error() }
    }

    private func deleteSelected() {
        if let id = selNode { model.deleteNode(id) }
        else if let e = selEdge { model.deleteEdge(e) }
        selNode = nil
        selEdge = nil
        Haptics.success()
    }

    private func applyColor(_ c: String?) {
        if let id = selNode { model.setColor(id, c, isEdge: false) }
        else if let e = selEdge { model.setColor(e, c, isEdge: true) }
        showColors = false
        Haptics.light()
    }

    private func addLinked(_ id: String) {
        let c = model.addLinkedCards(for: id)
        if c > 0 { Haptics.success() } else { Haptics.error() }
    }

    private func writeLink(_ id: String) {
        if model.writeLinkToNote(id) { Haptics.success() } else { Haptics.error() }
    }

    private func runUndo() {
        model.undo()
        selNode = nil
        selEdge = nil
        Haptics.light()
    }

    private func runRedo() {
        model.redo()
        selNode = nil
        selEdge = nil
        Haptics.light()
    }

    private func runAutoLayout() {
        model.autoLayout()
        selNode = nil
        selEdge = nil
        Haptics.success()
        fit(viewSize)
    }

    private func styleName(_ s: String) -> String {
        if s == "elbow" { return "Dirsekli" }
        if s == "curve" { return "Eğri" }
        return "Düz"
    }

    private func sheetTitle(_ t: OBEditTarget) -> String {
        if t.isEdge { return "Ok etiketi" }
        if model.node(t.id)?.isGroup == true { return "Grup adı" }
        return "Kart"
    }

    // MARK: Çizim
    private func card(_ n: OBCNode) -> some View {
        let sel = n.id == selNode
        let src = n.id == linkFrom
        let col = obCanvasColor(n.color)
        let border: Color = src ? Color.green : (sel ? accent : (col ?? Color.gray.opacity(0.5)))
        return OBCardView(node: n, borderColor: border, lineWidth: (sel || src) ? 3 : 1.5,
                          title: model.title(n), content: model.content(n),
                          missing: n.type == "file" && !model.fileExists(n))
            .scaleEffect(scale, anchor: .topLeading)
            .offset(x: n.x * scale + offset.width, y: n.y * scale + offset.height)
            .allowsHitTesting(false)
    }

    private func lastAngle(_ pts: [CGPoint]) -> CGFloat {
        let q = pts[pts.count - 1]
        var k = pts.count - 2
        while k > 0 && hypot(q.x - pts[k].x, q.y - pts[k].y) < 0.5 { k -= 1 }
        let p = pts[max(k, 0)]
        return atan2(q.y - p.y, q.x - p.x)
    }

    private func drawEdges(_ ctx: inout GraphicsContext, _ size: CGSize) {
        let step = 20 * scale
        if step >= 8 {
            var dots = Path()
            var xx = offset.width.truncatingRemainder(dividingBy: step)
            while xx < size.width {
                var yy = offset.height.truncatingRemainder(dividingBy: step)
                while yy < size.height {
                    dots.addRect(CGRect(x: xx - 0.75, y: yy - 0.75, width: 1.5, height: 1.5))
                    yy += step
                }
                xx += step
            }
            ctx.fill(dots, with: .color(Color.white.opacity(0.12)))
        }
        for e in model.edges {
            guard let wpts = model.edgePolyline(e), wpts.count >= 2 else { continue }
            let pts = wpts.map { sp($0) }
            let sel = e.id == selEdge
            let col: Color = sel ? accent : (obCanvasColor(e.color) ?? Color.gray)
            var path = Path()
            path.move(to: pts[0])
            for k in 1..<pts.count { path.addLine(to: pts[k]) }
            ctx.stroke(path, with: .color(col), lineWidth: sel ? 3 : 1.8)
            if e.arrow {
                let q = pts[pts.count - 1]
                let ang = lastAngle(pts)
                let s = 11 * max(scale, 0.6)
                let p1 = CGPoint(x: q.x - s * cos(ang - 0.45), y: q.y - s * sin(ang - 0.45))
                let p2 = CGPoint(x: q.x - s * cos(ang + 0.45), y: q.y - s * sin(ang + 0.45))
                var ah = Path()
                ah.move(to: q)
                ah.addLine(to: p1)
                ah.addLine(to: p2)
                ah.closeSubpath()
                ctx.fill(ah, with: .color(col))
            }
            if !e.label.isEmpty {
                let t = Text(e.label).font(.system(size: 11)).foregroundColor(Color.white)
                ctx.draw(t, at: pts[pts.count / 2])
            }
        }
    }

    private var edgeLayer: some View {
        Canvas { ctx, size in
            drawEdges(&ctx, size)
        }
        .allowsHitTesting(false)
    }

    @ViewBuilder private var handleLayer: some View {
        if linkFrom == nil, let id = selNode, let n = model.node(id) {
            Circle()
                .fill(accent)
                .frame(width: 18, height: 18)
                .overlay(Circle().stroke(Color.white, lineWidth: 2))
                .position(handlePoint(n))
                .allowsHitTesting(false)
        }
    }

    // MARK: Alt çubuk
    private func barButton(_ icon: String, _ title: String, _ red: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Image(systemName: icon).font(.system(size: 18))
                Text(title).font(.caption2)
            }
            .foregroundColor(red ? Color.red : Color.white)
            .frame(minWidth: 52)
        }
    }

    private func barBox<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .padding(.horizontal, 16).padding(.vertical, 8)
            .background(Color(white: 0.15))
            .cornerRadius(14)
            .padding(.bottom, 10)
    }

    private var colorRow: some View {
        HStack(spacing: 14) {
            Button { applyColor(nil) } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(.white)
                    .frame(width: 30, height: 30)
                    .background(Circle().fill(Color(white: 0.3)))
            }
            ForEach(["1", "2", "3", "4", "5", "6"], id: \.self) { c in
                Button { applyColor(c) } label: {
                    Circle().fill(obCanvasColor(c) ?? Color.gray).frame(width: 30, height: 30)
                }
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 8)
        .background(Color(white: 0.15))
        .cornerRadius(14)
        .padding(.bottom, 6)
    }

    @ViewBuilder private var nodeBar: some View {
        if let id = selNode, let n = model.node(id) {
            barBox {
                HStack(spacing: 14) {
                    if n.type == "file" {
                        barButton("doc.text", "Aç", false) { openFile(n) }
                        barButton("link", "Bağlantı", false) { addLinked(id) }
                    } else {
                        barButton("pencil", "Düzenle", false) { editing = OBEditTarget(id: id, isEdge: false) }
                    }
                    barButton("arrow.right", "Ok", false) { linkFrom = id; Haptics.light() }
                    barButton("drop.fill", "Renk", false) { showColors.toggle() }
                    barButton("trash", "Sil", true) { deleteSelected() }
                }
            }
        }
    }

    @ViewBuilder private var edgeBar: some View {
        if let eid = selEdge, let e = model.edges.first(where: { $0.id == eid }) {
            barBox {
                HStack(spacing: 14) {
                    barButton("pencil", "Etiket", false) { editing = OBEditTarget(id: eid, isEdge: true) }
                    barButton("arrow.right", styleName(e.style), false) { model.cycleStyle(eid); Haptics.light() }
                    barButton("drop.fill", "Renk", false) { showColors.toggle() }
                    if model.edgeLinkable(e) {
                        barButton("link", "Nota yaz", false) { writeLink(eid) }
                    }
                    barButton("trash", "Sil", true) { deleteSelected() }
                }
            }
        }
    }

    private var actionBar: some View {
        VStack(spacing: 0) {
            if showColors && (selNode != nil || selEdge != nil) { colorRow }
            nodeBar
            edgeBar
        }
    }

    private var topInfo: some View {
        Group {
            if linkFrom != nil {
                Text("Ok için hedef karta dokun (boşluğa dokun: iptal)")
                    .font(.footnote.weight(.medium))
                    .foregroundColor(.white)
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .background(Color.green.opacity(0.8))
                    .cornerRadius(12)
                    .padding(.top, 8)
            } else if model.nodes.isEmpty {
                Text("Boş yere uzun bas: kart ekle")
                    .font(.footnote).foregroundColor(.gray)
                    .padding(.top, 12)
            }
        }
    }

    // MARK: Gövde
    private var stage: some View {
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                Color.black
                    .contentShape(Rectangle())
                    .gesture(dragGesture.simultaneously(with: zoomGesture))
                ForEach(groupNodes) { n in card(n) }
                edgeLayer
                ForEach(cardNodes) { n in card(n) }
                handleLayer
                VStack {
                    topInfo
                    Spacer()
                    actionBar
                }
                .padding(.bottom, bottomInset)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            .clipped()
            .confirmationDialog("Ekle", isPresented: $showAddMenu, titleVisibility: .visible) {
                Button("Metin kartı") {
                    let id = model.addText(at: pendingWorld)
                    selNode = id
                    editing = OBEditTarget(id: id, isEdge: false)
                }
                Button("Not kartı") { pickFile = true }
                Button("Grup") { selNode = model.addGroup(at: pendingWorld) }
                Button("Vazgeç", role: .cancel) {}
            }
            .onAppear {
                viewSize = geo.size
                if !didFit { didFit = true; fit(geo.size) }
            }
            .onChange(of: geo.size) { viewSize = $0 }
        }
    }

    var body: some View {
        stage
            .confirmationDialog("Kart", isPresented: $showNodeMenu, titleVisibility: .hidden) {
                Button("Düzenle / Aç") { if let id = selNode { primaryAction(id) } }
                Button("Ok başlat") { linkFrom = selNode }
                Button("Renk") { showColors = true }
                Button("Sil", role: .destructive) { deleteSelected() }
                Button("Vazgeç", role: .cancel) {}
            }
            .navigationTitle(name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .navigationBarTrailing) {
                    Button { runUndo() } label: { Image(systemName: "arrow.uturn.backward") }
                        .disabled(model.undoCount == 0)
                    Button { runRedo() } label: { Image(systemName: "arrow.uturn.forward") }
                        .disabled(model.redoCount == 0)
                    Button { Haptics.light(); fit(viewSize) } label: { Image(systemName: "viewfinder") }
                    Menu {
                        Button {
                            let id = model.addText(at: centerWorld())
                            selNode = id
                            editing = OBEditTarget(id: id, isEdge: false)
                        } label: { Label("Metin kartı", systemImage: "text.alignleft") }
                        Button { pendingWorld = centerWorld(); pickFile = true } label: { Label("Not kartı", systemImage: "doc.text") }
                        Button { selNode = model.addGroup(at: centerWorld()) } label: { Label("Grup", systemImage: "square.grid.2x2") }
                        Button { runAutoLayout() } label: { Label("Otomatik düzenle", systemImage: "arrow.triangle.branch") }
                    } label: { Image(systemName: "plus") }
                }
            }
            .sheet(item: $editing) { t in
                OBCanvasTextSheet(title: sheetTitle(t), initial: model.textFor(t)) { model.setText(t, $0) }
            }
            .sheet(isPresented: $pickFile) {
                OBCanvasFilePicker(names: store.noteNames.filter { !store.isTrashed($0) }) { nm in
                    selNode = model.addFile(nm, at: pendingWorld)
                }
            }
            .onChange(of: selNode) { _ in showColors = false }
            .onChange(of: selEdge) { _ in showColors = false }
            .onAppear { model.refreshFiles() }
            .onDisappear { if model.dirty { model.save() } }
            .background(
                NavigationLink(destination: Group { if let n = openNote { OBEditorView(store: store, name: n) } },
                               isActive: Binding(get: { openNote != nil }, set: { if !$0 { openNote = nil } })) { EmptyView() }
            )
    }
}
