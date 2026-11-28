// App/EfektView.swift
import SwiftUI

/// Efekt, önizleme balonu, renk dalgası, titreşim ve ses ayarları.
struct EfektView: View {

    @ObservedObject var model: AyarlarModel

    var body: some View {
        Form {
            Section(header: Text("Tuşa basınca efekt")) {
                Toggle("Efekt", isOn: $model.settings.effectEnabled)

                Picker("Efekt türü", selection: $model.settings.effectType) {
                    ForEach(KeyEffect.allCases) { efekt in
                        Text(efekt.title).tag(efekt)
                    }
                }
                .pickerStyle(.menu)
                .disabled(!model.settings.effectEnabled)

                EfektSlider(
                    baslik: "Efekt süresi",
                    deger: $model.settings.effectDuration,
                    aralik: 0.1...1.0,
                    adim: 0.05,
                    gosterim: { String(format: "%.2f sn", $0) }
                )
                .disabled(!model.settings.effectEnabled)
                .opacity(model.settings.effectEnabled ? 1 : 0.4)
            }

            Section(header: Text("Görünüm")) {
                Toggle("Tuş önizleme balonu", isOn: $model.settings.previewBubbleEnabled)
                Toggle("Renk dalgası", isOn: $model.settings.colorWaveEnabled)
            }

            Section(
                header: Text("Boşta ışıltı"),
                footer: Text("Klavyeye dokunulmazken tuşların üstünden hafif bir ışık geçer. Tuşa basınca durur.")
            ) {
                Toggle("Boşta ışıltı", isOn: $model.settings.idleShimmerEnabled)

                Picker("Yön", selection: $model.settings.idleShimmerDirection) {
                    ForEach(IdleDirection.allCases) { yon in
                        Text(yon.title).tag(yon)
                    }
                }
                .pickerStyle(.menu)
                .disabled(!model.settings.idleShimmerEnabled)
            }

            Section(
                header: Text("Titreşim"),
                footer: Text("Titreşim için klavyede \"Tam Erişime İzin Ver\" açık olmalı.")
            ) {
                Toggle("Titreşim", isOn: $model.settings.hapticEnabled)

                EfektSlider(
                    baslik: "Titreşim şiddeti",
                    deger: $model.settings.hapticIntensity,
                    aralik: 0...1,
                    adim: 0.05,
                    gosterim: { "%\(Int(($0 * 100).rounded()))" }
                )
                .disabled(!model.settings.hapticEnabled)
                .opacity(model.settings.hapticEnabled ? 1 : 0.4)
            }

            Section(
                header: Text("Ses"),
                footer: Text("Tuş sesi için klavyede \"Tam Erişime İzin Ver\" açık olmalı. iPhone'un Ayarlar > Sesler ve Dokunuşlar > Klavye Geri Bildirimi > Ses de açık olmalı.")
            ) {
                Toggle("Tuş sesi", isOn: $model.settings.soundEnabled)
            }

            if !model.sonKayitBasarili {
                Section {
                    Text("Ayarlar kaydedilemedi. Ortak klasör açılamıyor olabilir.")
                        .foregroundColor(.red)
                }
            }
        }
        .navigationTitle("Efekt, titreşim, ses")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Başlık, güncel değer ve kaydırıcıyı alt alta gösteren satır.
private struct EfektSlider: View {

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
