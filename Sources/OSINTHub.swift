import SwiftUI

struct OSINTTool: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let icon: String
}

private let osintTools: [OSINTTool] = [
    OSINTTool(id: "github", title: "GitHub", subtitle: "Kullanıcı adı taraması", icon: "person.crop.circle"),
    OSINTTool(id: "youtube", title: "YouTube", subtitle: "Kanal ve video analizi", icon: "play.rectangle"),
    OSINTTool(id: "roblox", title: "Roblox", subtitle: "Oyuncu profili ve envanter", icon: "gamecontroller"),
    OSINTTool(id: "leswes", title: "LeswesScan", subtitle: "Çok siteli kullanıcı adı taraması", icon: "magnifyingglass"),
    OSINTTool(id: "tiktok", title: "TikTok", subtitle: "Kullanıcı adı ve ID sorgusu", icon: "music.note")
]

struct OSINTHubView: View {
    @State private var current: String? = nil

    private let bg = Color(red: 0.05, green: 0.06, blue: 0.09)
    private let card = Color(red: 0.09, green: 0.10, blue: 0.14)
    private let accent = Color.red

    var body: some View {
        ZStack {
            bg.ignoresSafeArea()
            if let current {
                VStack(spacing: 0) {
                    HStack {
                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) { self.current = nil }
                        } label: {
                            Label("Geri", systemImage: "chevron.left")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(accent)
                        }
                        Spacer()
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    toolView(current)
                }
            } else {
                hub
            }
        }
        .preferredColorScheme(.dark)
    }

    private var hub: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("OSINT").font(.largeTitle.bold())
                Text("Bir sorgu türü seç")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    ForEach(osintTools) { t in
                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) { current = t.id }
                        } label: {
                            VStack(alignment: .leading, spacing: 10) {
                                Image(systemName: t.icon)
                                    .font(.title2)
                                    .foregroundStyle(accent)
                                Text(t.title)
                                    .font(.headline)
                                    .foregroundStyle(.white)
                                Text(t.subtitle)
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .multilineTextAlignment(.leading)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(16)
                            .background(card, in: RoundedRectangle(cornerRadius: 16))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(16)
        }
    }

    @ViewBuilder
    private func toolView(_ id: String) -> some View {
        switch id {
        case "github": DarkGitHubProView()
        case "youtube": DarkYouTubeProView()
        case "roblox": DarkRobloxProView()
        case "leswes": DarkLeswesProView()
        case "tiktok": TTView()
        default: EmptyView()
        }
    }
}
