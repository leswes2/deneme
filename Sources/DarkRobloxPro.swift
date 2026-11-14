import SwiftUI
import UIKit

private struct RBCategory: Identifiable {
    let id: String
    let name: String
    let icon: String
}

private let rbCategories: [RBCategory] = [
    RBCategory(id: "1", name: "Kimlik", icon: "person.crop.rectangle"),
    RBCategory(id: "2", name: "Canlı", icon: "dot.radiowaves.left.and.right"),
    RBCategory(id: "3", name: "Sosyal", icon: "person.2"),
    RBCategory(id: "4", name: "Envanter", icon: "shippingbox"),
    RBCategory(id: "5", name: "Oyunlar", icon: "gamecontroller"),
    RBCategory(id: "6", name: "Medya", icon: "photo"),
    RBCategory(id: "7", name: "API", icon: "network")
]

struct DarkRobloxProView: View {
    @State private var username = ""
    @State private var loading = false
    @State private var errorText: String?
    @State private var sections: [OSINTSection] = []
    @State private var selected: String = "all"
    @State private var compact = false
    @FocusState private var focused: Bool

    private let bg = Color(red: 0.05, green: 0.06, blue: 0.09)
    private let card = Color(red: 0.09, green: 0.10, blue: 0.14)
    private let accent = Color.red

    var body: some View {
        NavigationView {
            ZStack {
                bg.ignoresSafeArea()
                ScrollView {
                    LazyVStack(spacing: 14) {
                        searchBox
                        if let msg = errorText { errorBox(msg) }
                        if !sections.isEmpty {
                            header
                            chips
                            ForEach(visibleSections) { s in
                                sectionCard(s)
                            }
                        }
                    }
                    .padding(16)
                }
            }
            .navigationTitle("Roblox OSINT")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button { compact.toggle() } label: {
                        Image(systemName: compact ? "rectangle.grid.1x2" : "list.bullet")
                    }
                }
            }
        }
        .navigationViewStyle(.stack)
        .preferredColorScheme(.dark)
    }

    // MARK: Parçalar

    private var visibleSections: [OSINTSection] {
        if selected == "all" { return sections }
        return sections.filter { ($0.title.first.map { String($0) } ?? "") == selected }
    }

    private var searchBox: some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "gamecontroller").foregroundColor(accent)
                TextField("Roblox kullanıcı adı", text: $username)
                    .autocapitalization(.none)
                    .disableAutocorrection(true)
                    .focused($focused)
                    .submitLabel(.search)
                    .onSubmit { start() }
            }
            .padding(12)
            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))

            Button { start() } label: {
                HStack(spacing: 8) {
                    if loading {
                        ProgressView()
                    } else {
                        Image(systemName: "scope")
                    }
                    Text(loading ? "Taranıyor…" : "Taramayı Başlat")
                        .fontWeight(.semibold)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .foregroundColor(.white)
                .background(accent.opacity(loading ? 0.4 : 0.9), in: RoundedRectangle(cornerRadius: 12))
            }
            .disabled(loading)
        }
        .padding(14)
        .background(card, in: RoundedRectangle(cornerRadius: 16))
    }

    private func errorBox(_ text: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundColor(.red)
            Text(text).font(.footnote)
            Spacer()
        }
        .padding(14)
        .background(Color.red.opacity(0.15), in: RoundedRectangle(cornerRadius: 14))
    }

    private func value(_ label: String) -> String? {
        for s in sections {
            for r in s.rows where r.0 == label { return r.1 }
        }
        return nil
    }

    private func isDim(_ t: String) -> Bool {
        let exact = ["Yok", "N/A", "Bilinmiyor", "Gizli / Bilinmiyor", "Bulunamadı", "Hesaplanamadı"]
        if exact.contains(t) { return true }
        return t.hasPrefix("Yok (") || t.hasPrefix("Bilinmiyor (") || t.hasPrefix("Gizli")
    }

    private var header: some View {
        let nameRaw = value("[03] Ekran Adı (Display)") ?? username
        let handle = "@" + (value("[02] Kullanıcı Adı (Roblox)") ?? username)
        let followers = value("[18] Takipçi Sayısı") ?? ""
        let status = value("[11] Canlı Durum") ?? ""
        let bio = value("[42] Profil Biyografisi") ?? ""
        let avatarStr = value("[39] Headshot URL") ?? ""
        return HStack(spacing: 14) {
            AsyncImage(url: URL(string: avatarStr)) { img in
                img.resizable().scaledToFill()
            } placeholder: {
                Color.white.opacity(0.08)
            }
            .frame(width: 60, height: 60)
            .clipShape(Circle())

            VStack(alignment: .leading, spacing: 3) {
                Text(nameRaw).font(.headline)
                Text(handle)
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                if !followers.isEmpty {
                    Text(followers + " takipçi").font(.caption).foregroundColor(accent)
                }
                if !status.isEmpty && !isDim(status) {
                    Text(status).font(.caption).foregroundColor(.secondary)
                }
                if !bio.isEmpty && !isDim(bio) {
                    Text(bio).font(.caption).foregroundColor(.secondary).lineLimit(2)
                }
            }
            Spacer()
        }
        .padding(14)
        .background(card, in: RoundedRectangle(cornerRadius: 16))
    }

    private var chips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip(id: "all", name: "Hepsi", icon: "square.grid.2x2")
                ForEach(rbCategories) { c in
                    chip(id: c.id, name: c.name, icon: c.icon)
                }
            }
        }
    }

    private func chip(id: String, name: String, icon: String) -> some View {
        let on = selected == id
        return Button {
            withAnimation(.easeInOut(duration: 0.2)) { selected = id }
        } label: {
            Label(name, systemImage: icon)
                .font(.footnote.weight(.semibold))
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .foregroundColor(on ? Color.white : Color.gray)
                .background(on ? accent : Color.white.opacity(0.08), in: Capsule())
        }
    }

    private func iconFor(_ s: OSINTSection) -> String {
        let k = s.title.first.map { String($0) } ?? ""
        return rbCategories.first { $0.id == k }?.icon ?? "doc.text"
    }

    private func sectionCard(_ s: OSINTSection) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: iconFor(s)).foregroundColor(accent)
                Text(s.title).font(.footnote.weight(.bold))
                Spacer()
            }
            ForEach(Array(s.rows.enumerated()), id: \.offset) { _, row in
                rowView(row)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(card, in: RoundedRectangle(cornerRadius: 16))
    }

    @ViewBuilder
    private func rowView(_ row: (String, String)) -> some View {
        let dim = isDim(row.1)
        if compact {
            HStack(alignment: .top, spacing: 10) {
                Text(row.0).font(.caption).foregroundColor(.secondary)
                Spacer(minLength: 8)
                Text(row.1)
                    .font(.caption)
                    .multilineTextAlignment(.trailing)
                    .foregroundColor(dim ? Color.gray : Color.white)
            }
            .contextMenu { menuItems(row.1) }
        } else {
            VStack(alignment: .leading, spacing: 3) {
                Text(row.0).font(.caption).foregroundColor(accent)
                Text(row.1)
                    .font(.footnote)
                    .foregroundColor(dim ? Color.gray : Color.white)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 10))
            .contextMenu { menuItems(row.1) }
        }
    }

    @ViewBuilder
    private func menuItems(_ text: String) -> some View {
        Button("Kopyala") { UIPasteboard.general.string = text }
        if text.hasPrefix("http"), let u = URL(string: text) {
            Button("Aç") { UIApplication.shared.open(u) }
        }
    }

    // MARK: Çalıştırma

    private func start() {
        focused = false
        Task { await scan() }
    }

    private func scan() async {
        loading = true
        errorText = nil
        sections = []
        selected = "all"
        defer { loading = false }
        do {
            sections = try await RobloxOSINT().run(username: username)
        } catch {
            errorText = error.localizedDescription
        }
    }
}
