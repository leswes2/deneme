import SwiftUI
import AVKit
import UniformTypeIdentifiers

enum VXSheet: Identifiable {
    case photos
    case detail(UUID)
    case share([URL])
    var id: String {
        switch self {
        case .photos: return "photos"
        case .detail(let i): return "detail-" + i.uuidString
        case .share: return "share"
        }
    }
}

enum VXPop: Int, Identifiable {
    case share, quick
    var id: Int { rawValue }
}

// MARK: - Ana kasa ekranı
struct VXVaultView: View {
    @EnvironmentObject private var lock: AppLock
    @ObservedObject private var store = VXStore.shared
    @ObservedObject private var org = VXOrg.shared
    @AppStorage("vaultGrid") private var grid = true
    @State private var tab = 0            // 0 Medya, 1 Dosyalar, 2 Çöp
    @State private var openFolder: UUID?
    @State private var sheet: VXSheet?
    @State private var showImporter = false
    @State private var query = ""
    @State private var selecting = false
    @State private var selected = Set<UUID>()
    @State private var purgeIDs = Set<UUID>()
    @State private var purgeAll = false
    @State private var askPurge = false

    private var section: String { tab == 0 ? "media" : "files" }
    private var trashedIDs: Set<UUID> { Set(org.bin.map { $0.id }) }

    private var currentFolder: VXFolder? {
        guard let id = openFolder else { return nil }
        return org.folders.first { $0.id == id }
    }

    private func matches(_ it: VXItem) -> Bool {
        if query.isEmpty { return true }
        let q = query.lowercased()
        return it.name.lowercased().contains(q) || it.typeDesc.lowercased().contains(q)
            || (it.snippet ?? "").lowercased().contains(q)
    }

    private var visibleItems: [VXItem] {
        let t = trashedIDs
        if tab == 2 { return store.items.filter { t.contains($0.id) && matches($0) } }
        let live = store.items.filter { !t.contains($0.id) && VXOrg.section($0.kind) == section }
        if let f = currentFolder {
            let ids = Set(f.itemIDs)
            return live.filter { ids.contains($0.id) && matches($0) }
        }
        if !query.isEmpty { return live.filter { matches($0) } }
        let inFolders = Set(org.folders.flatMap { $0.itemIDs })
        return live.filter { !inFolders.contains($0.id) }
    }

    private var visibleFolders: [VXFolder] {
        guard tab != 2, openFolder == nil else { return [] }
        let q = query.lowercased()
        return org.folders
            .filter { $0.section == section && (q.isEmpty || $0.name.lowercased().contains(q)) }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    private func count(_ f: VXFolder) -> Int {
        let t = trashedIDs
        let ids = Set(store.items.map { $0.id })
        return f.itemIDs.filter { ids.contains($0) && !t.contains($0) }.count
    }

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                Picker("", selection: $tab) {
                    Text("Medya").tag(0)
                    Text("Dosyalar").tag(1)
                    Text(org.bin.isEmpty ? "Çöp" : "Çöp (\(org.bin.count))").tag(2)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                banners
                content
                if selecting { selectBar }
            }
            .navigationTitle(currentFolder?.name ?? (tab == 2 ? "Çöp Kutusu" : "Kasa"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    HStack(spacing: 14) {
                        if openFolder != nil {
                            Button {
                                openFolder = nil
                                selecting = false
                                selected.removeAll()
                            } label: { Label("Geri", systemImage: "chevron.left") }
                        }
                        Button(selecting ? "Bitti" : "Seç") {
                            selecting.toggle()
                            selected.removeAll()
                        }.disabled(visibleItems.isEmpty)
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    HStack(spacing: 16) {
                        Button { grid.toggle() } label: { Image(systemName: grid ? "list.bullet" : "square.grid.2x2") }
                        if tab == 2 {
                            Button("Boşalt") { purgeAll = true; askPurge = true }.disabled(org.bin.isEmpty)
                        } else {
                            Menu {
                                Button { sheet = .photos } label: { Label("Fotoğraf / Video", systemImage: "photo.on.rectangle") }
                                Button { showImporter = true } label: { Label("Dosyalar", systemImage: "folder") }
                                if openFolder == nil {
                                    Button { newFolder(with: []) } label: { Label("Yeni klasör", systemImage: "folder.badge.plus") }
                                }
                            } label: { Image(systemName: "plus") }
                        }
                    }
                }
            }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .automatic), prompt: "Ara")
        }
        .navigationViewStyle(.stack)
        .sheet(item: $sheet, onDismiss: { store.clearTemp() }) { s in
            switch s {
            case .photos:
                VXPhotoPicker { results in
                    sheet = nil
                    store.importPhotos(results)
                }
            case .detail(let id):
                VXDetail(itemID: id, lock: lock)
            case .share(let urls):
                VXShareSheet(items: urls)
            }
        }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.item], allowsMultipleSelection: true) { res in
            switch res {
            case .success(let urls): store.importFiles(urls)
            case .failure(let e): store.notice = e.localizedDescription
            }
        }
        .alert(purgeAll ? "Çöp boşaltılsın mı?" : "Kalıcı olarak silinsin mi?", isPresented: $askPurge) {
            Button("Kalıcı sil", role: .destructive) {
                if purgeAll { org.emptyTrash() } else { org.purge(purgeIDs) }
                selected.removeAll()
                Haptics.success()
            }
            Button("Vazgeç", role: .cancel) {}
        } message: {
            Text(purgeAll ? "Çöpteki tüm dosyalar kalıcı olarak silinecek. Geri alınamaz."
                          : "\(purgeIDs.count) dosya kalıcı olarak silinecek. Geri alınamaz.")
        }
        .onChange(of: tab) { _ in
            openFolder = nil
            selecting = false
            selected.removeAll()
            query = ""
        }
        .onChange(of: org.folders) { _ in
            if openFolder != nil && currentFolder == nil { openFolder = nil }
        }
        .onChange(of: lock.locked) { l in
            if l {
                sheet = nil
                showImporter = false
                selecting = false
                selected.removeAll()
                store.clearTemp()
            }
        }
        .overlay(Group {
            if lock.cover || lock.locked { Color(UIColor.systemBackground).ignoresSafeArea() }
        })
    }

    // MARK: Parçalar
    @ViewBuilder private var banners: some View {
        if let p = store.problem {
            HStack {
                Image(systemName: "exclamationmark.triangle.fill").foregroundColor(.orange)
                Text(p).font(.footnote)
                Spacer()
                Button("Tekrar dene") { store.setup(); org.load() }.font(.footnote)
            }
            .padding(10)
            .background(Color(UIColor.secondarySystemBackground))
        }
        if store.busy > 0 {
            HStack(spacing: 8) {
                ProgressView()
                Text("Şifreleniyor… (\(store.busy))").font(.footnote)
                Spacer()
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
        }
        if let n = store.notice {
            HStack {
                Image(systemName: "info.circle")
                Text(n).font(.footnote)
                Spacer()
                Button { store.notice = nil } label: { Image(systemName: "xmark") }
            }
            .padding(10)
            .background(Color(UIColor.secondarySystemBackground))
        }
        if !store.items.isEmpty {
            Text("\(store.items.count) dosya · \(VXMeta.human(store.totalSize))")
                .font(.caption2)
                .foregroundColor(.secondary)
                .padding(.bottom, 4)
        }
    }

    @ViewBuilder private var content: some View {
        if visibleFolders.isEmpty && visibleItems.isEmpty { empty }
        else if grid { gridView }
        else { listView }
    }

    private var emptyTitle: String {
        if tab == 2 { return "Çöp kutusu boş" }
        if !query.isEmpty { return "Sonuç yok" }
        if currentFolder != nil { return "Klasör boş" }
        return tab == 0 ? "Medya boş" : "Dosya yok"
    }

    private var emptyHint: String {
        if !query.isEmpty { return "" }
        if tab == 2 { return "Sildiğin dosyalar önce buraya düşer, istersen geri alırsın." }
        if currentFolder != nil { return "Dosyaları seçip Klasör menüsünden bu klasöre ekleyebilirsin." }
        return tab == 0 ? "Sağ üstteki + ile fotoğraf ve video ekle."
                        : "Sağ üstteki + ile PDF, metin ve diğer dosyaları ekle."
    }

    private var empty: some View {
        VStack(spacing: 12) {
            Spacer()
            Image(systemName: tab == 2 ? "trash" : "lock.shield").font(.system(size: 54)).foregroundColor(.secondary)
            Text(emptyTitle).font(.headline)
            if !emptyHint.isEmpty {
                Text(emptyHint)
                    .font(.footnote)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
            }
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    private var gridView: some View {
        ScrollView {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 8)], spacing: 10) {
                ForEach(visibleFolders) { f in
                    VXFolderTile(folder: f, count: count(f))
                        .onTapGesture { enter(f) }
                        .contextMenu { folderActions(f) }
                }
                ForEach(visibleItems) { it in
                    VXTile(item: it, selecting: selecting, isOn: selected.contains(it.id))
                        .onTapGesture { tap(it) }
                        .contextMenu { menu(it) }
                }
            }
            .padding(10)
        }
    }

    private var listView: some View {
        List {
            ForEach(visibleFolders) { f in
                VXFolderRow(folder: f, count: count(f))
                    .contentShape(Rectangle())
                    .onTapGesture { enter(f) }
                    .contextMenu { folderActions(f) }
            }
            ForEach(visibleItems) { it in
                VXRow(item: it, selecting: selecting, isOn: selected.contains(it.id))
                    .contentShape(Rectangle())
                    .onTapGesture { tap(it) }
                    .contextMenu { menu(it) }
                    .swipeActions(edge: .trailing) {
                        if tab == 2 {
                            Button(role: .destructive) { askPurgeFor([it.id]) } label: { Label("Kalıcı sil", systemImage: "trash") }
                            Button { org.restore([it.id]) } label: { Label("Geri al", systemImage: "arrow.uturn.backward") }
                                .tint(.green)
                        } else {
                            Button(role: .destructive) { org.moveToTrash([it.id]) } label: { Label("Çöpe at", systemImage: "trash") }
                        }
                    }
            }
        }
        .listStyle(.plain)
    }

    @ViewBuilder private func menu(_ it: VXItem) -> some View {
        Button { open(it) } label: { Label("Aç", systemImage: "eye") }
        Button { share([it.id]) } label: { Label("Dışa aktar", systemImage: "square.and.arrow.up") }
        if tab == 2 {
            Button { org.restore([it.id]); Haptics.success() } label: { Label("Geri yükle", systemImage: "arrow.uturn.backward") }
            Button(role: .destructive) { askPurgeFor([it.id]) } label: { Label("Kalıcı sil", systemImage: "trash") }
        } else {
            Menu { folderMenu([it.id]) } label: { Label("Klasöre taşı", systemImage: "folder") }
            Button(role: .destructive) { org.moveToTrash([it.id]) } label: { Label("Çöpe at", systemImage: "trash") }
        }
    }

    @ViewBuilder private func folderActions(_ f: VXFolder) -> some View {
        Button { renameFolder(f) } label: { Label("Yeniden adlandır", systemImage: "pencil") }
        Button { org.removeFolder(f.id) } label: { Label("Klasörü kaldır (dosyalar kalır)", systemImage: "folder.badge.minus") }
        Button(role: .destructive) {
            org.moveToTrash(Set(f.itemIDs))
            org.removeFolder(f.id)
        } label: { Label("Klasör ve dosyaları çöpe at", systemImage: "trash") }
    }

    @ViewBuilder private func folderMenu(_ ids: Set<UUID>) -> some View {
        Button { newFolder(with: ids) } label: { Label("Yeni klasör…", systemImage: "folder.badge.plus") }
        ForEach(org.folders.filter { $0.section == section }) { f in
            Button { org.move(ids, to: f.id); selected.removeAll(); Haptics.success() } label: {
                Label(f.name + " klasörüne ekle", systemImage: "folder")
            }
        }
        if ids.contains(where: { org.folderOf($0) != nil }) {
            Button { org.move(ids, to: nil); selected.removeAll() } label: {
                Label("Klasörden çıkar", systemImage: "arrow.up.doc")
            }
        }
    }

    private var selectBar: some View {
        HStack(spacing: 14) {
            Button(selected.count == visibleItems.count ? "Kaldır" : "Hepsi") {
                selected = selected.count == visibleItems.count ? [] : Set(visibleItems.map { $0.id })
            }
            Spacer()
            if tab == 2 {
                Button { org.restore(selected); selected.removeAll(); Haptics.success() } label: {
                    Label("Geri al", systemImage: "arrow.uturn.backward")
                }.disabled(selected.isEmpty)
                Button(role: .destructive) { askPurgeFor(selected) } label: {
                    Label("Kalıcı sil", systemImage: "trash")
                }.disabled(selected.isEmpty)
            } else {
                Menu { folderMenu(selected) } label: { Label("Klasör", systemImage: "folder.badge.plus") }
                    .disabled(selected.isEmpty)
                Button { share(Array(selected)) } label: { Image(systemName: "square.and.arrow.up") }
                    .disabled(selected.isEmpty)
                Button(role: .destructive) { org.moveToTrash(selected); selected.removeAll() } label: {
                    Label("Çöpe at", systemImage: "trash")
                }.disabled(selected.isEmpty)
            }
        }
        .font(.subheadline)
        .padding(12)
        .background(.ultraThinMaterial)
    }

    // MARK: Eylemler
    private func tap(_ it: VXItem) {
        if selecting {
            if selected.contains(it.id) { selected.remove(it.id) } else { selected.insert(it.id) }
            Haptics.light()
        } else {
            open(it)
        }
    }
    private func open(_ it: VXItem) { Haptics.light(); sheet = .detail(it.id) }
    private func enter(_ f: VXFolder) {
        Haptics.light()
        query = ""
        selecting = false
        selected.removeAll()
        openFolder = f.id
    }
    private func askPurgeFor(_ ids: Set<UUID>) { purgeIDs = ids; purgeAll = false; askPurge = true }
    private func share(_ ids: [UUID]) {
        store.exportURLs(ids) { urls in
            if urls.isEmpty { store.notice = "Dışa aktarılamadı" } else { sheet = .share(urls) }
        }
    }
    private func newFolder(with ids: Set<UUID>) {
        VXPrompt.ask(title: "Yeni klasör",
                     message: ids.isEmpty ? nil : "\(ids.count) dosya klasöre konacak",
                     ok: "Oluştur") { name in
            org.createFolder(name: name, section: section, items: ids)
            selected.removeAll()
            Haptics.success()
        }
    }
    private func renameFolder(_ f: VXFolder) {
        VXPrompt.ask(title: "Klasör adı", text: f.name, ok: "Kaydet") { name in
            org.rename(f.id, to: name)
        }
    }
}

// MARK: - Küçük görsel
struct VXThumb: View {
    let item: VXItem
    @State private var img: UIImage?
    var body: some View {
        ZStack {
            Color(UIColor.secondarySystemBackground)
            if let img = img {
                Image(uiImage: img).resizable().scaledToFill()
            } else if item.kind == "text", let s = item.snippet {
                Text(s)
                    .font(.system(size: 8, design: .monospaced))
                    .foregroundColor(.secondary)
                    .padding(6)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            } else {
                Image(systemName: VXKind.symbol(item.kind)).font(.system(size: 28)).foregroundColor(.secondary)
            }
        }
        .onAppear {
            if img == nil && item.hasThumb { VXStore.shared.thumbnail(item) { img = $0 } }
        }
    }
}

struct VXTile: View {
    let item: VXItem
    let selecting: Bool
    let isOn: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Color.clear
                .aspectRatio(1, contentMode: .fit)
                .overlay(VXThumb(item: item))
                .overlay(alignment: .bottomTrailing) { badge }
                .overlay(alignment: .topTrailing) { check }
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .contentShape(RoundedRectangle(cornerRadius: 10))
            Text(item.name).font(.caption2).lineLimit(1)
            Text(VXMeta.human(item.size)).font(.system(size: 10)).foregroundColor(.secondary)
        }
    }

    @ViewBuilder private var badge: some View {
        if item.kind == "video" || item.kind == "audio" {
            HStack(spacing: 3) {
                Image(systemName: item.kind == "video" ? "play.fill" : "waveform").font(.system(size: 9))
                if let d = item.duration { Text(VXMeta.dur(d)).font(.system(size: 10, weight: .semibold)) }
            }
            .foregroundColor(.white)
            .padding(.horizontal, 6)
            .padding(.vertical, 3)
            .background(Color.black.opacity(0.55))
            .clipShape(Capsule())
            .padding(5)
        }
    }

    @ViewBuilder private var check: some View {
        if selecting {
            Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 22))
                .foregroundColor(isOn ? .accentColor : .white)
                .shadow(radius: 2)
                .padding(6)
        }
    }
}

struct VXRow: View {
    let item: VXItem
    let selecting: Bool
    let isOn: Bool
    var body: some View {
        HStack(spacing: 12) {
            if selecting {
                Image(systemName: isOn ? "checkmark.circle.fill" : "circle")
                    .foregroundColor(isOn ? .accentColor : .secondary)
            }
            VXThumb(item: item)
                .frame(width: 54, height: 54)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name).font(.subheadline.weight(.medium)).lineLimit(1)
                Text(item.typeDesc + " · " + VXMeta.human(item.size)).font(.caption).foregroundColor(.secondary).lineLimit(1)
                Text(VXMeta.dateStr(item.added)).font(.caption2).foregroundColor(.secondary)
            }
            Spacer()
        }
        .padding(.vertical, 2)
    }
}

struct VXFolderTile: View {
    let folder: VXFolder
    let count: Int
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Color.clear
                .aspectRatio(1, contentMode: .fit)
                .overlay(
                    ZStack {
                        Color(UIColor.secondarySystemBackground)
                        VStack(spacing: 4) {
                            Image(systemName: "folder.fill").font(.system(size: 44)).foregroundColor(.accentColor)
                            Text("\(count) öğe").font(.caption2).foregroundColor(.secondary)
                        }
                    }
                )
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .contentShape(RoundedRectangle(cornerRadius: 10))
            Text(folder.name).font(.caption2.weight(.semibold)).lineLimit(1)
            Text(" ").font(.system(size: 10))
        }
    }
}

struct VXFolderRow: View {
    let folder: VXFolder
    let count: Int
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "folder.fill")
                .font(.system(size: 30))
                .foregroundColor(.accentColor)
                .frame(width: 54, height: 54)
            VStack(alignment: .leading, spacing: 2) {
                Text(folder.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                Text("\(count) öğe").font(.caption).foregroundColor(.secondary)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.caption).foregroundColor(.secondary)
        }
        .padding(.vertical, 2)
    }
}

// MARK: - Detay (önizleme + bilgi)
struct VXDetail: View {
    let itemID: UUID
    @ObservedObject var lock: AppLock
    @ObservedObject private var store = VXStore.shared
    @ObservedObject private var org = VXOrg.shared
    @Environment(\.presentationMode) private var pm
    @State private var mode = 0
    @State private var plain: URL?
    @State private var player: AVPlayer?
    @State private var text = ""
    @State private var failed = false
    @State private var pop: VXPop?
    @State private var shareItems: [URL] = []
    @State private var askPurge = false

    private var item: VXItem? { store.items.first { $0.id == itemID } }

    var body: some View {
        NavigationView {
            Group {
                if let it = item {
                    VStack(spacing: 0) {
                        Picker("", selection: $mode) {
                            Text("Önizleme").tag(0)
                            Text("Bilgi").tag(1)
                        }
                        .pickerStyle(.segmented)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        if mode == 0 { preview(it) } else { info(it) }
                    }
                } else {
                    Text("Dosya bulunamadı").foregroundColor(.secondary)
                }
            }
            .navigationTitle(item?.name ?? "")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("Kapat") { pm.wrappedValue.dismiss() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    HStack(spacing: 16) {
                        Button { shareNow() } label: { Image(systemName: "square.and.arrow.up") }
                        if org.isTrashed(itemID) {
                            Button {
                                org.restore([itemID])
                                pm.wrappedValue.dismiss()
                            } label: { Image(systemName: "arrow.uturn.backward") }
                            Button(role: .destructive) { askPurge = true } label: { Image(systemName: "trash") }
                        } else {
                            Button(role: .destructive) {
                                org.moveToTrash([itemID])
                                pm.wrappedValue.dismiss()
                            } label: { Image(systemName: "trash") }
                        }
                    }
                }
            }
        }
        .navigationViewStyle(.stack)
        .onAppear { prepare() }
        .onDisappear {
            player?.pause()
            player = nil
            store.clearTemp(for: itemID)
        }
        .sheet(item: $pop) { p in
            switch p {
            case .share:
                VXShareSheet(items: shareItems)
            case .quick:
                if let u = plain { VXQuickLook(url: u).ignoresSafeArea() }
            }
        }
        .alert("Kalıcı olarak silinsin mi?", isPresented: $askPurge) {
            Button("Kalıcı sil", role: .destructive) {
                org.purge([itemID])
                pm.wrappedValue.dismiss()
            }
            Button("Vazgeç", role: .cancel) {}
        } message: {
            Text("Bu dosya kalıcı olarak silinecek. Geri alınamaz.")
        }
        .overlay(Group {
            if lock.cover || lock.locked { Color(UIColor.systemBackground).ignoresSafeArea() }
        })
    }

    private func prepare() {
        guard let it = item else { return }
        if it.kind == "text" {
            store.readHead(it) { text = $0 }
        }
        store.plainURL(it) { u in
            guard let u = u else { failed = true; return }
            plain = u
            if it.kind == "video" || it.kind == "audio" { player = AVPlayer(url: u) }
        }
    }

    private func shareNow() {
        if let u = plain {
            shareItems = [u]
            pop = .share
            return
        }
        store.exportURLs([itemID]) { urls in
            if !urls.isEmpty { shareItems = urls; pop = .share }
        }
    }

    @ViewBuilder private func preview(_ it: VXItem) -> some View {
        if it.kind == "text" {
            ScrollView {
                Text(text.isEmpty ? "…" : text)
                    .font(.system(size: 13, design: .monospaced))
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
            }
        } else if failed {
            Text("Dosya çözülemedi").foregroundColor(.secondary).frame(maxHeight: .infinity)
        } else if let u = plain {
            switch it.kind {
            case "image":
                VXZoomImage(url: u)
            case "video", "audio":
                if let p = player { VideoPlayer(player: p) } else { ProgressView() }
            case "pdf":
                VXPDFView(url: u)
            default:
                VStack(spacing: 14) {
                    Image(systemName: VXKind.symbol(it.kind)).font(.system(size: 60)).foregroundColor(.secondary)
                    Text(it.typeDesc).font(.headline)
                    Button("Hızlı Bak ile önizle") { pop = .quick }.buttonStyle(.borderedProminent)
                    Text("Önizleme açılmazsa sağ üstten paylaşıp başka uygulamada açabilirsin.")
                        .font(.footnote)
                        .foregroundColor(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 32)
                }
                .frame(maxHeight: .infinity)
            }
        } else {
            ProgressView("Çözülüyor…").frame(maxHeight: .infinity)
        }
    }

    private func info(_ it: VXItem) -> some View {
        List {
            Section("Özet") {
                ForEach(it.summary) { kv in kvRow(kv) }
            }
            if let s = it.snippet, !s.isEmpty {
                Section("İçerik başı") {
                    Text(s).font(.system(size: 12, design: .monospaced)).textSelection(.enabled)
                }
            }
            if !it.details.isEmpty {
                Section("Tüm ayrıntılar (\(it.details.count))") {
                    ForEach(it.details) { kv in kvRow(kv) }
                }
            }
        }
        .listStyle(.insetGrouped)
    }

    private func kvRow(_ kv: VXKV) -> some View {
        HStack(alignment: .top) {
            Text(kv.k).foregroundColor(.secondary)
            Spacer(minLength: 12)
            Text(kv.v).multilineTextAlignment(.trailing).textSelection(.enabled)
        }
        .font(.footnote)
    }
}
