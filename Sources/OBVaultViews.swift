import SwiftUI

// MARK: - Kök: kasa açıksa notlar, değilse kasa listesi
struct OBNotesRoot: View {
    @ObservedObject private var mgr = OBVaultManager.shared
    var body: some View {
        Group {
            if let s = mgr.store {
                OBNotesView(store: s, mgr: mgr).id(s.info.id)
            } else {
                OBVaultListView(mgr: mgr)
            }
        }
    }
}

enum OBSheet: Identifiable {
    case create, unlock(UUID), rename(UUID), password(UUID)
    var id: String {
        switch self {
        case .create: return "c"
        case .unlock(let i): return "u" + i.uuidString
        case .rename(let i): return "r" + i.uuidString
        case .password(let i): return "p" + i.uuidString
        }
    }
}

// MARK: - Kasa listesi
struct OBVaultListView: View {
    @ObservedObject var mgr: OBVaultManager
    @AppStorage("accentHex") private var accentHex = Theme.defaultHex
    @State private var sheet: OBSheet?
    @State private var deleting: OBVaultInfo?

    private var accent: Color { Color(hex: accentHex) }

    private func tap(_ v: OBVaultInfo) {
        Haptics.light()
        if !v.encrypted {
            Task { _ = await mgr.open(v.id, password: nil) }
            return
        }
        if mgr.hasBiometric(v.id) {
            mgr.openWithBiometric(v.id) { ok in
                if !ok { sheet = .unlock(v.id) }
            }
        } else {
            sheet = .unlock(v.id)
        }
    }

    var body: some View {
        NavigationView {
            List {
                ForEach(mgr.vaults) { v in
                    Button { tap(v) } label: {
                        HStack(spacing: 12) {
                            Image(systemName: v.encrypted ? "lock.fill" : "lock.open")
                                .foregroundColor(v.encrypted ? accent : .gray)
                                .frame(width: 26)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(v.name).font(.headline)
                                Text(v.encrypted ? (mgr.hasBiometric(v.id) ? "Şifreli · Face ID açık" : "Şifreli") : "Şifresiz")
                                    .font(.caption).foregroundColor(.gray)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").font(.caption).foregroundColor(.gray)
                        }
                        .contentShape(Rectangle())
                        .padding(.vertical, 4)
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button { sheet = .rename(v.id) } label: { Label("Yeniden adlandır", systemImage: "pencil") }
                        if v.encrypted {
                            Button { sheet = .password(v.id) } label: { Label("Parolayı değiştir", systemImage: "key") }
                            if mgr.hasBiometric(v.id) {
                                Button { mgr.disableBiometric(v.id); Haptics.success() } label: { Label("Face ID'yi kapat", systemImage: "faceid") }
                            }
                        }
                        Button(role: .destructive) { deleting = v } label: { Label("Sil", systemImage: "trash") }
                    }
                    .swipeActions(edge: .trailing) {
                        Button(role: .destructive) { deleting = v } label: { Label("Sil", systemImage: "trash") }
                        Button { sheet = .rename(v.id) } label: { Label("Ad", systemImage: "pencil") }.tint(.orange)
                    }
                }
                Section(footer: Text("Şifreli kasada not adları ve içerikler şifrelenir. Parolayı unutursan kurtarılamaz.")) { EmptyView() }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("Kasalar")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { sheet = .create } label: { Image(systemName: "plus") }
                }
            }
        }
        .navigationViewStyle(.stack)
        .sheet(item: $sheet) { s in
            switch s {
            case .create: OBCreateSheet(mgr: mgr)
            case .unlock(let id): OBUnlockSheet(mgr: mgr, id: id)
            case .rename(let id): OBRenameSheet(mgr: mgr, id: id)
            case .password(let id): OBPasswordSheet(mgr: mgr, id: id)
            }
        }
        .alert("Kasa silinsin mi?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } })) {
            Button("Sil", role: .destructive) {
                if let d = deleting { mgr.delete(d.id); Haptics.success() }
                deleting = nil
            }
            Button("Vazgeç", role: .cancel) { deleting = nil }
        } message: { Text("\(deleting?.name ?? "") ve içindeki tüm notlar kalıcı silinir.") }
    }
}

// MARK: - Kasa oluştur
struct OBCreateSheet: View {
    @ObservedObject var mgr: OBVaultManager
    @Environment(\.presentationMode) private var pm
    @State private var name = ""
    @State private var encrypt = true
    @State private var pw = ""
    @State private var pw2 = ""
    @State private var busy = false
    @State private var localError = ""

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("Kasa")) {
                    TextField("Kasa adı", text: $name)
                    Toggle("Parolayla şifrele", isOn: $encrypt)
                }
                if encrypt {
                    Section(header: Text("Parola"), footer: Text("En az 6 karakter. Unutulursa kurtarılamaz.")) {
                        SecureField("Parola", text: $pw)
                        SecureField("Parola (tekrar)", text: $pw2)
                    }
                }
                let err = localError.isEmpty ? (mgr.message ?? "") : localError
                if !err.isEmpty { Section { Text(err).foregroundColor(.red).font(.footnote) } }
                Section {
                    Button { go() } label: {
                        HStack { Text("Oluştur"); if busy { Spacer(); ProgressView() } }
                    }.disabled(busy || name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .navigationTitle("Yeni kasa")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .navigationBarLeading) { Button("Vazgeç") { pm.wrappedValue.dismiss() } } }
            .onAppear { mgr.message = nil }
        }
    }
    private func go() {
        localError = ""; mgr.message = nil
        if encrypt && pw != pw2 { localError = "Parolalar aynı değil."; return }
        busy = true
        Task {
            let ok = await mgr.createVault(name: name, password: encrypt ? pw : nil)
            busy = false
            if ok { Haptics.success(); pm.wrappedValue.dismiss() }
        }
    }
}

// MARK: - Parola ekranı
struct OBUnlockSheet: View {
    @ObservedObject var mgr: OBVaultManager
    let id: UUID
    @Environment(\.presentationMode) private var pm
    @State private var pw = ""
    @State private var enableBio = false
    @State private var busy = false

    private var hasBio: Bool { mgr.hasBiometric(id) }

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text(mgr.info(id)?.name ?? "Kasa")) {
                    SecureField("Parola", text: $pw).submitLabel(.go).onSubmit { go() }
                    if !hasBio { Toggle("Face ID ile de aç", isOn: $enableBio) }
                }
                if let m = mgr.message, !m.isEmpty {
                    Section { Text(m).foregroundColor(.red).font(.footnote) }
                }
                Section {
                    Button { go() } label: {
                        HStack { Text("Aç"); if busy { Spacer(); ProgressView() } }
                    }.disabled(busy || pw.isEmpty)
                    if hasBio {
                        Button {
                            mgr.openWithBiometric(id) { ok in if ok { pm.wrappedValue.dismiss() } }
                        } label: { Label("Face ID ile aç", systemImage: "faceid") }
                    }
                }
            }
            .navigationTitle("Kasayı aç")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .navigationBarLeading) { Button("Vazgeç") { pm.wrappedValue.dismiss() } } }
            .onAppear { mgr.message = nil }
        }
    }
    private func go() {
        if pw.isEmpty || busy { return }
        busy = true; mgr.message = nil
        Task {
            let ok = await mgr.open(id, password: pw)
            if ok && enableBio { _ = await mgr.enableBiometric(id, password: pw) }
            busy = false
            if ok { Haptics.success(); pm.wrappedValue.dismiss() } else { Haptics.error() }
        }
    }
}

// MARK: - Yeniden adlandır
struct OBRenameSheet: View {
    @ObservedObject var mgr: OBVaultManager
    let id: UUID
    @Environment(\.presentationMode) private var pm
    @State private var name = ""

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("Kasa adı")) { TextField("Ad", text: $name) }
                Section {
                    Button("Kaydet") {
                        mgr.rename(id, to: name); Haptics.success(); pm.wrappedValue.dismiss()
                    }.disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .navigationTitle("Yeniden adlandır")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .navigationBarLeading) { Button("Vazgeç") { pm.wrappedValue.dismiss() } } }
            .onAppear { name = mgr.info(id)?.name ?? "" }
        }
    }
}

// MARK: - Parola değiştir
struct OBPasswordSheet: View {
    @ObservedObject var mgr: OBVaultManager
    let id: UUID
    @Environment(\.presentationMode) private var pm
    @State private var old = ""
    @State private var new1 = ""
    @State private var new2 = ""
    @State private var busy = false
    @State private var localError = ""

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("Eski parola")) { SecureField("Eski parola", text: $old) }
                Section(header: Text("Yeni parola"), footer: Text("Tüm notlar yeni anahtarla yeniden şifrelenir. Face ID bu kasa için kapanır, tekrar açman gerekir.")) {
                    SecureField("Yeni parola", text: $new1)
                    SecureField("Yeni parola (tekrar)", text: $new2)
                }
                let err = localError.isEmpty ? (mgr.message ?? "") : localError
                if !err.isEmpty { Section { Text(err).foregroundColor(.red).font(.footnote) } }
                Section {
                    Button { go() } label: {
                        HStack { Text("Parolayı değiştir"); if busy { Spacer(); ProgressView() } }
                    }.disabled(busy || old.isEmpty || new1.isEmpty)
                }
            }
            .navigationTitle("Parola değiştir")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .navigationBarLeading) { Button("Vazgeç") { pm.wrappedValue.dismiss() } } }
            .onAppear { mgr.message = nil }
        }
    }
    private func go() {
        localError = ""; mgr.message = nil
        if new1 != new2 { localError = "Yeni parolalar aynı değil."; return }
        busy = true
        Task {
            let ok = await mgr.changePassword(id, old: old, new: new1)
            busy = false
            if ok { Haptics.success(); pm.wrappedValue.dismiss() } else { Haptics.error() }
        }
    }
}
