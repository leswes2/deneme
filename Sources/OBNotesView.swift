import SwiftUI
import UIKit

// MARK: - Yardımcılar
/// Baştaki --- frontmatter --- bölümünü atar (önizleme, özet, etiket için)
func obStripFrontmatter(_ s: String) -> String {
    guard s.hasPrefix("---") else { return s }
    let lines = s.components(separatedBy: "\n")
    guard lines.count > 1, lines[0].trimmingCharacters(in: .whitespaces) == "---" else { return s }
    for i in 1..<lines.count where lines[i].trimmingCharacters(in: .whitespaces) == "---" {
        return lines[(i + 1)...].joined(separator: "\n")
    }
    return s
}

struct OBNoteItem: Identifiable {
    let name: String
    let text: String
    let pinned: Bool
    let trashed: Bool
    var id: String { name }
}
enum OBFilter: Hashable { case all, pinned, trash, tag(String) }

// MARK: - Not listesi
struct OBNotesView: View {
    @ObservedObject var store: OBVaultStore
    @ObservedObject var mgr: OBVaultManager
    @AppStorage("accentHex") private var accentHex = Theme.defaultHex

    @State private var items = [OBNoteItem]()
    @State private var filter = OBFilter.all
    @State private var query = ""
    @State private var openName: String?
    @State private var showGraph = false
    @State private var showCanvases = false
    @State private var confirmEmpty = false
    @State private var importMsg = ""
    @State private var showImportMsg = false

    private var accent: Color { Color(hex: accentHex) }
    private var trashCount: Int { items.filter { $0.trashed }.count }

    private func reloadItems() {
        items = store.noteNames.map { n in
            OBNoteItem(name: n, text: store.readNote(n), pinned: store.isPinned(n), trashed: store.isTrashed(n))
        }
    }
    private func tagsOf(_ n: OBNoteItem) -> [String] { nxTags(obStripFrontmatter(n.text)) }

    private func tagCounts() -> [(String, Int)] {
        var d = [String: Int]()
        for n in items where !n.trashed { for t in tagsOf(n) { d[t.lowercased(), default: 0] += 1 } }
        return d.map { ($0.key, $0.value) }.sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.0 < $1.0 }
    }

    private var visible: [OBNoteItem] {
        var a = [OBNoteItem]()
        for n in items {
            if filter == .trash { if !n.trashed { continue } } else if n.trashed { continue }
            if filter == .pinned && !n.pinned { continue }
            if case .tag(let t) = filter, !tagsOf(n).contains(where: { $0.lowercased() == t }) { continue }
            a.append(n)
        }
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        if !q.isEmpty {
            if q.hasPrefix("#") {
                let t = String(q.dropFirst())
                a = a.filter { n in tagsOf(n).contains(where: { $0.lowercased().hasPrefix(t) }) }
            } else {
                a = a.filter { $0.name.lowercased().contains(q) || $0.text.lowercased().contains(q) }
            }
        }
        a.sort { x, y in
            if x.pinned != y.pinned { return x.pinned }
            return x.name.localizedCaseInsensitiveCompare(y.name) == .orderedAscending
        }
        return a
    }

    private func newNote(_ t: NXTemplate) {
        let n = store.createNote(t == .blank ? "Yeni not" : t.title, body: t.body(nxToday()))
        Haptics.success(); reloadItems(); openName = n
    }
    private func openDaily() {
        let n = nxToday()
        if let ex = store.actualName(n) { openName = ex }
        else { openName = store.createNote(n, body: NXTemplate.journal.body(n), tags: []); reloadItems() }
        Haptics.light()
    }
    private func act(_ f: () -> Void) { f(); Haptics.success(); reloadItems() }

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                chipBar
                if filter == .trash { trashBanner }
                if visible.isEmpty { emptyState } else { listBody }
            }
            .navigationTitle(store.info.name)
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Ara veya #etiket")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Menu {
                        Button { showCanvases = true } label: { Label("Canvas", systemImage: "square.grid.2x2") }
                        Button { mgr.lock() } label: {
                            Label(store.info.encrypted ? "Kilitle" : "Kasaları göster", systemImage: store.info.encrypted ? "lock" : "square.stack.3d.up")
                        }
                        if store.info.encrypted {
                            Button { mgr.lock() } label: { Label("Kasa değiştir", systemImage: "arrow.left.arrow.right") }
                        }
                        Button {
                            let r = obImportLegacy(into: store)
                            importMsg = r.imported == 0 && r.skipped == 0
                                ? "Aktarılacak eski not bulunamadı."
                                : "\(r.imported) not aktarıldı, \(r.skipped) not zaten vardı."
                            showImportMsg = true
                            reloadItems()
                        } label: { Label("Eski notları aktar (\(obLegacyCount()))", systemImage: "square.and.arrow.down") }
                    } label: { Image(systemName: store.info.encrypted ? "lock.shield" : "ellipsis.circle") }
                }
                ToolbarItemGroup(placement: .navigationBarTrailing) {
                    Button { Haptics.light(); showGraph = true } label: { Image(systemName: "network") }
                    Button { openDaily() } label: { Image(systemName: "calendar") }
                    Menu {
                        ForEach(NXTemplate.allCases) { t in
                            Button { newNote(t) } label: { Label(t.title, systemImage: t.icon) }
                        }
                    } label: { Image(systemName: "square.and.pencil") } primaryAction: { newNote(.blank) }
                }
            }
            .background(
                NavigationLink(destination: Group { if let n = openName { OBEditorView(store: store, name: n) } },
                               isActive: Binding(get: { openName != nil }, set: { if !$0 { openName = nil; reloadItems() } })) { EmptyView() }
            )
            .background(
                NavigationLink(destination: OBGraphView(store: store), isActive: $showGraph) { EmptyView() }
            )
            .background(
                NavigationLink(destination: OBCanvasListView(store: store), isActive: $showCanvases) { EmptyView() }
            )
        }
        .navigationViewStyle(.stack)
        .onAppear { reloadItems() }
        .onReceive(store.$paths) { _ in DispatchQueue.main.async { reloadItems() } }
        .onReceive(store.$meta) { _ in DispatchQueue.main.async { reloadItems() } }
        .alert("Çöp kutusu boşaltılsın mı?", isPresented: $confirmEmpty) {
            Button("Boşalt", role: .destructive) { act { store.emptyTrash() } }
            Button("Vazgeç", role: .cancel) {}
        } message: { Text("Çöpteki notlar kalıcı silinir.") }
        .alert("Eski notlar", isPresented: $showImportMsg) {
            Button("Tamam", role: .cancel) {}
        } message: { Text(importMsg) }
    }

    // MARK: Parçalar
    private var chipBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                chip("Tümü", filter == .all) { filter = .all }
                chip("Sabit", filter == .pinned) { filter = .pinned }
                ForEach(tagCounts(), id: \.0) { t in
                    chip("#\(t.0) \(t.1)", filter == .tag(t.0)) { filter = .tag(t.0) }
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
                Button {
                    if n.trashed { Haptics.light() } else { Haptics.light(); openName = n.name }
                } label: { row(n) }
                .buttonStyle(.plain)
                .contextMenu { menu(n) }
                .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                    if n.trashed {
                        Button(role: .destructive) { act { store.permDelete(n.name) } } label: { Label("Kalıcı sil", systemImage: "trash.slash") }
                    } else {
                        Button(role: .destructive) { act { store.trash(n.name) } } label: { Label("Çöpe at", systemImage: "trash") }
                    }
                }
                .swipeActions(edge: .leading) {
                    if n.trashed {
                        Button { act { store.restore(n.name) } } label: { Label("Geri yükle", systemImage: "arrow.uturn.backward") }.tint(.green)
                    } else {
                        Button { act { store.togglePin(n.name) } } label: { Label(n.pinned ? "Çöz" : "Sabitle", systemImage: "pin") }.tint(.orange)
                    }
                }
            }
        }.listStyle(.plain)
    }
    private func row(_ n: OBNoteItem) -> some View {
        let body = obStripFrontmatter(n.text)
        return VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                if n.pinned { Image(systemName: "pin.fill").font(.caption2).foregroundColor(accent) }
                Text(n.name).font(.headline).lineLimit(1)
            }
            let s = nxSnippet(body)
            if !s.isEmpty { Text(s).font(.subheadline).foregroundColor(.secondary).lineLimit(2) }
            let tg = Array(tagsOf(n).prefix(3))
            if !tg.isEmpty {
                HStack(spacing: 6) {
                    ForEach(tg, id: \.self) { t in Text("#\(t)").font(.caption2).foregroundColor(accent) }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .padding(.vertical, 4)
    }
    @ViewBuilder private func menu(_ n: OBNoteItem) -> some View {
        if n.trashed {
            Button { act { store.restore(n.name) } } label: { Label("Geri yükle", systemImage: "arrow.uturn.backward") }
            Button(role: .destructive) { act { store.permDelete(n.name) } } label: { Label("Kalıcı sil", systemImage: "trash.slash") }
        } else {
            Button { act { store.togglePin(n.name) } } label: { Label(n.pinned ? "Sabitlemeyi kaldır" : "Sabitle", systemImage: "pin") }
            Button(role: .destructive) { act { store.trash(n.name) } } label: { Label("Çöpe at", systemImage: "trash") }
        }
    }
}

// MARK: - Not düzenleyici
struct OBEditorView: View {
    @ObservedObject var store: OBVaultStore
    @State var name: String
    @State private var title: String
    @State private var text: String
    @State private var preview: Bool
    @State private var jump: String?
    @State private var showBack = false
    @State private var shareText: String?
    @State private var saveTask: Task<Void, Never>?
    @StateObject private var proxy = NXEditorProxy()
    @Environment(\.presentationMode) private var pm
    @AppStorage("accentHex") private var accentHex = Theme.defaultHex
    @AppStorage("nx.fontSize") private var fontSize = 17.0
    @AppStorage("nx.font") private var fontDesign = 0
    @AppStorage("nx.spacing") private var lineSpacing = 4.0

    init(store: OBVaultStore, name: String) {
        _store = ObservedObject(wrappedValue: store)
        _name = State(initialValue: name)
        _title = State(initialValue: name)
        _text = State(initialValue: store.readNote(name))
        _preview = State(initialValue: UserDefaults.standard.bool(forKey: "nx.startPreview"))
    }
    private var accent: Color { Color(hex: accentHex) }
    private var backs: [String] { store.backlinks(to: name) }

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 600_000_000)
            if !Task.isCancelled { store.saveNote(name, text) }
        }
    }
    private func commitRename() {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty || t == name { title = name; return }
        store.saveNote(name, text)
        if let n = store.renameNote(name, to: t) { name = n; title = n; Haptics.success() } else { title = name; Haptics.error() }
    }
    private func openLink(_ n: String) {
        store.saveNote(name, text)
        jump = store.ensureNote(n)
    }
    private func toggleTask(_ line: Int) {
        // önizleme satır numarası frontmatter'sız metne göre; farkı ekle
        let off = text.components(separatedBy: "\n").count - obStripFrontmatter(text).components(separatedBy: "\n").count
        let idx = line + off
        var lines = text.components(separatedBy: "\n")
        guard idx >= 0, idx < lines.count else { return }
        if let r = lines[idx].range(of: "[ ]") { lines[idx].replaceSubrange(r, with: "[x]") }
        else if let r = lines[idx].range(of: "[x]", options: .caseInsensitive) { lines[idx].replaceSubrange(r, with: "[ ]") }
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
                    NXPreview(text: obStripFrontmatter(text), size: CGFloat(fontSize), design: fontDesign, spacing: CGFloat(lineSpacing), accent: accent,
                              onToggle: { toggleTask($0) }, onOpen: { openLink($0) })
                        .padding(12)
                }
            } else {
                NXTextView(text: $text, size: CGFloat(fontSize), design: fontDesign, spacing: CGFloat(lineSpacing), proxy: proxy)
                    .padding(.horizontal, 8)
            }
            HStack {
                let w = nxWords(text)
                Text("\(w) kelime · ~\(max(1, w / 200)) dk").font(.caption2).foregroundColor(.gray)
                Spacer()
                Button { showBack = true } label: {
                    Label("Anan notlar \(backs.count)", systemImage: "arrow.turn.up.left").font(.caption)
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
        .onDisappear { commitRename(); store.saveNote(name, text) }
        .background(
            NavigationLink(destination: Group { if let j = jump { OBEditorView(store: store, name: j) } },
                           isActive: Binding(get: { jump != nil }, set: { if !$0 { jump = nil } })) { EmptyView() }
        )
        .sheet(isPresented: $showBack) { backSheet }
        .sheet(isPresented: Binding(get: { shareText != nil }, set: { if !$0 { shareText = nil } })) {
            if let s = shareText { ActivityView(items: [s]) }
        }
    }

    private var moreMenu: some View {
        Menu {
            Button { store.togglePin(name) } label: {
                Label(store.isPinned(name) ? "Sabitlemeyi kaldır" : "Sabitle", systemImage: "pin")
            }
            Button { fontSize = min(34, fontSize + 1) } label: { Label("Yazıyı büyüt", systemImage: "textformat.size.larger") }
            Button { fontSize = max(12, fontSize - 1) } label: { Label("Yazıyı küçült", systemImage: "textformat.size.smaller") }
            Button { store.saveNote(name, text); shareText = text } label: { Label("Metni paylaş", systemImage: "square.and.arrow.up") }
            Button(role: .destructive) {
                saveTask?.cancel()
                store.saveNote(name, text); store.trash(name); Haptics.success()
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
            .navigationTitle("Bu notu anan notlar")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .navigationBarTrailing) { Button("Bitti") { showBack = false } } }
        }
    }
}
