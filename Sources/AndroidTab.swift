// Sources/AndroidTab.swift
import SwiftUI
import UIKit

struct AndroidShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}

struct AndroidTabView: View {
    @State private var apkURL: URL?
    @State private var showShare = false
    @State private var msg = ""

    private var apkVar: Bool {
        Bundle.main.url(forResource: "DarkToolsAndroid", withExtension: "apk") != nil
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Android Cihaz Bilgisi")
                    .font(.title2.bold())
                Text("Bu APK, kurulduğunda açık bir rıza ekranı gösterir. Kullanıcı onaylarsa cihaz bilgilerini (Android sürümü, model, RAM, depolama vb.) önizleyip kendisi 'Gönder' butonuna basarak Telegram'a iletir. Kamera, fotoğraf ve dosya için ayrı izin ister; hiçbir şey kullanıcı onayı olmadan gönderilmez.")
                    .font(.footnote)
                    .foregroundColor(.secondary)
                HStack {
                    Image(systemName: apkVar ? "checkmark.circle.fill" : "xmark.circle.fill")
                        .foregroundColor(apkVar ? .green : .red)
                    Text(apkVar ? "APK uygulamanın içinde hazır" : "APK bulunamadı (Android derlemesi başarısız olmuş olabilir)")
                        .font(.footnote)
                }
                Button {
                    prepare()
                } label: {
                    Label("APK'yı paylaş", systemImage: "square.and.arrow.up")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .disabled(!apkVar)
                if !msg.isEmpty {
                    Text(msg).font(.footnote).foregroundColor(.orange)
                }
            }
            .padding(16)
        }
        .sheet(isPresented: $showShare) {
            if let u = apkURL { AndroidShareSheet(items: [u]) }
        }
    }

    private func prepare() {
        guard let src = Bundle.main.url(forResource: "DarkToolsAndroid", withExtension: "apk") else {
            msg = "APK bulunamadı."
            return
        }
        let dst = FileManager.default.temporaryDirectory.appendingPathComponent("DarkToolsAndroid.apk")
        do {
            if FileManager.default.fileExists(atPath: dst.path) {
                try FileManager.default.removeItem(at: dst)
            }
            try FileManager.default.copyItem(at: src, to: dst)
            apkURL = dst
            msg = ""
            showShare = true
        } catch {
            msg = "Dosya hazırlanamadı: \(error.localizedDescription)"
        }
    }
}
