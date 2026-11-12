import SwiftUI
import UIKit
import PhotosUI
import PDFKit
import QuickLook
import ImageIO

struct VXPhotoPicker: UIViewControllerRepresentable {
    let onPick: ([PHPickerResult]) -> Void

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var cfg = PHPickerConfiguration()
        cfg.selectionLimit = 0
        cfg.filter = .any(of: [.images, .videos])
        cfg.preferredAssetRepresentationMode = .current
        let vc = PHPickerViewController(configuration: cfg)
        vc.delegate = context.coordinator
        return vc
    }
    func updateUIViewController(_ vc: PHPickerViewController, context: Context) {}
    func makeCoordinator() -> Coord { Coord(onPick) }

    final class Coord: NSObject, PHPickerViewControllerDelegate {
        let onPick: ([PHPickerResult]) -> Void
        init(_ f: @escaping ([PHPickerResult]) -> Void) { onPick = f }
        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) { onPick(results) }
    }
}

struct VXShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}

final class VXZoomView: UIScrollView, UIScrollViewDelegate {
    let iv = UIImageView()
    override init(frame: CGRect) {
        super.init(frame: frame)
        delegate = self
        minimumZoomScale = 1
        maximumZoomScale = 6
        showsHorizontalScrollIndicator = false
        showsVerticalScrollIndicator = false
        iv.contentMode = .scaleAspectFit
        addSubview(iv)
        let t = UITapGestureRecognizer(target: self, action: #selector(dbl))
        t.numberOfTapsRequired = 2
        addGestureRecognizer(t)
    }
    required init?(coder: NSCoder) { fatalError("init(coder:) yok") }
    func viewForZooming(in scrollView: UIScrollView) -> UIView? { iv }
    override func layoutSubviews() {
        super.layoutSubviews()
        if zoomScale == 1 { iv.frame = bounds; contentSize = bounds.size }
    }
    @objc private func dbl() { setZoomScale(zoomScale > 1 ? 1 : 3, animated: true) }
}

struct VXZoomImage: UIViewRepresentable {
    let url: URL
    func makeUIView(context: Context) -> VXZoomView {
        let v = VXZoomView()
        let u = url
        DispatchQueue.global(qos: .userInitiated).async {
            var img: UIImage?
            if let src = CGImageSourceCreateWithURL(u as CFURL, nil) {
                let o: [CFString: Any] = [kCGImageSourceCreateThumbnailFromImageAlways: true,
                                          kCGImageSourceCreateThumbnailWithTransform: true,
                                          kCGImageSourceThumbnailMaxPixelSize: 3000]
                if let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, o as CFDictionary) { img = UIImage(cgImage: cg) }
            }
            DispatchQueue.main.async { v.iv.image = img }
        }
        return v
    }
    func updateUIView(_ v: VXZoomView, context: Context) {}
}

struct VXPDFView: UIViewRepresentable {
    let url: URL
    func makeUIView(context: Context) -> PDFView {
        let v = PDFView()
        v.autoScales = true
        v.displayMode = .singlePageContinuous
        v.document = PDFDocument(url: url)
        return v
    }
    func updateUIView(_ v: PDFView, context: Context) {}
}

struct VXQuickLook: UIViewControllerRepresentable {
    let url: URL
    func makeCoordinator() -> Coord { Coord(url) }
    func makeUIViewController(context: Context) -> QLPreviewController {
        let c = QLPreviewController()
        c.dataSource = context.coordinator
        return c
    }
    func updateUIViewController(_ vc: QLPreviewController, context: Context) {}

    final class Coord: NSObject, QLPreviewControllerDataSource {
        let url: URL
        init(_ u: URL) { url = u }
        func numberOfPreviewItems(in controller: QLPreviewController) -> Int { 1 }
        func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem {
            url as NSURL
        }
    }
}
