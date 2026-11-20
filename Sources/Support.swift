// Sources/Support.swift
import SwiftUI
import UIKit
import UIKit.UIGestureRecognizerSubclass
import Photos
import PhotosUI
import UniformTypeIdentifiers

// MARK: - Tercih varsayılanları (AppStorage ile aynı değerler)
enum Prefs {
    static var autoLockSec: Int { (UserDefaults.standard.object(forKey: "autoLockSec") as? Int) ?? 30 }
    static var idleSec: Int { (UserDefaults.standard.object(forKey: "idleSec") as? Int) ?? 300 }
    static var hapticsOn: Bool { (UserDefaults.standard.object(forKey: "hapticsOn") as? Bool) ?? true }
}

// MARK: - Tema
struct AccentPreset: Identifiable {
    let name: String
    let hex: String
    var id: String { hex }
}
struct NeonPair: Identifiable {
    let name: String
    let hex1: String
    let hex2: String
    var id: String { name }
}
enum Theme {
    static let defaultHex = "D93A2F"
    static let defaultHex2 = "2F6FD0"
    static let spring = Animation.spring(response: 0.35, dampingFraction: 0.85)
    static let presets: [AccentPreset] = [
        AccentPreset(name: "Kırmızı", hex: "D93A2F"), AccentPreset(name: "Turuncu", hex: "E0782A"),
        AccentPreset(name: "Sarı", hex: "D4A417"), AccentPreset(name: "Yeşil", hex: "3C9A4F"),
        AccentPreset(name: "Turkuaz", hex: "2A9D9A"), AccentPreset(name: "Mavi", hex: "2F6FD0"),
        AccentPreset(name: "Kahve", hex: "8B5E3C"), AccentPreset(name: "Gri", hex: "6B7280"),
        AccentPreset(name: "Neon Pembe", hex: "FF2E93"), AccentPreset(name: "Neon Mor", hex: "B026FF"),
        AccentPreset(name: "Neon Mavi", hex: "1F51FF"), AccentPreset(name: "Neon Camgöbeği", hex: "00F0FF"),
        AccentPreset(name: "Neon Yeşil", hex: "39FF14"), AccentPreset(name: "Neon Limon", hex: "CCFF00"),
        AccentPreset(name: "Neon Sarı", hex: "FFE700"), AccentPreset(name: "Neon Turuncu", hex: "FF6A00"),
        AccentPreset(name: "Neon Kırmızı", hex: "FF073A"), AccentPreset(name: "Fuşya", hex: "FF00FF"),
        AccentPreset(name: "Mor", hex: "7B2FF7"), AccentPreset(name: "Lacivert", hex: "1E3A8A"),
        AccentPreset(name: "Zümrüt", hex: "00C896"), AccentPreset(name: "Gül", hex: "FF6B9D"),
        AccentPreset(name: "Altın", hex: "FFB800"), AccentPreset(name: "Beyaz", hex: "F2F2F2")]
    static let neonPairs: [NeonPair] = [
        NeonPair(name: "Siber", hex1: "FF2E93", hex2: "00F0FF"),
        NeonPair(name: "Gün Batımı", hex1: "FF6A00", hex2: "FF2E93"),
        NeonPair(name: "Okyanus", hex1: "1F51FF", hex2: "00F0FF"),
        NeonPair(name: "Zehir", hex1: "39FF14", hex2: "B026FF"),
        NeonPair(name: "Lav", hex1: "FF073A", hex2: "FFE700"),
        NeonPair(name: "Orman", hex1: "00C896", hex2: "CCFF00"),
        NeonPair(name: "Galaksi", hex1: "7B2FF7", hex2: "1F51FF"),
        NeonPair(name: "Şeker", hex1: "FF6B9D", hex2: "00F0FF"),
        NeonPair(name: "Ateş", hex1: "FF073A", hex2: "FF6A00"),
        NeonPair(name: "Buz", hex1: "00F0FF", hex2: "F2F2F2")]
    static func gradient(_ h1: String, _ h2: String?) -> LinearGradient {
        LinearGradient(gradient: Gradient(colors: [Color(hex: h1), Color(hex: h2 ?? h1)]),
                       startPoint: .leading, endPoint: .trailing)
    }
}
struct NeonGlow: ViewModifier {
    var color: Color
    var on: Bool
    var level: Double
    func body(content: Content) -> some View {
        content.shadow(color: on ? color.opacity(0.9) : Color.clear, radius: on ? CGFloat(level) : 0)
    }
}
extension View {
    func neonGlow(_ color: Color, on: Bool, level: Double) -> some View {
        modifier(NeonGlow(color: color, on: on, level: level))
    }
}
extension Color {
    init(hex: String) {
        var v: UInt64 = 0
        Scanner(string: hex.replacingOccurrences(of: "#", with: "")).scanHexInt64(&v)
        self.init(.sRGB, red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255, opacity: 1)
    }
    var hexString: String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a)
        return String(format: "%02X%02X%02X", Int((r * 255).rounded()), Int((g * 255).rounded()), Int((b * 255).rounded()))
    }
}

// MARK: - Zaman damgası
enum Stamp {
    static func format(_ d: Date) -> String {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return f.string(from: d)
    }
    static func now() -> String { format(Date()) }
}

// MARK: - Haptic
enum Haptics {
    static func success() { guard Prefs.hapticsOn else { return }; DispatchQueue.main.async { UINotificationFeedbackGenerator().notificationOccurred(.success) } }
    static func error() { guard Prefs.hapticsOn else { return }; DispatchQueue.main.async { UINotificationFeedbackGenerator().notificationOccurred(.error) } }
    static func light() { guard Prefs.hapticsOn else { return }; DispatchQueue.main.async { UIImpactFeedbackGenerator(style: .light).impactOccurred() } }
}

// MARK: - Tarama geçmişi
struct HistoryItem: Codable, Identifiable {
    var id = UUID()
    var tool: String
    var target: String
    var date: Date
}
final class ScanHistory: ObservableObject {
    static let shared = ScanHistory()
    @Published private(set) var items: [HistoryItem] = []
    private let key = "scanHistory.v1"
    init() {
        if let d = UserDefaults.standard.data(forKey: key), let a = try? JSONDecoder().decode([HistoryItem].self, from: d) { items = a }
        prune()
    }
    func add(tool: String, target: String) {
        let clean = target.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        guard !clean.isEmpty else { return }
        items.insert(HistoryItem(tool: tool, target: String(clean.prefix(80)), date: Date()), at: 0)
        if items.count > 50 { items = Array(items.prefix(50)) }
        prune(); save()
    }
    func prune() {
        let days = UserDefaults.standard.integer(forKey: "historyDays")
        guard days > 0 else { return }
        let cutoff = Date().addingTimeInterval(-Double(days) * 86400)
        let kept = items.filter { $0.date >= cutoff }
        if kept.count != items.count { items = kept; save() }
    }
    func clear() { items = []; UserDefaults.standard.removeObject(forKey: key) }
    private func save() { if let d = try? JSONEncoder().encode(items) { UserDefaults.standard.set(d, forKey: key) } }
}

// MARK: - Hafif fade geçişleri
struct FadeIn: ViewModifier {
    @State private var shown = false
    func body(content: Content) -> some View {
        content.opacity(shown ? 1 : 0)
            .onAppear { withAnimation(.easeOut(duration: 0.2)) { shown = true } }
            .onDisappear { shown = false }
    }
}
struct RowFade: ViewModifier {
    @State private var shown = false
    func body(content: Content) -> some View {
        content.opacity(shown ? 1 : 0).onAppear { withAnimation(.easeOut(duration: 0.18)) { shown = true } }
    }
}
extension View { func fadeIn() -> some View { modifier(FadeIn()) } }

// MARK: - iOS 15 uyumluluk katmanı (ShareLink / PhotosPicker / scrollContentBackground yerine)
struct ActivityView: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: items, applicationActivities: nil) }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}
struct ShareButton<Content: View>: View {
    private let items: [Any]
    private let content: Content
    @State private var show = false
    init(item: String, @ViewBuilder label: () -> Content) { items = [item]; content = label() }
    init(item: URL, @ViewBuilder label: () -> Content) { items = [item]; content = label() }
    var body: some View {
        Button { show = true } label: { content }.sheet(isPresented: $show) { ActivityView(items: items) }
    }
}
struct PhotoPickerSheet: UIViewControllerRepresentable {
    @Binding var isPresented: Bool
    var onPicked: (Data, String?) -> Void
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIViewController(context: Context) -> PHPickerViewController {
        var c = PHPickerConfiguration(photoLibrary: PHPhotoLibrary.shared())
        c.filter = .images; c.selectionLimit = 1
        let p = PHPickerViewController(configuration: c); p.delegate = context.coordinator
        return p
    }
    func updateUIViewController(_ vc: PHPickerViewController, context: Context) {}
    final class Coordinator: NSObject, PHPickerViewControllerDelegate {
        var parent: PhotoPickerSheet
        init(_ p: PhotoPickerSheet) { parent = p }
        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            parent.isPresented = false
            guard let r = results.first else { return }
            let id = r.assetIdentifier
            let cb = parent.onPicked
            r.itemProvider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in
                if let d = data { DispatchQueue.main.async { cb(d, id) } }
            }
        }
    }
}
struct PhotoPickerButton<Content: View>: View {
    var onPicked: (Data, String?) -> Void
    private let content: Content
    @State private var show = false
    init(onPicked: @escaping (Data, String?) -> Void, @ViewBuilder label: () -> Content) { self.onPicked = onPicked; content = label() }
    var body: some View {
        Button { show = true } label: { content }.sheet(isPresented: $show) { PhotoPickerSheet(isPresented: $show, onPicked: onPicked) }
    }
}
struct HideTextBackground: ViewModifier {
    @ViewBuilder func body(content: Content) -> some View {
        if #available(iOS 16.0, *) { content.scrollContentBackground(.hidden) }
        else { content.onAppear { UITextView.appearance().backgroundColor = .clear } }
    }
}

// MARK: - Uygulama içi dokunuş izleme (hareketsizlik zaman aşımı için)
final class TouchRecognizer: UIGestureRecognizer {
    var onTouch: (() -> Void)?
    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) { onTouch?(); state = .failed }
}
final class TouchHostView: UIView {
    var onTouch: (() -> Void)?
    override func didMoveToWindow() {
        super.didMoveToWindow()
        guard let w = window else { return }
        if let ex = w.gestureRecognizers?.compactMap({ $0 as? TouchRecognizer }).first { ex.onTouch = onTouch; return }
        let r = TouchRecognizer(target: nil, action: nil)
        r.cancelsTouchesInView = false; r.delaysTouchesBegan = false; r.delaysTouchesEnded = false
        r.onTouch = onTouch
        w.addGestureRecognizer(r)
    }
}
struct TouchCatcher: UIViewRepresentable {
    var onTouch: () -> Void
    func makeUIView(context: Context) -> TouchHostView { let v = TouchHostView(); v.onTouch = onTouch; v.isUserInteractionEnabled = false; return v }
    func updateUIView(_ v: TouchHostView, context: Context) { v.onTouch = onTouch }
}
