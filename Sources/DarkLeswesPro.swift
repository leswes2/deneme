import SwiftUI
import UIKit

// MARK: - Tema

private struct LSPTheme {
    static let bg = Color(red: 0.04, green: 0.05, blue: 0.08)
    static let card = Color(red: 0.09, green: 0.10, blue: 0.14)
    static let line = Color(red: 0.17, green: 0.19, blue: 0.25)
    static let accent = Color(red: 0.30, green: 0.85, blue: 0.55)
    static let found = Color(red: 0.30, green: 0.85, blue: 0.55)
    static let missing = Color(red: 0.55, green: 0.58, blue: 0.65)
    static let unsure = Color(red: 1.00, green: 0.70, blue: 0.25)
    static let danger = Color(red: 1.00, green: 0.40, blue: 0.40)
    static let sub = Color(red: 0.60, green: 0.63, blue: 0.70)
}

// MARK: - Durum filtresi

private enum LSPStateFilter: String, CaseIterable {
    case all = "Hepsi"
    case found = "Bulundu"
    case notFound = "Yok"
    case unknown = "Belirsiz"

    func matches(_ s: LWSState) -> Bool {
        switch self {
        case .all: return true
        case .found: return s == .found
        case .notFound: return s == .notFound
        case .unknown: return s == .unknown
        }
    }
}

// MARK: - Tarama yöneticisi

private final class LSPModel: ObservableObject {
    @Published var results: [LWSResult] = []
    @Published var scanning = false
    @Published var finished = false
    @Published var errorText = ""
    private var task: Task<Void, Never>? = nil

    func start(_ name: String) {
        if scanning { return }
        results = []
        errorText = ""
        finished = false
        scanning = true
        task = Task { @MainActor in
            do {
                let engine = LeswesScan()
                let all = try await engine.run(username: name, onResult: { r in
                    self.results.append(r)
                })
                self.results = all
                self.finished = true
            } catch {
                self.errorText = error.localizedDescription
            }
            self.scanning = false
        }
    }

    func stop() {
        task?.cancel()
    }
}

// MARK: - Detay kartı

private struct LSPDetailView: View {
    let result: LWSResult
    @State private var note = ""
    @Environment(\.presentationMode) private var presentationMode
    @Environment(\.openURL) private var openURL

    var body: some View {
        NavigationView {
            ZStack {
                LSPTheme.bg.ignoresSafeArea()
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 8) {
                            Text("BULUNDU")
                                .font(.system(size: 10, weight: .bold))
                                .foregroundColor(Color.black)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(LSPTheme.found)
                                .cornerRadius(6)
                            Text(result.category)
                                .font(.system(size: 12))
                                .foregroundColor(LSPTheme.accent)
                            Spacer()
                        }

                        ForEach(Array(result.details.enumerated()), id: \.offset) { item in
                            fieldBox(item.element.0, item.element.1)
                        }

                        Text("Bir alana basılı tutarak kopyalayabilirsin.")
                            .font(.system(size: 11))
                            .foregroundColor(LSPTheme.sub)

                        if !note.isEmpty {
                            Text(note)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(LSPTheme.accent)
                        }

                        Button(action: { copyAll() }) {
                            Text("Hepsini kopyala")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundColor(Color.black)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 13)
                                .background(LSPTheme.accent)
                                .cornerRadius(12)
                        }

                        Button(action: { openProfile() }) {
                            Text("Profili aç")
                                .font(.system(size: 15, weight: .bold))
                                .foregroundColor(Color.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 13)
                                .background(LSPTheme.card)
                                .cornerRadius(12)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12)
                                        .stroke(LSPTheme.line, lineWidth: 1)
                                )
                        }
                    }
                    .padding(16)
                }
            }
            .navigationBarTitle(result.name, displayMode: .inline)
            .navigationBarItems(trailing: Button(action: {
                presentationMode.wrappedValue.dismiss()
            }) {
                Text("Kapat")
                    .foregroundColor(LSPTheme.accent)
            })
        }
        .navigationViewStyle(.stack)
    }

    private func fieldBox(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(LSPTheme.sub)
            Text(value)
                .font(.system(size: 15))
                .foregroundColor(Color.white)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LSPTheme.card)
        .cornerRadius(12)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(LSPTheme.line, lineWidth: 1)
        )
        .contextMenu {
            Button(action: { copy(value, title + " kopyalandı") }) {
                Text("Kopyala")
            }
        }
    }

    private func copy(_ text: String, _ message: String) {
        UIPasteboard.general.string = text
        note = message
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            note = ""
        }
    }

    private func copyAll() {
        var lines: [String] = []
        lines.append(result.name)
        lines.append("Link: " + result.link)
        for d in result.details {
            lines.append(d.0 + ": " + d.1)
        }
        copy(lines.joined(separator: "\n"), "Hepsi kopyalandı")
    }

    private func openProfile() {
        if let u = URL(string: result.link) {
            openURL(u)
        }
    }
}

// MARK: - Ana ekran

struct DarkLeswesProView: View {
    @StateObject private var model = LSPModel()
    @State private var username = ""
    @State private var category = "Hepsi"
    @State private var stateFilter: LSPStateFilter = .all
    @State private var gridMode = true
    @State private var copiedNote = ""
    @State private var selected: LWSResult? = nil
    @Environment(\.openURL) private var openURL

    var body: some View {
        ZStack {
            LSPTheme.bg.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    header
                    searchBox
                    if !model.errorText.isEmpty {
                        errorBox
                    }
                    if model.scanning || !model.results.isEmpty {
                        summaryCard
                        categoryRow
                        stateRow
                        resultsView(visible)
                    }
                    Text("Sonuçlar tahmindir. \"Belirsiz\" = site engelledi veya emin olunamadı. Tespit kuralları WhatsMyName projesinden uyarlanmıştır.")
                        .font(.system(size: 11))
                        .foregroundColor(LSPTheme.sub)
                        .padding(.top, 6)
                }
                .padding(16)
            }
        }
        .sheet(item: $selected) { r in
            LSPDetailView(result: r)
        }
    }

    // MARK: Hesaplananlar

    private func rank(_ s: LWSState) -> Int {
        switch s {
        case .found: return 0
        case .unknown: return 1
        case .notFound: return 2
        }
    }

    private var visible: [LWSResult] {
        var list: [LWSResult] = []
        for r in model.results {
            if category != "Hepsi" && r.category != category { continue }
            if !stateFilter.matches(r.state) { continue }
            list.append(r)
        }
        list.sort { a, b in
            let ra = rank(a.state)
            let rb = rank(b.state)
            if ra != rb { return ra < rb }
            return a.name < b.name
        }
        return list
    }

    private func count(_ s: LWSState) -> Int {
        var n = 0
        for r in model.results {
            if r.state == s { n += 1 }
        }
        return n
    }

    private func countIn(_ cat: String) -> Int {
        if cat == "Hepsi" { return model.results.count }
        var n = 0
        for r in model.results {
            if r.category == cat { n += 1 }
        }
        return n
    }

    // MARK: Parçalar

    private var header: some View {
        HStack(spacing: 12) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 20, weight: .bold))
                .foregroundColor(Color.black)
                .frame(width: 42, height: 42)
                .background(LSPTheme.accent)
                .cornerRadius(12)
            VStack(alignment: .leading, spacing: 2) {
                Text(lwsBrand)
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(Color.white)
                Text("\(lwsSites.count) sitede kullanıcı adı taraması · " + lwsMaker)
                    .font(.system(size: 12))
                    .foregroundColor(LSPTheme.sub)
            }
            Spacer()
        }
    }

    private var searchBox: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                Text("@")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundColor(LSPTheme.accent)
                ZStack(alignment: .leading) {
                    if username.isEmpty {
                        Text("Kullanıcı adı (örn: leswes2)")
                            .font(.system(size: 16))
                            .foregroundColor(LSPTheme.sub)
                    }
                    TextField("", text: $username, onCommit: {
                        startScan()
                    })
                    .font(.system(size: 16))
                    .foregroundColor(Color.white)
                    .autocapitalization(.none)
                    .disableAutocorrection(true)
                }
            }
            .padding(14)
            .background(LSPTheme.card)
            .cornerRadius(12)
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(LSPTheme.line, lineWidth: 1)
            )

            if model.scanning {
                Button(action: { model.stop() }) {
                    Text("Taramayı durdur")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(Color.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background(LSPTheme.danger)
                        .cornerRadius(12)
                }
            } else {
                Button(action: { startScan() }) {
                    Text("Tara")
                        .font(.system(size: 15, weight: .bold))
                        .foregroundColor(Color.black)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background(LSPTheme.accent)
                        .cornerRadius(12)
                }
            }
        }
    }

    private var errorBox: some View {
        Text(model.errorText)
            .font(.system(size: 13))
            .foregroundColor(LSPTheme.danger)
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(LSPTheme.card)
            .cornerRadius(10)
    }

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(model.scanning ? "Taranıyor..." : "Tarama bitti")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(Color.white)
                Spacer()
                Text("\(model.results.count) / \(lwsSites.count)")
                    .font(.system(size: 13))
                    .foregroundColor(LSPTheme.sub)
            }
            ProgressView(value: Double(model.results.count), total: Double(lwsSites.count))
                .progressViewStyle(LinearProgressViewStyle(tint: LSPTheme.accent))
            HStack(spacing: 16) {
                stat("Bulundu", count(.found), LSPTheme.found)
                stat("Yok", count(.notFound), LSPTheme.missing)
                stat("Belirsiz", count(.unknown), LSPTheme.unsure)
                Spacer()
            }
            HStack {
                Button(action: { copyFound() }) {
                    Text("Bulunanları kopyala")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(LSPTheme.accent)
                }
                Spacer()
                if !copiedNote.isEmpty {
                    Text(copiedNote)
                        .font(.system(size: 12))
                        .foregroundColor(LSPTheme.accent)
                }
            }
        }
        .padding(14)
        .background(LSPTheme.card)
        .cornerRadius(14)
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(LSPTheme.line, lineWidth: 1)
        )
    }

    private func stat(_ title: String, _ value: Int, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("\(value)")
                .font(.system(size: 20, weight: .bold))
                .foregroundColor(color)
            Text(title)
                .font(.system(size: 11))
                .foregroundColor(LSPTheme.sub)
        }
    }

    private func chip(_ title: String, _ selected: Bool, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(selected ? Color.black : Color.white)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(selected ? LSPTheme.accent : LSPTheme.card)
                .cornerRadius(14)
        }
    }

    private var categoryRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip("Hepsi (\(countIn("Hepsi")))", category == "Hepsi", { category = "Hepsi" })
                ForEach(lwsCategories, id: \.self) { cat in
                    chip("\(cat) (\(countIn(cat)))", category == cat, { category = cat })
                }
            }
        }
    }

    private var stateRow: some View {
        HStack(spacing: 8) {
            ForEach(LSPStateFilter.allCases, id: \.self) { f in
                chip(f.rawValue, stateFilter == f, { stateFilter = f })
            }
            Spacer()
            Button(action: { gridMode.toggle() }) {
                Image(systemName: gridMode ? "list.bullet" : "square.grid.2x2")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundColor(Color.white)
                    .frame(width: 34, height: 32)
                    .background(LSPTheme.card)
                    .cornerRadius(10)
            }
        }
    }

    @ViewBuilder
    private func resultsView(_ list: [LWSResult]) -> some View {
        if list.isEmpty {
            Text(model.scanning ? "Sonuçlar geliyor..." : "Bu filtrede sonuç yok.")
                .font(.system(size: 13))
                .foregroundColor(LSPTheme.sub)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 24)
        } else if gridMode {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                ForEach(list) { r in
                    cardView(r)
                }
            }
        } else {
            VStack(spacing: 8) {
                ForEach(list) { r in
                    rowView(r)
                }
            }
        }
    }

    // MARK: Kutu ve satır

    private func stateColor(_ s: LWSState) -> Color {
        switch s {
        case .found: return LSPTheme.found
        case .notFound: return LSPTheme.missing
        case .unknown: return LSPTheme.unsure
        }
    }

    private func stateText(_ s: LWSState) -> String {
        switch s {
        case .found: return "BULUNDU"
        case .notFound: return "YOK"
        case .unknown: return "BELİRSİZ"
        }
    }

    private func badge(_ s: LWSState) -> some View {
        Text(stateText(s))
            .font(.system(size: 10, weight: .bold))
            .foregroundColor(Color.black)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(stateColor(s))
            .cornerRadius(6)
    }

    private func dataTag() -> some View {
        HStack(spacing: 3) {
            Image(systemName: "person.text.rectangle")
                .font(.system(size: 10, weight: .bold))
            Text("VERİ")
                .font(.system(size: 10, weight: .bold))
        }
        .foregroundColor(Color.white)
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(Color(red: 0.25, green: 0.45, blue: 0.95))
        .cornerRadius(6)
    }

    private func cardView(_ r: LWSResult) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                badge(r.state)
                if r.hasDetails {
                    dataTag()
                }
                Spacer()
            }
            Text(r.name)
                .font(.system(size: 15, weight: .bold))
                .foregroundColor(Color.white)
                .lineLimit(2)
            Text(r.category)
                .font(.system(size: 11))
                .foregroundColor(LSPTheme.accent)
            Text(r.note)
                .font(.system(size: 11))
                .foregroundColor(LSPTheme.sub)
                .lineLimit(3)
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity, minHeight: 120, alignment: .topLeading)
        .background(LSPTheme.card)
        .cornerRadius(12)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(stateColor(r.state).opacity(0.5), lineWidth: 1)
        )
        .onTapGesture { tapped(r) }
        .contextMenu { menu(r) }
    }

    private func rowView(_ r: LWSResult) -> some View {
        HStack(spacing: 10) {
            Circle()
                .fill(stateColor(r.state))
                .frame(width: 10, height: 10)
            VStack(alignment: .leading, spacing: 3) {
                Text(r.name)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(Color.white)
                Text(r.category + " · " + r.note)
                    .font(.system(size: 11))
                    .foregroundColor(LSPTheme.sub)
                    .lineLimit(2)
            }
            Spacer()
            if r.hasDetails {
                dataTag()
            }
            badge(r.state)
        }
        .padding(12)
        .background(LSPTheme.card)
        .cornerRadius(12)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(LSPTheme.line, lineWidth: 1)
        )
        .onTapGesture { tapped(r) }
        .contextMenu { menu(r) }
    }

    private func menu(_ r: LWSResult) -> some View {
        Group {
            Button(action: { copyText(r.link, "Link kopyalandı") }) {
                Text("Linki kopyala")
            }
            Button(action: { copyText(r.name + ": " + r.note, "Not kopyalandı") }) {
                Text("Notu kopyala")
            }
            Button(action: { openLink(r.link) }) {
                Text("Profili aç")
            }
        }
    }

    // MARK: Eylemler

    private func tapped(_ r: LWSResult) {
        if r.state == .found && r.hasDetails {
            selected = r
        } else {
            openLink(r.link)
        }
    }

    private func startScan() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        category = "Hepsi"
        stateFilter = .all
        copiedNote = ""
        model.start(username)
    }

    private func openLink(_ s: String) {
        if let u = URL(string: s) {
            openURL(u)
        }
    }

    private func copyText(_ text: String, _ note: String) {
        UIPasteboard.general.string = text
        copiedNote = note
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) {
            copiedNote = ""
        }
    }

    private func copyFound() {
        var lines: [String] = []
        for r in model.results where r.state == .found {
            var line = r.name + ": " + r.link
            if !r.uid.isEmpty {
                line += " | UID: " + r.uid
            }
            if !r.bio.isEmpty {
                line += " | Bio: " + r.bio
            }
            lines.append(line)
        }
        if lines.isEmpty {
            copyText("", "Bulunan profil yok")
            return
        }
        copyText(lines.joined(separator: "\n"), "\(lines.count) profil kopyalandı")
    }
}
