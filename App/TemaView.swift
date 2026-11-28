// App/TemaView.swift
import SwiftUI

struct TemaView: View {
    @ObservedObject var model: AyarlarModel

    @State private var adSorGoster = false
    @State private var yeniTemaAdi = ""

    var body: some View {
        List {
            Section("Önizleme") {
                TemaOnizleme(settings: model.settings)
                    .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
            }

            Section("Temalar") {
                ForEach(model.settings.allThemes) { tema in
                    Button {
                        var s = model.settings
                        s.apply(theme: tema)
                        model.settings = s
                    } label: {
                        HStack {
                            TemaRenkNoktalari(tema: tema)
                            Text(tema.name)
                                .foregroundColor(.primary)
                            Spacer()
                            if tema.id == model.settings.theme.id {
                                Image(systemName: "checkmark")
                                    .foregroundColor(.accentColor)
                            }
                        }
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        if !tema.isBuiltIn {
                            Button(role: .destructive) {
                                var s = model.settings
                                s.deleteCustomTheme(id: tema.id)
                                model.settings = s
                            } label: {
                                Label("Sil", systemImage: "trash")
                            }
                        }
                    }
                }
            }

            Section("Renkler") {
                ColorPicker("Arka plan", selection: renkBagla(\.backgroundColor), supportsOpacity: false)
                ColorPicker("Tuş rengi", selection: renkBagla(\.keyColor), supportsOpacity: false)
                ColorPicker("Özel tuş rengi", selection: renkBagla(\.specialKeyColor), supportsOpacity: false)
                ColorPicker("Yazı rengi", selection: renkBagla(\.keyTextColor), supportsOpacity: false)
                ColorPicker("Neon rengi 1", selection: renkBagla(\.neonColorA), supportsOpacity: false)
                ColorPicker("Neon rengi 2", selection: renkBagla(\.neonColorB), supportsOpacity: false)
            }

            Section {
                Button("Bu renkleri kendi temam olarak kaydet") {
                    yeniTemaAdi = ""
                    adSorGoster = true
                }
            } footer: {
                Text("Hazır temaların renklerini değiştirirsen, kalıcı olması için kendi temam olarak kaydet. Kendi temanı silmek için satırı sola kaydır.")
            }
        }
        .navigationTitle("Tema ve renkler")
        .navigationBarTitleDisplayMode(.inline)
        .alert("Tema adı", isPresented: $adSorGoster) {
            TextField("Örnek: Kırmızı Gece", text: $yeniTemaAdi)
            Button("Kaydet") {
                let ad = yeniTemaAdi.trimmingCharacters(in: .whitespacesAndNewlines)
                var s = model.settings
                s.saveCurrentThemeAsCustom(named: ad.isEmpty ? "Temam" : ad)
                model.settings = s
            }
            Button("Vazgeç", role: .cancel) {}
        }
    }

    // Seçilen rengi tema içine yazar. Kendi temaysa listedeki kopyasını da günceller.
    private func renkBagla(_ yol: WritableKeyPath<KeyboardTheme, RGBAColor>) -> Binding<Color> {
        Binding<Color>(
            get: {
                Color(uiColor: model.settings.theme[keyPath: yol].uiColor)
            },
            set: { yeniRenk in
                var s = model.settings
                var t = s.theme
                t[keyPath: yol] = RGBAColor(UIColor(yeniRenk))
                if t == s.theme { return }
                s.theme = t
                if !t.isBuiltIn,
                   let i = s.customThemes.firstIndex(where: { $0.id == t.id }) {
                    s.customThemes[i] = t
                }
                model.settings = s
            }
        )
    }
}

// MARK: - Küçük renk noktaları (liste satırı için)

private struct TemaRenkNoktalari: View {
    let tema: KeyboardTheme

    var body: some View {
        HStack(spacing: -6) {
            nokta(tema.backgroundColor)
            nokta(tema.keyColor)
            nokta(tema.neonColorA)
            nokta(tema.neonColorB)
        }
        .frame(width: 70, alignment: .leading)
    }

    private func nokta(_ renk: RGBAColor) -> some View {
        Circle()
            .fill(Color(uiColor: renk.uiColor))
            .frame(width: 22, height: 22)
            .overlay(Circle().stroke(Color.gray.opacity(0.5), lineWidth: 0.5))
    }
}

// MARK: - Klavye önizlemesi

private struct TemaOnizleme: View {
    let settings: KeyboardSettings

    private let satirlar: [[String]] = [
        ["q", "w", "e", "r", "t", "y"],
        ["a", "s", "d", "f", "g", "h"]
    ]

    var body: some View {
        let tema = settings.theme
        let aralik = CGFloat(settings.keySpacing)
        let kose = CGFloat(settings.keyCornerRadius)

        VStack(spacing: aralik) {
            ForEach(satirlar, id: \.self) { satir in
                HStack(spacing: aralik) {
                    ForEach(satir, id: \.self) { harf in
                        tus(harf, renk: tema.keyColor, tema: tema, kose: kose)
                    }
                }
            }
            HStack(spacing: aralik) {
                tus("⇧", renk: tema.specialKeyColor, tema: tema, kose: kose)
                tus("boşluk", renk: tema.keyColor, tema: tema, kose: kose)
                    .frame(maxWidth: .infinity)
                tus("⏎", renk: tema.specialKeyColor, tema: tema, kose: kose)
            }
        }
        .padding(aralik + 4)
        .frame(maxWidth: .infinity)
        .background(Color(uiColor: tema.backgroundColor.uiColor))
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    private func tus(_ yazi: String, renk: RGBAColor, tema: KeyboardTheme, kose: CGFloat) -> some View {
        let yogunluk = settings.neonIntensity
        return Text(yazi)
            .font(.system(size: min(CGFloat(settings.fontSize), 22), weight: .regular))
            .foregroundColor(Color(uiColor: tema.keyTextColor.uiColor))
            .frame(maxWidth: .infinity, minHeight: 38)
            .background(Color(uiColor: renk.uiColor))
            .clipShape(RoundedRectangle(cornerRadius: kose))
            .overlay(
                Group {
                    if settings.neonEnabled {
                        RoundedRectangle(cornerRadius: kose)
                            .stroke(
                                LinearGradient(
                                    colors: [Color(uiColor: tema.neonColorA.uiColor),
                                             Color(uiColor: tema.neonColorB.uiColor)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                ),
                                lineWidth: 1.2
                            )
                            .opacity(0.3 + 0.7 * yogunluk)
                    }
                }
            )
            .shadow(
                color: settings.neonEnabled
                    ? Color(uiColor: tema.neonColorA.uiColor).opacity(0.6 * yogunluk)
                    : .clear,
                radius: 4 * CGFloat(yogunluk)
            )
    }
}
