// App/OlculerView.swift
import SwiftUI

/// Neon ve ölçü ayarları. Bir NavigationStack içinden açılacak şekilde yazıldı.
struct OlculerView: View {

    @ObservedObject var model: AyarlarModel

    var body: some View {
        Form {
            Section(header: Text("Neon")) {
                Toggle("Neon parlama", isOn: $model.settings.neonEnabled)

                AyarSlideri(
                    baslik: "Neon şiddeti",
                    deger: $model.settings.neonIntensity,
                    aralik: 0...1,
                    adim: 0.05,
                    gosterim: { "%\(Int(($0 * 100).rounded()))" }
                )
                .disabled(!model.settings.neonEnabled)
                .opacity(model.settings.neonEnabled ? 1 : 0.4)
            }

            Section(
                header: Text("Ölçüler"),
                footer: Text("Neon renkleri \"Tema ve renkler\" ekranından seçilir.")
            ) {
                AyarSlideri(
                    baslik: "Tuş köşe yuvarlaklığı",
                    deger: $model.settings.keyCornerRadius,
                    aralik: 0...20,
                    adim: 1,
                    gosterim: { "\(Int($0.rounded()))" }
                )

                AyarSlideri(
                    baslik: "Tuş arası boşluk",
                    deger: $model.settings.keySpacing,
                    aralik: 2...10,
                    adim: 1,
                    gosterim: { "\(Int($0.rounded()))" }
                )

                AyarSlideri(
                    baslik: "Yazı boyutu",
                    deger: $model.settings.fontSize,
                    aralik: 14...30,
                    adim: 1,
                    gosterim: { "\(Int($0.rounded()))" }
                )

                AyarSlideri(
                    baslik: "Klavye yüksekliği",
                    deger: $model.settings.keyboardHeight,
                    aralik: 200...340,
                    adim: 5,
                    gosterim: { "\(Int($0.rounded()))" }
                )
            }

            if !model.sonKayitBasarili {
                Section {
                    Text("Ayarlar kaydedilemedi. Ortak klasör açılamıyor olabilir.")
                        .foregroundColor(.red)
                }
            }
        }
        .navigationTitle("Neon ve ölçüler")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Başlık, güncel değer ve kaydırıcıyı alt alta gösteren satır.
private struct AyarSlideri: View {

    let baslik: String
    @Binding var deger: Double
    let aralik: ClosedRange<Double>
    let adim: Double
    let gosterim: (Double) -> String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(baslik)
                Spacer()
                Text(gosterim(deger))
                    .foregroundColor(.secondary)
                    .monospacedDigit()
            }
            Slider(value: $deger, in: aralik, step: adim)
        }
        .padding(.vertical, 2)
    }
}
