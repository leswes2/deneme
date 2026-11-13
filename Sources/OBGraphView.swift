import SwiftUI

// MARK: - Graf modeli (kuvvet tabanlı yerleşim)
final class OBGraphModel: ObservableObject {
    @Published var tick = 0
    var names = [String]()
    var x = [CGFloat](), y = [CGFloat](), vx = [CGFloat](), vy = [CGFloat]()
    var deg = [Int]()
    var tagOf = [String?]()
    var hexOf = [String?]()
    var links = [(Int, Int)]()
    var legend = [String]()
    var alpha: CGFloat = 1
    var pinned: Int?

    func load(store: OBVaultStore) {
        var old = [String: CGPoint]()
        for (i, nm) in names.enumerated() { old[nm] = CGPoint(x: x[i], y: y[i]) }
        let list = store.noteNames.filter { !store.isTrashed($0) }
        var map = [String: Int]()
        for (i, nm) in list.enumerated() { map[nm] = i }

        var nx = [CGFloat](), ny = [CGFloat]()
        for (i, nm) in list.enumerated() {
            if let p = old[nm] {
                nx.append(p.x); ny.append(p.y)
            } else {
                let a = CGFloat(i) * 2.4
                let r = 25 * CGFloat(i + 1).squareRoot()
                nx.append(cos(a) * r); ny.append(sin(a) * r)
            }
        }
        names = list; x = nx; y = ny
        vx = [CGFloat](repeating: 0, count: list.count)
        vy = [CGFloat](repeating: 0, count: list.count)

        var seen = Set<Int>()
        var lk = [(Int, Int)]()
        for (a, b) in store.index.edges() {
            guard let i = map[a], let j = map[b], i != j else { continue }
            let key = min(i, j) * 100000 + max(i, j)
            if seen.insert(key).inserted { lk.append((i, j)) }
        }
        links = lk

        var d = [Int](repeating: 0, count: list.count)
        for (i, j) in lk { d[i] += 1; d[j] += 1 }
        deg = d

        var tg = [String?]()
        var hx = [String?]()
        var cnt = [String: Int]()
        for nm in list {
            let t = store.index.tags(of: nm).first?.lowercased()
            tg.append(t)
            if let t = t { cnt[t, default: 0] += 1 }
            hx.append(OBFrontmatter.graphColor(in: store.readNote(nm)))
        }
        tagOf = tg
        hexOf = hx
        legend = cnt.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.map { $0.key }

        alpha = old.isEmpty ? 1 : 0.3
        tick += 1
    }

    func step() {
        let n = names.count
        if n == 0 { alpha = 0; return }
        var fx = [CGFloat](repeating: 0, count: n)
        var fy = [CGFloat](repeating: 0, count: n)

        // itme
        if n > 1 {
            for i in 0..<(n - 1) {
                for j in (i + 1)..<n {
                    var dx = x[i] - x[j]
                    var dy = y[i] - y[j]
                    var d2 = dx * dx + dy * dy
                    if d2 < 1 {
                        dx = CGFloat.random(in: -1...1)
                        dy = CGFloat.random(in: -1...1)
                        d2 = 1
                    }
                    if d2 > 90000 { continue }
                    let d = d2.squareRoot()
                    let f = 2600 / d2
                    let ux = dx / d * f
                    let uy = dy / d * f
                    fx[i] += ux; fy[i] += uy
                    fx[j] -= ux; fy[j] -= uy
                }
            }
        }
        // yay
        for (i, j) in links {
            let dx = x[j] - x[i]
            let dy = y[j] - y[i]
            let d = max(1, (dx * dx + dy * dy).squareRoot())
            let f = (d - 70) * 0.02
            let ux = dx / d * f
            let uy = dy / d * f
            fx[i] += ux; fy[i] += uy
            fx[j] -= ux; fy[j] -= uy
        }
        // merkeze çekim + hareket
        for i in 0..<n {
            fx[i] -= x[i] * 0.01
            fy[i] -= y[i] * 0.01
            if i == pinned { vx[i] = 0; vy[i] = 0; continue }
            vx[i] = max(-20, min(20, (vx[i] + fx[i] * alpha) * 0.8))
            vy[i] = max(-20, min(20, (vy[i] + fy[i] * alpha) * 0.8))
            x[i] += vx[i]
            y[i] += vy[i]
        }
        alpha *= 0.98
        if alpha < 0.02 { alpha = 0 }
        tick += 1
    }
}

// MARK: - Graf görünümü
struct OBGraphView: View {
    @ObservedObject var store: OBVaultStore
    @AppStorage("accentHex") private var accentHex = Theme.defaultHex
    @StateObject private var model = OBGraphModel()

    @State private var scale: CGFloat = 1
    @State private var baseScale: CGFloat = 1
    @State private var offset = CGSize.zero
    @State private var baseOffset = CGSize.zero
    @State private var dragNode: Int?
    @State private var dragBegan = false
    @State private var dragMoved = false
    @State private var viewSize = CGSize(width: 390, height: 700)
    @State private var didFit = false
    @State private var openName: String?

    // Araç çubuğu durumu
    @State private var selectMode = false
    @State private var selected = [String]()
    @State private var showPalette = false
    @State private var showDelete = false

    /// Alt etiket çubuğunu sekme çubuğunun üstüne almak için boşluk.
    /// Hâlâ arkada kalıyorsa bu sayıyı büyüt (örn. 80).
    private let bottomInset: CGFloat = 64

    private let timer = Timer.publish(every: 1.0 / 30.0, on: .main, in: .common).autoconnect()
    private let palette: [Color] = [.blue, .green, .orange, .purple, .cyan, .yellow, .pink, .mint]
    private let colorChoices = ["#FF3B30", "#FF9500", "#FFD60A", "#34C759",
                                "#30B0C7", "#0A84FF", "#BF5AF2", "#FF2D92"]

    private var accent: Color { Color(hex: accentHex) }

    private func radius(_ i: Int) -> CGFloat { 5 + CGFloat(min(model.deg[i], 12)) * 1.2 }

    private func colorFor(_ tag: String?) -> Color {
        guard let t = tag else { return accent }
        var h = 0
        for u in t.unicodeScalars { h = (h &* 31 &+ Int(u.value)) & 0x7fffffff }
        return palette[h % palette.count]
    }

    private func hexColor(_ h: String) -> Color {
        Color(hex: String(h.drop(while: { $0 == "#" })))
    }

    private func nodeColor(_ i: Int) -> Color {
        if i < model.hexOf.count, let h = model.hexOf[i] { return hexColor(h) }
        return colorFor(model.tagOf[i])
    }

    private func screen(_ i: Int, _ size: CGSize) -> CGPoint {
        CGPoint(x: size.width / 2 + offset.width + model.x[i] * scale,
                y: size.height / 2 + offset.height + model.y[i] * scale)
    }

    private func hit(_ p: CGPoint, _ size: CGSize) -> Int? {
        var best: Int?
        var bestD = CGFloat.greatestFiniteMagnitude
        for i in 0..<model.names.count {
            let s = screen(i, size)
            let d = hypot(s.x - p.x, s.y - p.y)
            let lim = max(radius(i) * scale, 18)
            if d <= lim && d < bestD { best = i; bestD = d }
        }
        return best
    }

    private func fit() {
        let n = model.names.count
        guard n > 0 else { return }
        let minX = model.x.min() ?? 0, maxX = model.x.max() ?? 0
        let minY = model.y.min() ?? 0, maxY = model.y.max() ?? 0
        let w = max(maxX - minX, 60) + 80
        let h = max(maxY - minY, 60) + 120
        let s = max(0.2, min(2, min(viewSize.width / w, viewSize.height / h)))
        scale = s; baseScale = s
        let cx = (minX + maxX) / 2, cy = (minY + maxY) / 2
        offset = CGSize(width: -cx * s, height: -cy * s)
        baseOffset = offset
    }

    // MARK: Çizim
    private func drawGraph(_ ctx: inout GraphicsContext, _ size: CGSize) {
        let n = model.names.count
        if n == 0 { return }
        var pts = [CGPoint]()
        for i in 0..<n { pts.append(screen(i, size)) }

        var edgePath = Path()
        var hotPath = Path()
        for (a, b) in model.links {
            if let d = dragNode, dragMoved, a == d || b == d {
                hotPath.move(to: pts[a]); hotPath.addLine(to: pts[b])
            } else {
                edgePath.move(to: pts[a]); edgePath.addLine(to: pts[b])
            }
        }
        ctx.stroke(edgePath, with: .color(Color.gray.opacity(0.45)), lineWidth: 1)
        ctx.stroke(hotPath, with: .color(accent), lineWidth: 1.6)

        let selSet = Set(selected)
        let showAll = scale >= 0.8
        for i in 0..<n {
            let p = pts[i]
            if p.x < -60 || p.y < -60 || p.x > size.width + 60 || p.y > size.height + 60 { continue }
            let r = radius(i) * scale
            let rect = CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)
            ctx.fill(Path(ellipseIn: rect), with: .color(nodeColor(i)))
            if selSet.contains(model.names[i]) {
                let g = r + 4
                let ring = CGRect(x: p.x - g, y: p.y - g, width: g * 2, height: g * 2)
                ctx.stroke(Path(ellipseIn: ring), with: .color(.white), lineWidth: 2)
            }
            if showAll || model.deg[i] >= 3 || selSet.contains(model.names[i]) {
                let t = Text(model.names[i]).font(.system(size: 10)).foregroundColor(Color.white.opacity(0.85))
                ctx.draw(t, at: CGPoint(x: p.x, y: p.y + r + 6), anchor: .top)
            }
        }
    }

    private func canvasView(_ t: Int, _ size: CGSize) -> some View {
        Canvas { ctx, sz in
            _ = t
            drawGraph(&ctx, sz)
        }
    }

    // MARK: Hareketler
    private func tapNode(_ i: Int) {
        let name = model.names[i]
        if selectMode {
            Haptics.light()
            if let k = selected.firstIndex(of: name) { selected.remove(at: k) } else { selected.append(name) }
        } else {
            Haptics.light()
            openName = name
        }
    }

    private func panGesture(_ size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { v in
                if !dragBegan {
                    dragBegan = true
                    dragMoved = false
                    dragNode = hit(v.startLocation, size)
                }
                if hypot(v.translation.width, v.translation.height) > 6 { dragMoved = true }
                if let i = dragNode {
                    if dragMoved {
                        model.pinned = i
                        model.x[i] = (v.location.x - size.width / 2 - offset.width) / scale
                        model.y[i] = (v.location.y - size.height / 2 - offset.height) / scale
                        model.alpha = max(model.alpha, 0.3)
                        model.tick += 1
                    }
                } else {
                    offset = CGSize(width: baseOffset.width + v.translation.width,
                                    height: baseOffset.height + v.translation.height)
                }
            }
            .onEnded { _ in
                if let i = dragNode, !dragMoved { tapNode(i) }
                if dragNode == nil { baseOffset = offset }
                model.pinned = nil
                dragBegan = false
                dragNode = nil
                dragMoved = false
            }
    }

    private var zoomGesture: some Gesture {
        MagnificationGesture()
            .onChanged { v in scale = max(0.2, min(4, baseScale * v)) }
            .onEnded { _ in baseScale = scale }
    }

    // MARK: İşlemler
    private func toggleSelectMode() {
        Haptics.light()
        selectMode.toggle()
        if !selectMode {
            selected = []
            showPalette = false
        }
    }

    private func linkSelected() {
        guard selected.count >= 2 else { return }
        let first = selected[0]
        let others = Array(selected.dropFirst())
        let text = store.readNote(first)
        let new = OBLinkEdit.addingLinks(others, to: text)
        if new != text { store.saveNote(first, new) }
        Haptics.success()
        model.load(store: store)
    }

    private func unlinkSelected() {
        guard selected.count >= 2 else { return }
        let first = selected[0]
        let others = Array(selected.dropFirst())
        let text = store.readNote(first)
        let new = OBLinkEdit.removingLinks(to: others, from: text)
        if new != text { store.saveNote(first, new) }
        Haptics.success()
        model.load(store: store)
    }

    private func applyColor(_ hex: String?) {
        for name in selected {
            let text = store.readNote(name)
            if hex == nil && OBFrontmatter.graphColor(in: text) == nil { continue }
            let new = OBFrontmatter.settingGraphColor(hex, in: text)
            if new != text { store.saveNote(name, new) }
        }
        Haptics.success()
        showPalette = false
        model.load(store: store)
    }

    private func deleteSelected() {
        for name in selected { store.trash(name) }
        selected = []
        Haptics.success()
        model.load(store: store)
    }

    private func pressColor() {
        if selected.isEmpty {
            if !selectMode { toggleSelectMode() }
        } else {
            Haptics.light()
            showPalette.toggle()
        }
    }

    private func pressDelete() {
        if selected.isEmpty {
            if !selectMode { toggleSelectMode() }
        } else {
            showDelete = true
        }
    }

    // MARK: Arayüz parçaları
    private func toolButton(_ icon: String, active: Bool, dim: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 17, weight: .semibold))
                .foregroundColor(.white)
                .frame(width: 40, height: 40)
                .background(Circle().fill(active ? accent : Color.white.opacity(0.12)))
                .opacity(dim ? 0.45 : 1)
        }
    }

    private var toolColumn: some View {
        VStack(spacing: 10) {
            toolButton("arrow.up.and.down.and.arrow.left.and.right", active: !selectMode) {
                if selectMode { toggleSelectMode() }
            }
            toolButton("link", active: selectMode) { toggleSelectMode() }
            toolButton("drop.fill", active: showPalette, dim: selected.isEmpty) { pressColor() }
            toolButton("trash", active: false, dim: selected.isEmpty) { pressDelete() }
            toolButton("arrow.up.left.and.down.right.magnifyingglass", active: false) {
                Haptics.light()
                model.alpha = 1
                fit()
            }
        }
        .padding(6)
        .background(RoundedRectangle(cornerRadius: 26).fill(Color.black.opacity(0.6)))
        .padding(.trailing, 8)
    }

    private var topActions: some View {
        VStack(spacing: 8) {
            if selectMode && selected.isEmpty {
                Text("Düğümlere dokunarak seç")
                    .font(.caption).foregroundColor(.white.opacity(0.8))
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .background(Capsule().fill(Color.black.opacity(0.6)))
            }
            if selectMode && selected.count == 1 {
                Text("1 seçili · bağlamak için bir tane daha seç")
                    .font(.caption).foregroundColor(.white.opacity(0.8))
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .background(Capsule().fill(Color.black.opacity(0.6)))
            }
            if selectMode && selected.count >= 2 {
                HStack(spacing: 10) {
                    Button { linkSelected() } label: {
                        Text("Bağla (\(selected.count))")
                            .font(.subheadline.weight(.semibold)).foregroundColor(.white)
                            .padding(.horizontal, 14).padding(.vertical, 8)
                            .background(Capsule().fill(accent))
                    }
                    Button { unlinkSelected() } label: {
                        Text("Bağlantıyı kaldır")
                            .font(.subheadline.weight(.semibold)).foregroundColor(.white)
                            .padding(.horizontal, 14).padding(.vertical, 8)
                            .background(Capsule().fill(Color.white.opacity(0.18)))
                    }
                }
            }
        }
        .padding(.top, 8)
    }

    private var palettePanel: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 12) {
                Button { applyColor(nil) } label: {
                    Text("Otomatik")
                        .font(.caption.weight(.semibold)).foregroundColor(.white)
                        .padding(.horizontal, 10).padding(.vertical, 8)
                        .background(Capsule().fill(Color.white.opacity(0.18)))
                }
                ForEach(colorChoices, id: \.self) { h in
                    Button { applyColor(h) } label: {
                        Circle().fill(hexColor(h)).frame(width: 30, height: 30)
                            .overlay(Circle().stroke(Color.white.opacity(0.6), lineWidth: 1))
                    }
                }
            }
            .padding(.horizontal, 12)
        }
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 16).fill(Color.black.opacity(0.75)))
        .padding(.horizontal, 12)
        .padding(.bottom, 6)
    }

    private var legendBar: some View {
        VStack(spacing: 4) {
            if !model.legend.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(model.legend.prefix(12), id: \.self) { t in
                            HStack(spacing: 4) {
                                Circle().fill(colorFor(t)).frame(width: 8, height: 8)
                                Text("#\(t)").font(.caption2).foregroundColor(.white.opacity(0.8))
                            }
                        }
                    }.padding(.horizontal, 12)
                }
            }
            Text("\(model.names.count) not · \(model.links.count) bağlantı")
                .font(.caption2).foregroundColor(.gray)
        }
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .background(Color.black.opacity(0.7))
    }

    private var overlayUI: some View {
        ZStack {
            VStack {
                topActions
                Spacer()
            }
            HStack {
                Spacer()
                toolColumn
            }
            VStack(spacing: 0) {
                Spacer()
                if showPalette && !selected.isEmpty { palettePanel }
                legendBar
                Color.clear.frame(height: bottomInset)
            }
        }
    }

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.black.ignoresSafeArea()
                canvasView(model.tick, geo.size)
                    .contentShape(Rectangle())
                    .gesture(panGesture(geo.size).simultaneously(with: zoomGesture))
                if model.names.isEmpty {
                    Text("Henüz not yok.").foregroundColor(.gray)
                }
                overlayUI
            }
            .onAppear { viewSize = geo.size }
            .onChange(of: geo.size) { viewSize = $0 }
        }
        .navigationTitle("Graf")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    Haptics.light()
                    model.alpha = 1
                    fit()
                } label: { Image(systemName: "arrow.up.left.and.down.right.magnifyingglass") }
            }
        }
        .onReceive(timer) { _ in
            if model.alpha > 0 { model.step() }
        }
        .onAppear {
            model.load(store: store)
            if !didFit {
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                    if !didFit { didFit = true; fit() }
                }
            }
        }
        .alert("Seçili notlar çöpe atılsın mı?", isPresented: $showDelete) {
            Button("Çöpe at", role: .destructive) { deleteSelected() }
            Button("Vazgeç", role: .cancel) {}
        } message: {
            Text("\(selected.count) not çöp kutusuna taşınacak.")
        }
        .background(
            NavigationLink(destination: Group { if let n = openName { OBEditorView(store: store, name: n) } },
                           isActive: Binding(get: { openName != nil },
                                             set: { if !$0 { openName = nil; model.load(store: store) } })) { EmptyView() }
        )
    }
}
