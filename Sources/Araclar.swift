import SwiftUI

// Ortak kart / satır bileşenleri (uygulamanın mevcut stiline uygun)
struct ATCard<Content: View>: View {
    let title: String
    let accent: Color
    let content: Content
    init(title: String, accent: Color, @ViewBuilder content: () -> Content) {
        self.title = title; self.accent = accent; self.content = content()
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.subheadline.bold()).foregroundColor(accent)
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12).background(Color.gray.opacity(0.15)).cornerRadius(12)
    }
}

struct ATRow: View {
    let key: String
    let value: String
    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            if !key.isEmpty { Text(key).font(.caption2).foregroundColor(.gray) }
            Text(value).font(.system(.footnote, design: .monospaced))
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contextMenu {
            Button { UIPasteboard.general.string = value; Haptics.light() } label: {
                Label("Kopyala", systemImage: "doc.on.doc")
            }
        }
        .onTapGesture { UIPasteboard.general.string = value; Haptics.light() }
    }
}

// "Araçlar" sekmesi: Hash / Wi-Fi / Karekod / Brute / Video / Ağ
struct ATAraclarView: View {
    var active: Bool
    @AppStorage("accentHex") private var accentHex = Theme.defaultHex
    @State private var sel = 0

    var body: some View {
        let accent = Color(hex: accentHex)
        VStack(spacing: 10) {
            Text("Araçlar").font(.headline).foregroundColor(accent)
            Picker("", selection: $sel) {
                Text("Hash").tag(0)
                Text("Wi-Fi").tag(1)
                Text("Karekod").tag(2)
                Text("Brute").tag(3)
                Text("Video").tag(4)
                Text("Ağ").tag(5)
            }.pickerStyle(.segmented)
            Group {
                switch sel {
                case 0: HXHashView()
                case 1: WFWifiView()
                case 2: KQQRView(active: active)
                case 3: BruteView()
                case 5: DLView()
                default: VIVideoView()
                }
            }
        }
        .padding(10)
    }
}
