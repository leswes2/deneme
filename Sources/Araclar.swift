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
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.gray.opacity(0.12))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(accent.opacity(0.18), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.06), radius: 6, x: 0, y: 3)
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

// "Araçlar" sekmesi: Hash / Kırıcı / Wi-Fi / Karekod / Brute / Video / XSS / E-posta / SQLi
struct ATAraclarView: View {
    var active: Bool
    @AppStorage("accentHex") private var accentHex = Theme.defaultHex
    @State private var sel = 0
    @Namespace private var sekmeAnimasyonu

    private let sekmeler: [(ad: String, ikon: String)] = [
        ("Hash", "number"),
        ("Kırıcı", "hammer"),
        ("Wi-Fi", "wifi"),
        ("Karekod", "qrcode"),
        ("Brute", "bolt.shield"),
        ("Video", "video"),
        ("XSS", "exclamationmark.triangle"),
        ("E-posta", "envelope"),
        ("SQLi", "cylinder.split.1x2")
    ]

    private func sekmeSatiri(_ accent: Color) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(0..<sekmeler.count, id: \.self) { i in
                    let secili = sel == i
                    Button {
                        if sel != i {
                            Haptics.light()
                            withAnimation(.spring(response: 0.32, dampingFraction: 0.8)) {
                                sel = i
                            }
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: sekmeler[i].ikon)
                                .font(.caption.weight(.semibold))
                            Text(sekmeler[i].ad)
                                .font(.subheadline.weight(.semibold))
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background {
                            if secili {
                                Capsule()
                                    .fill(
                                        LinearGradient(colors: [accent.opacity(0.9), accent.opacity(0.55)],
                                                       startPoint: .topLeading, endPoint: .bottomTrailing)
                                    )
                                    .matchedGeometryEffect(id: "secimArkaPlan", in: sekmeAnimasyonu)
                                    .shadow(color: accent.opacity(0.35), radius: 6, x: 0, y: 3)
                            } else {
                                Capsule().fill(Color.gray.opacity(0.13))
                            }
                        }
                        .foregroundColor(secili ? .white : .primary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 2)
            .padding(.vertical, 2)
        }
    }

    var body: some View {
        let accent = Color(hex: accentHex)
        VStack(spacing: 10) {
            Text("Araçlar")
                .font(.headline)
                .foregroundColor(accent)
                .frame(maxWidth: .infinity, alignment: .leading)

            sekmeSatiri(accent)

            Group {
                switch sel {
                case 0: HXHashView()
                case 1: HXCrackView()
                case 2: WFWifiView()
                case 3: KQQRView(active: active)
                case 4: BruteView()
                case 5: VIVideoView()
                case 6: XSSScannerView()
                case 7: EpostaView()
                default: DarkSQLiView()
                }
            }
            .transition(.opacity.combined(with: .scale(scale: 0.98)))
            .animation(.easeInOut(duration: 0.18), value: sel)
        }
        .padding(10)
    }
}
