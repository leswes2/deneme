// Widget/NeonWidget.swift
import WidgetKit
import SwiftUI
import AppIntents

enum NeonRenk: String, AppEnum {
    case kirmizi, mavi, yesil, mor, pembe, sari

    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Renk"
    static let caseDisplayRepresentations: [NeonRenk: DisplayRepresentation] = [
        .kirmizi: "Kırmızı",
        .mavi: "Mavi",
        .yesil: "Yeşil",
        .mor: "Mor",
        .pembe: "Pembe",
        .sari: "Sarı"
    ]

    var renk: Color {
        switch self {
        case .kirmizi: return Color(red: 1.0, green: 0.1, blue: 0.15)
        case .mavi: return Color(red: 0.1, green: 0.6, blue: 1.0)
        case .yesil: return Color(red: 0.1, green: 1.0, blue: 0.4)
        case .mor: return Color(red: 0.7, green: 0.3, blue: 1.0)
        case .pembe: return Color(red: 1.0, green: 0.2, blue: 0.7)
        case .sari: return Color(red: 1.0, green: 0.9, blue: 0.1)
        }
    }
}

struct NeonAyarIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Neon Başlatıcı"
    static let description = IntentDescription("Butonları ve rengi ayarla")

    @Parameter(title: "Renk", default: .kirmizi)
    var renk: NeonRenk

    @Parameter(title: "1. Ad", default: "Google")
    var ad1: String
    @Parameter(title: "1. Adres", default: "https://www.google.com")
    var adres1: String

    @Parameter(title: "2. Ad", default: "YouTube")
    var ad2: String
    @Parameter(title: "2. Adres", default: "https://www.youtube.com")
    var adres2: String

    @Parameter(title: "3. Ad", default: "Ayarlar")
    var ad3: String
    @Parameter(title: "3. Adres", default: "app-settings:")
    var adres3: String

    @Parameter(title: "4. Ad", default: "Instagram")
    var ad4: String
    @Parameter(title: "4. Adres", default: "instagram://")
    var adres4: String
}

struct Giris: TimelineEntry {
    let date: Date
    let ayar: NeonAyarIntent
}

struct Saglayici: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> Giris {
        Giris(date: Date(), ayar: NeonAyarIntent())
    }

    func snapshot(for configuration: NeonAyarIntent, in context: Context) async -> Giris {
        Giris(date: Date(), ayar: configuration)
    }

    func timeline(for configuration: NeonAyarIntent, in context: Context) async -> Timeline<Giris> {
        Timeline(entries: [Giris(date: Date(), ayar: configuration)], policy: .never)
    }
}

func adresCoz(_ ham: String) -> URL? {
    let s = ham.trimmingCharacters(in: .whitespacesAndNewlines)
    if s.isEmpty { return nil }
    var tam = s
    if !s.contains(":") {
        tam = s.contains(".") ? "https://" + s : s + "://"
    }
    if let u = URL(string: tam) { return u }
    if let kodlu = tam.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) {
        return URL(string: kodlu)
    }
    return nil
}

struct NeonGorunum: View {
    let giris: Giris
    @Environment(\.widgetFamily) var aile

    var butonlar: [(String, String)] {
        let a = giris.ayar
        return [(a.ad1, a.adres1), (a.ad2, a.adres2), (a.ad3, a.adres3), (a.ad4, a.adres4)]
    }

    var body: some View {
        let renk = giris.ayar.renk.renk
        let sutun = aile == .systemMedium ? 4 : 2
        let kolonlar = Array(repeating: GridItem(.flexible(), spacing: 8), count: sutun)

        LazyVGrid(columns: kolonlar, spacing: 8) {
            ForEach(0..<butonlar.count, id: \.self) { i in
                let ad = butonlar[i].0
                if let url = adresCoz(butonlar[i].1) {
                    Link(destination: url) {
                        buton(ad: ad, renk: renk)
                    }
                } else {
                    buton(ad: ad, renk: renk.opacity(0.3))
                }
            }
        }
        .padding(2)
        .containerBackground(Color.black, for: .widget)
    }

    func buton(ad: String, renk: Color) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 14)
                .fill(Color.black)
            RoundedRectangle(cornerRadius: 14)
                .stroke(renk, lineWidth: 2)
                .shadow(color: renk, radius: 6)
            Text(ad)
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(renk)
                .shadow(color: renk, radius: 5)
                .lineLimit(2)
                .minimumScaleFactor(0.6)
                .multilineTextAlignment(.center)
                .padding(4)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct NeonWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "NeonBaslatici",
                               intent: NeonAyarIntent.self,
                               provider: Saglayici()) { giris in
            NeonGorunum(giris: giris)
        }
        .configurationDisplayName("Neon Başlatıcı")
        .description("Uygulama ve site butonları")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

@main
struct NeonBundle: WidgetBundle {
    var body: some Widget {
        NeonWidget()
    }
}
