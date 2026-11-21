import SwiftUI

// MARK: - Tema (Ayarlar'daki renklere bağlı)

struct ProxXTema: Equatable {
    var vurguHex: String
    var vurgu2Hex: String?
    var parlama: Bool
    var parlamaSeviye: Double
    var koyu: Bool

    static let varsayilan = ProxXTema(vurguHex: Theme.defaultHex, vurgu2Hex: nil,
                                      parlama: false, parlamaSeviye: 8, koyu: true)

    // Ana renkler
    var vurgu: Color { Color(hex: vurguHex) }
    var vurgu2: Color { Color(hex: vurgu2Hex ?? vurguHex) }
    var gradyan: LinearGradient { Theme.gradient(vurguHex, vurgu2Hex) }

    // Yazı/çizgi olarak kullanılan vurgu: koyu zeminde çok koyu, açık zeminde çok parlak renkleri okunur yapar
    var vurguYazi: Color { ProxXTema.okunur(vurguHex, koyu: koyu) }
    var vurgu2Yazi: Color { ProxXTema.okunur(vurgu2Hex ?? vurguHex, koyu: koyu) }

    // Dolu zemin (buton, rozet) üstündeki yazı rengi
    var dolguYazisi: Color {
        let p1 = ProxXTema.parlaklik(vurguHex)
        let p2 = ProxXTema.parlaklik(vurgu2Hex ?? vurguHex)
        return (p1 + p2) / 2 > 0.5 ? Color.black : Color.white
    }

    // Zemin ve yüzeyler
    var zemin: Color { koyu ? Color(hex: "0A0B0B") : Color(hex: "F1F2F2") }
    var panel: Color { koyu ? Color(hex: "131515") : Color.white }
    var cizgi: Color { koyu ? Color(hex: "262A2A") : Color(hex: "D3D6D6") }
    var yazi: Color { koyu ? Color(white: 0.93) : Color(white: 0.10) }
    var soluk: Color { koyu ? Color(white: 0.55) : Color(white: 0.42) }
    var uyari: Color { koyu ? Color(hex: "FF8C33") : Color(hex: "C45A00") }
    var hata: Color { koyu ? Color(hex: "FF4D4D") : Color(hex: "C62828") }
    var orta: Color { koyu ? Color(hex: "FFD140") : Color(hex: "A87A00") }

    func gecikme(_ ms: Int) -> Color {
        if ms < 700 { return vurguYazi }
        if ms < 2000 { return orta }
        return uyari
    }

    // MARK: Renk yardımcıları

    static func rgb(_ hex: String) -> (Double, Double, Double) {
        var v: UInt64 = 0
        Scanner(string: hex.replacingOccurrences(of: "#", with: "")).scanHexInt64(&v)
        return (Double((v >> 16) & 0xFF) / 255, Double((v >> 8) & 0xFF) / 255, Double(v & 0xFF) / 255)
    }

    static func parlaklik(_ hex: String) -> Double {
        let c = rgb(hex)
        return 0.2126 * c.0 + 0.7152 * c.1 + 0.0722 * c.2
    }

    static func karisim(_ hex: String, hedef: Double, oran: Double) -> Color {
        let c = rgb(hex)
        let r = c.0 * (1 - oran) + hedef * oran
        let g = c.1 * (1 - oran) + hedef * oran
        let b = c.2 * (1 - oran) + hedef * oran
        return Color(.sRGB, red: r, green: g, blue: b, opacity: 1)
    }

    static func okunur(_ hex: String, koyu: Bool) -> Color {
        let p = parlaklik(hex)
        if koyu && p < 0.22 { return karisim(hex, hedef: 1, oran: 0.45) }
        if !koyu && p > 0.55 { return karisim(hex, hedef: 0, oran: 0.40) }
        return Color(hex: hex)
    }
}

// MARK: - Ortam anahtarı

private struct ProxXTemaAnahtar: EnvironmentKey {
    static let defaultValue = ProxXTema.varsayilan
}

extension EnvironmentValues {
    var proxXTema: ProxXTema {
        get { self[ProxXTemaAnahtar.self] }
        set { self[ProxXTemaAnahtar.self] = newValue }
    }
}

/// Ayarlar'daki anahtarları okuyup alttaki görünümlere ProxXTema olarak verir.
/// Açık/koyu durumu uygulamanın kendi renk şemasından gelir (RootView themeMode'u uyguluyor).
struct ProxXTemaSaglayici: ViewModifier {
    @AppStorage("accentHex") private var accentHex = Theme.defaultHex
    @AppStorage("accent2On") private var accent2On = false
    @AppStorage("accent2Hex") private var accent2Hex = Theme.defaultHex2
    @AppStorage("glowOn") private var glowOn = false
    @AppStorage("glowLevel") private var glowLevel = 8.0
    @Environment(\.colorScheme) private var sema

    func body(content: Content) -> some View {
        content.environment(\.proxXTema, ProxXTema(
            vurguHex: accentHex,
            vurgu2Hex: accent2On ? accent2Hex : nil,
            parlama: glowOn,
            parlamaSeviye: glowLevel,
            koyu: sema == .dark
        ))
    }
}

extension View {
    func proxXTemali() -> some View { modifier(ProxXTemaSaglayici()) }
}

// MARK: - Yazı tipi

func pxMono(_ boyut: CGFloat, _ agirlik: Font.Weight = .regular) -> Font {
    .system(size: boyut, weight: agirlik, design: .monospaced)
}

// MARK: - Bileşenler

struct PxDugme: ButtonStyle {
    let dolu: Bool
    @Environment(\.isEnabled) private var aktif
    @Environment(\.proxXTema) private var t

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(pxMono(13, .bold))
            .foregroundColor(dolu ? t.dolguYazisi : t.vurguYazi)
            .padding(.vertical, 11)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity)
            .background(ZStack { if dolu { Rectangle().fill(t.gradyan) } })
            .overlay(
                RoundedRectangle(cornerRadius: 4)
                    .stroke(t.vurguYazi.opacity(dolu ? 0 : 0.6), lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .neonGlow(t.vurgu, on: t.parlama && dolu && aktif, level: t.parlamaSeviye * 0.6)
            .opacity(aktif ? (configuration.isPressed ? 0.7 : 1) : 0.35)
    }
}

struct PxPanel: ViewModifier {
    @Environment(\.proxXTema) private var t
    var vurgulu: Bool = false

    func body(content: Content) -> some View {
        content
            .background(t.panel)
            .overlay(
                RoundedRectangle(cornerRadius: 4)
                    .stroke(vurgulu ? t.vurguYazi.opacity(0.6) : t.cizgi, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 4))
    }
}

extension View {
    func pxPanel(vurgulu: Bool = false) -> some View { modifier(PxPanel(vurgulu: vurgulu)) }
}

struct PxIlerleme: View {
    let deger: Double
    @Environment(\.proxXTema) private var t

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Rectangle().fill(t.cizgi)
                Rectangle()
                    .fill(t.gradyan)
                    .frame(width: g.size.width * CGFloat(min(max(deger, 0), 1)))
                    .neonGlow(t.vurgu, on: t.parlama, level: t.parlamaSeviye * 0.5)
            }
        }
        .frame(height: 3)
    }
}

struct PxEtiket: View {
    let metin: String
    @Environment(\.proxXTema) private var t

    var body: some View {
        Text(metin.uppercased())
            .font(pxMono(10, .bold))
            .foregroundColor(t.soluk)
    }
}

// MARK: - Türkçe göreli zaman

enum PxZaman {
    static func goreli(_ d: Date, simdi: Date = Date()) -> String {
        let s = max(0, Int(simdi.timeIntervalSince(d)))
        if s < 5 { return "şimdi" }
        if s < 60 { return "\(s) sn önce" }
        if s < 3600 { return "\(s / 60) dk önce" }
        if s < 86400 { return "\(s / 3600) sa önce" }
        return "\(s / 86400) gün önce"
    }
}
