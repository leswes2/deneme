// Sources/Araclar.swift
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

// "Araçlar" sekmesi: Hash / Kırıcı / Wi-Fi / Karekod / Brute / Video / XSS / E-posta
struct ATAraclarView: View {
    var active: Bool
    @AppStorage("accentHex") private var accentHex = Theme.defaultHex
    @State private var sel = 0

    private let sekmeler = ["Hash", "Kırıcı", "Wi-Fi", "Karekod", "Brute", "Video", "XSS", "E-posta"]

    private func sekmeSatiri(_ accent: Color) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(0..<sekmeler.count, id: \.self) { i in
                    Button {
                        if sel != i { Haptics.light(); sel = i }
                    } label: {
                        Text(sekmeler[i])
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(sel == i ? accent.opacity(0.25) : Color.gray.opacity(0.15))
                            .foregroundColor(sel == i ? accent : Color.primary)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 2)
        }
    }

    var body: some View {
        let accent = Color(hex: accentHex)
        VStack(spacing: 10) {
            Text("Araçlar").font(.headline).foregroundColor(accent)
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
                default: EpostaView()
                }
            }
        }
        .padding(10)
    }
}
