// Shared/AppGroup.swift
import Foundation

/// Ana uygulama ve klavye eklentisinin ortak kullandığı App Group'u bulur.
/// SideStore grup adının sonuna takım kimliği ekleyebildiği için adı sabit yazmayız;
/// uygulamanın içindeki imza profilinden okuruz.
enum AppGroup {

    /// project.yml içindeki grup adı. SideStore sonuna ek yapabilir.
    static let baseIdentifier = "group.com.leswes.klavye"

    /// Gerçekten çalışan grup adı. Bulunamazsa nil.
    static let identifier: String? = resolveIdentifier()

    /// Ortak klasör. Bulunamazsa nil.
    static var containerURL: URL? {
        guard let id = identifier else { return nil }
        return FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id)
    }

    /// Ortak ayar deposu. Bulunamazsa nil.
    static var defaults: UserDefaults? {
        guard let id = identifier else { return nil }
        return UserDefaults(suiteName: id)
    }

    /// Kurulum testinde durumu görmek için kısa metin.
    static var statusText: String {
        if let id = identifier {
            return "Ortak klasör: açık (\(id))"
        }
        let found = groupsFromProvisioningProfile()
        if found.isEmpty {
            return "Ortak klasör: kapalı. İmza profilinde grup bulunamadı."
        }
        return "Ortak klasör: kapalı. Profildeki gruplar: \(found.joined(separator: ", "))"
    }

    // MARK: - Çözümleme

    private static func resolveIdentifier() -> String? {
        var candidates: [String] = []

        // 1) İmza profilindeki, bizim adımızla başlayan gruplar
        for group in groupsFromProvisioningProfile() where group.hasPrefix(baseIdentifier) {
            if !candidates.contains(group) {
                candidates.append(group)
            }
        }

        // 2) Sabit ad (profil okunamazsa)
        if !candidates.contains(baseIdentifier) {
            candidates.append(baseIdentifier)
        }

        // İlk çalışan adı seç
        for candidate in candidates {
            if FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: candidate) != nil {
                return candidate
            }
        }
        return nil
    }

    /// embedded.mobileprovision içindeki App Group listesini okur.
    private static func groupsFromProvisioningProfile() -> [String] {
        guard let path = Bundle.main.path(forResource: "embedded", ofType: "mobileprovision"),
              let data = FileManager.default.contents(atPath: path) else {
            return []
        }

        let startMarker = Data("<?xml".utf8)
        let endMarker = Data("</plist>".utf8)

        guard let startRange = data.range(of: startMarker),
              let endRange = data.range(of: endMarker, options: [], in: startRange.lowerBound..<data.endIndex) else {
            return []
        }

        let xmlData = data.subdata(in: startRange.lowerBound..<endRange.upperBound)

        guard let plist = try? PropertyListSerialization.propertyList(from: xmlData, options: [], format: nil) as? [String: Any],
              let entitlements = plist["Entitlements"] as? [String: Any],
              let groups = entitlements["com.apple.security.application-groups"] as? [String] else {
            return []
        }

        return groups
    }
}
