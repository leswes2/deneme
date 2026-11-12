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
    @AppStorage("vaultGrid") private var grid = true
    @State private var sheet: VXSheet?
    @State private var showImporter = false
    @State private var query = ""
    @State private var filter = 0
    @State private var selecting = false
    @State private var selected = Set<UUID>()
    @State private var pendingDelete = Set<UUID>()
    @State private var askDelete = false

    private var shown: [VXItem] {
        store.items.filter { it in
            let okKind: Bool
            switch filter {
            case 1: okKind = it.kind == "image"
            case 2: okKind = it.kind == "video"
            case 3: okKind = it.kind == "pdf"
            case 4: okKind = !["image", "video", "pdf"].contains(it.kind)
            default: okKind = true
            }
            guard okKind else { return false }
            if query.isEmpty { return true }
            let q = query.lowercased()
            return it.name.lowercased().contains(q) || it.typeDesc.lowercased().contains(q)
                || (it.snippet ?? "").lowercased().contains(q)
        }
    }

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                Picker("", selection: $filter) {
                    Text("Hepsi").tag(0)
                    Text("Foto").tag(1)
                    Text("Video").tag(2)
                    Text("PDF").tag(3)
                    Text("Diğer").tag(4)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                banners
                content
                if selecting { selectBar }
            }
            .navigationTitle("Kasa")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button(selecting ? "Bitti" : "Seç") {
                        selecting.toggle()
                        selected.removeAll()
                    }.disabled(store.items.isEmpty)
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    HStack(spacing: 16) {
                        Button { grid.toggle() } label: { Image(systemName: grid ? "list.bullet" : "square.grid.2x2") }
                        Menu {
                            Button { sheet = .photos } label: { Label("Fotoğraf / Video", systemImage: "photo.on.rectangle") }
                            Button { showImporter = true } label: { Label("Dosyalar", systemImage: "folder") }
                        } label: { Image(systemName: "plus") }
                    }
                }
            }
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .automatic), prompt: "Dosya ara")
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
        .alert("Silinsin mi?", isPresented: $askDelete) {
            Button("Sil", role: .destructive) {
                store.delete(pendingDelete)
                selected.subtract(pendingDelete)
                pendingDelete = []
                if store.items.isEmpty { selecting = false }
                Haptics.success()
            }
            Button("Vazgeç", role: .cancel) {}
        } message: {
            Text("\(pendingDelete.count) dosya kasadan kalıcı olarak silinecek. Bu işlem geri alınamaz.")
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

    @ViewBuilder private var banners: some View {
        if let p = store.problem {
            HStack {
                Image(systemName: "exclamationmark.triangle.fill").foregroundColor(.orange)
                Text(p).font(.footnote)
                Spacer()
                Button("Tekrar dene") { store.setup() }.font(.footnote)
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
        if shown.isEmpty { empty }
        else if grid { gridView }
        else { listView }
    }

    private var empty: some View {
        VStack(spacing: 12) {
            Spacer()
            Image(systemName: "lock.shield").font(.system(size: 54)).foregroundColor(.secondary)
            Text(store.items.isEmpty ? "Kasa boş" : "Sonuç yok").font(.headline)
            if store.items.isEmpty {
                Text("Sağ üstteki + ile fotoğraf, video, PDF ve her türlü dosyayı ekleyebilirsin. Sen silmedikçe kalır.")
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
                ForEach(shown) { it in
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
            ForEach(shown) { it in
                VXRow(item: it, selecting: selecting, isOn: selected.contains(it.id))
                    .contentShape(Rectangle())
                    .onTapGesture { tap(it) }
                    .contextMenu { menu(it) }
                    .swipeActions(edge: .trailing) {
                        Button(role: .destructive) { ask([it.id]) } label: { Label("Sil", systemImage: "trash") }
                    }
            }
        }
        .listStyle(.plain)
    }

    @ViewBuilder private func menu(_ it: VXItem) -> some View {
        Button { open(it) } label: { Label("Aç", systemImage: "eye") }
        Button { share([it.id]) } label: { Label("Dışa aktar", systemImage: "square.and.arrow.up") }
        Button(role: .destructive) { ask([it.id]) } label: { Label("Sil", systemImage: "trash") }
    }

    private var selectBar: some View {
        HStack {
            Button(selected.count == shown.count ? "Seçimi kaldır" : "Hepsini seç") {
                selected = selected.count == shown.count ? [] : Set(shown.map { $0.id })
            }
            Spacer()
            Button { share(Array(selected)) } label: { Label("Dışa aktar", systemImage: "square.and.arrow.up") }
                .disabled(selected.isEmpty)
            Button(role: .destructive) { ask(selected) } label: { Label("Sil (\(selected.count))", systemImage: "trash") }
                .disabled(selected.isEmpty)
                .padding(.leading, 12)
        }
        .padding(12)
        .background(.ultraThinMaterial)
    }

    private func tap(_ it: VXItem) {
        if selecting {
            if selected.contains(it.id) { selected.remove(it.id) } else { selected.insert(it.id) }
            Haptics.light()
        } else {
            open(it)
        }
    }
    private func open(_ it: VXItem) { Haptics.light(); sheet = .detail(it.id) }
    private func ask(_ ids: Set<UUID>) { pendingDelete = ids; askDelete = true }
    private func share(_ ids: [UUID]) {
        store.exportURLs(ids) { urls in
            if urls.isEmpty { store.notice = "Dışa aktarılamadı" } else { sheet = .share(urls) }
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

// MARK: - Detay (önizleme + bilgi)
struct VXDetail: View {
    let itemID: UUID
    @ObservedObject var lock: AppLock
    @ObservedObject private var store = VXStore.shared
    @Environment(\.presentationMode) private var pm
    @State private var mode = 0
    @State private var plain: URL?
    @State private var player: AVPlayer?
    @State private var text = ""
    @State private var failed = false
    @State private var pop: VXPop?
    @State private var shareItems: [URL] = []
    @State private var askDelete = false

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
                        Button(role: .destructive) { askDelete = true } label: { Image(systemName: "trash") }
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
        .alert("Silinsin mi?", isPresented: $askDelete) {
            Button("Sil", role: .destructive) {
                store.delete([itemID])
                pm.wrappedValue.dismiss()
            }
            Button("Vazgeç", role: .cancel) {}
        } message: {
            Text("Bu dosya kasadan kalıcı olarak silinecek.")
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
