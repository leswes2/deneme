import SwiftUI
import UIKit

private struct DGCategory: Identifiable {
    let id: String
    let name: String
    let icon: String
}

private let dgCategories: [DGCategory] = [
    DGCategory(id: "1", name: "Profil", icon: "person.text.rectangle"),
    DGCategory(id: "2", name: "İletişim", icon: "envelope"),
    DGCategory(id: "3", name: "Sosyal", icon: "person.2"),
    DGCategory(id: "4", name: "Depo", icon: "chevron.left.forwardslash.chevron.right"),
    DGCategory(id: "5", name: "Zaman", icon: "clock"),
    DGCategory(id: "6", name: "Güvenlik", icon: "key")
]

struct DarkGitHubProView: View {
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
                        if let errorText { errorBox(errorText) }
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
            .navigationTitle("GitHub OSINT")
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
                Image(systemName: "at").foregroundStyle(accent)
                TextField("GitHub kullanıcı adı", text: $username)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .focused($focused)
                    .submitLabel(.search)
                    .onSubmit { start() }
            }
            .padding(12)
            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 12))

            Button { start() } label: {
                HStack(spacing: 8) {
                    if loading {
                        ProgressView().tint(.white)
                    } else {
                        Image(systemName: "scope")
                    }
                    Text(loading ? "Taranıyor…" : "Taramayı Başlat")
                        .fontWeight(.semibold)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .foregroundStyle(.white)
                .background(accent.opacity(loading ? 0.4 : 0.9), in: RoundedRectangle(cornerRadius: 12))
            }
            .disabled(loading)
        }
        .padding(14)
        .background(card, in: RoundedRectangle(cornerRadius: 16))
    }

    private func errorBox(_ text: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.red)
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

    private var header: some View {
        let name = value("İsim")
        let shownName = (name == nil || name == "Yok") ? username : (name ?? username)
        return HStack(spacing: 14) {
            AsyncImage(url: URL(string: value("Profil Fotoğrafı URL") ?? "")) { img in
                img.resizable().scaledToFill()
            } placeholder: {
                Color.white.opacity(0.08)
            }
            .frame(width: 60, height: 60)
            .clipShape(Circle())

            VStack(alignment: .leading, spacing: 3) {
                Text(shownName).font(.headline)
                Text("@" + (value("Kullanıcı Adı") ?? username))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                if let bio = value("Biyografi"), bio != "Yok" {
                    Text(bio).font(.caption).foregroundStyle(.secondary).lineLimit(2)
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
                ForEach(dgCategories) { c in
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
                .foregroundStyle(on ? Color.white : Color.gray)
                .background(on ? accent : Color.white.opacity(0.08), in: Capsule())
        }
    }

    private func iconFor(_ s: OSINTSection) -> String {
        let k = s.title.first.map { String($0) } ?? ""
        return dgCategories.first { $0.id == k }?.icon ?? "doc.text"
    }

    private func sectionCard(_ s: OSINTSection) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: iconFor(s)).foregroundStyle(accent)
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
        let dim = row.1 == "Yok" || row.1 == "Bulunamadı"
        if compact {
            HStack(alignment: .top, spacing: 10) {
                Text(row.0).font(.caption).foregroundStyle(.secondary)
                Spacer(minLength: 8)
                Text(row.1)
                    .font(.caption)
                    .multilineTextAlignment(.trailing)
                    .foregroundStyle(dim ? Color.gray : Color.white)
                    .textSelection(.enabled)
            }
            .contextMenu {
                Button("Kopyala") { UIPasteboard.general.string = row.1 }
            }
        } else {
            VStack(alignment: .leading, spacing: 3) {
                Text(row.0).font(.caption).foregroundStyle(accent)
                Text(row.1)
                    .font(.footnote)
                    .foregroundStyle(dim ? Color.gray : Color.white)
                    .textSelection(.enabled)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 10))
            .contextMenu {
                Button("Kopyala") { UIPasteboard.general.string = row.1 }
            }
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
            sections = try await GitHubOSINT().run(username: username)
        } catch {
            errorText = error.localizedDescription
        }
    }
}
