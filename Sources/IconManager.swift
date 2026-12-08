import SwiftUI
import UIKit

// Yeni simge eklemek için: buraya bir case, project.yml'e bir giriş, iki PNG.
enum AppIconOption: String, CaseIterable, Identifiable {
    case varsayilan
    case yilbasi

    var id: String { rawValue }

    var title: String {
        switch self {
        case .varsayilan: return "Varsayılan"
        case .yilbasi: return "Yılbaşı"
        }
    }

    // project.yml içindeki ad. nil = ana simge.
    var alternateName: String? {
        switch self {
        case .varsayilan: return nil
        case .yilbasi: return "Yilbasi"
        }
    }

    // Listede gösterilecek PNG adı. nil = önizleme dosyası yok.
    var previewName: String? {
        switch self {
        case .varsayilan: return nil
        case .yilbasi: return "AppIcon-Yilbasi60x60"
        }
    }
}

@MainActor
final class IconManager: ObservableObject {
    @Published private(set) var current: AppIconOption = .varsayilan
    @Published var errorMessage: String?

    init() {
        refresh()
    }

    var isSupported: Bool {
        UIApplication.shared.supportsAlternateIcons
    }

    func refresh() {
        let name = UIApplication.shared.alternateIconName
        current = AppIconOption.allCases.first { $0.alternateName == name } ?? .varsayilan
    }

    func select(_ option: AppIconOption) async {
        errorMessage = nil
        guard isSupported else {
            errorMessage = "Bu kurulumda simge değiştirme desteklenmiyor."
            return
        }
        guard option != current else { return }
        do {
            try await UIApplication.shared.setAlternateIconName(option.alternateName)
        } catch {
            errorMessage = error.localizedDescription
        }
        refresh()
    }
}
