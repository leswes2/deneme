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

// "Araçlar" sekmesi: Saldırı / OSINT platformları
struct ATAraclarView: View {
    var active: Bool
    @AppStorage("accentHex") private var accentHex = Theme.defaultHex

    @State private var platform = 0            // 0 = Saldırı, 1 = OSINT
    @State private var saldiriSel = 0
    @State private var osintSel = 0
    @Namespace private var platformAnimasyonu

    private let saldiriSekmeler: [(ad: String, ikon: String)] = [
        ("Kırıcı", "hammer"),
        ("Brute", "bolt.shield"),
        ("XSS", "exclamationmark.triangle"),
        ("SQLi", "cylinder.split.1x2")
    ]

    private let osintSekmeler: [(ad: String, ikon: String)] = [
        ("Karekod", "qrcode"),
        ("Hash", "number"),
        ("Video", "video"),
        ("E-posta", "envelope"),
        ("Wi-Fi", "wifi")
    ]

    // MARK: - Platform seçici (Saldırı / OSINT)

    private func platformSecici(_ accent: Color) -> some View {
        HStack(spacing: 6) {
            platformButon(0, ad: "Saldırı", ikon: "flame", accent: accent)
            platformButon(1, ad: "OSINT", ikon: "magnifyingglass", accent: accent)
        }
        .padding(4)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.gray.opacity(0.12))
        )
    }

    private func platformButon(_ idx: Int, ad: String, ikon: String, accent: Color) -> some View {
        let secili = platform == idx
        return Button {
            if platform != idx {
                Haptics.light()
                withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
                    platform = idx
                }
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: ikon).font(.caption.weight(.semibold))
                Text(ad).font(.subheadline.weight(.semibold))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 9)
            .background {
                if secili {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(
                            LinearGradient(colors: [accent.opacity(0.9), accent.opacity(0.55)],
                                           startPoint: .topLeading, endPoint: .bottomTrailing)
                        )
                        .matchedGeometryEffect(id: "platformSecim", in: platformAnimasyonu)
                        .shadow(color: accent.opacity(0.35), radius: 6, x: 0, y: 3)
                }
            }
            .foregroundColor(secili ? .white : .primary)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Alt sekme satırı

    private func sekmeSatiri(_ sekmeler: [(ad: String, ikon: String)],
                             secili: Int,
                             namespaceID: String,
                             onSelect: @escaping (Int) -> Void,
                             accent: Color) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(0..<sekmeler.count, id: \.self) { i in
                    let sec = secili == i
                    Button {
                        if !sec {
                            Haptics.light()
                            withAnimation(.spring(response: 0.32, dampingFraction: 0.8)) {
                                onSelect(i)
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
                            if sec {
                                Capsule()
                                    .fill(
                                        LinearGradient(colors: [accent.opacity(0.9), accent.opacity(0.55)],
                                                       startPoint: .topLeading, endPoint: .bottomTrailing)
                                    )
                                    .shadow(color: accent.opacity(0.35), radius: 6, x: 0, y: 3)
                            } else {
                                Capsule().fill(Color.gray.opacity(0.13))
                            }
                        }
                        .foregroundColor(sec ? .white : .primary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 2)
            .padding(.vertical, 2)
        }
        .id(namespaceID)
    }

    // MARK: - Body

    var body: some View {
        let accent = Color(hex: accentHex)
        VStack(spacing: 10) {
            Text("Araçlar")
                .font(.headline)
                .foregroundColor(accent)
                .frame(maxWidth: .infinity, alignment: .leading)

            platformSecici(accent)

            if platform == 0 {
                sekmeSatiri(saldiriSekmeler,
                            secili: saldiriSel,
                            namespaceID: "saldiriSekme",
                            onSelect: { saldiriSel = $0 },
                            accent: accent)

                Group {
                    switch saldiriSel {
                    case 0: HXCrackView()
                    case 1: BruteView()
                    case 2: XSSScannerView()
                    default: DarkSQLiView()
                    }
                }
                .transition(.opacity.combined(with: .scale(scale: 0.98)))
                .animation(.easeInOut(duration: 0.18), value: saldiriSel)
            } else {
                sekmeSatiri(osintSekmeler,
                            secili: osintSel,
                            namespaceID: "osintSekme",
                            onSelect: { osintSel = $0 },
                            accent: accent)

                Group {
                    switch osintSel {
                    case 0: KQQRView(active: active)
                    case 1: HXHashView()
                    case 2: VIVideoView()
                    case 3: EpostaView()
                    default: WFWifiView()
                    }
                }
                .transition(.opacity.combined(with: .scale(scale: 0.98)))
                .animation(.easeInOut(duration: 0.18), value: osintSel)
            }
        }
        .padding(10)
    }
}
