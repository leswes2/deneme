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

enum AndroidSharePresenter {
    static func topViewController() -> UIViewController? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let active = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first
        let window = active?.windows.first(where: { $0.isKeyWindow }) ?? active?.windows.first
        var top = window?.rootViewController
        while let next = top?.presentedViewController {
            top = next
        }
        return top
    }

    @discardableResult
    static func present(items: [Any]) -> Bool {
        guard let top = topViewController() else { return false }
        let vc = UIActivityViewController(activityItems: items, applicationActivities: nil)
        if let pop = vc.popoverPresentationController {
            pop.sourceView = top.view
            pop.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.midY, width: 1, height: 1)
            pop.permittedArrowDirections = []
        }
        top.present(vc, animated: true)
        return true
    }
}

struct AndroidTabView: View {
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
            msg = ""
            if !AndroidSharePresenter.present(items: [dst]) {
                msg = "Paylaşım penceresi açılamadı."
            }
        } catch {
            msg = "Dosya hazırlanamadı: \(error.localizedDescription)"
        }
    }
}
