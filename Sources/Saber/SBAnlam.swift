// Sources/Saber/SBAnlam.swift
import Foundation
import NaturalLanguage

enum SBAnlam {
    private static let kilit = NSLock()
    private static var yuklendi = false
    private static var model: NLEmbedding? = nil

    private static func modelAl() -> NLEmbedding? {
        kilit.lock()
        defer { kilit.unlock() }
        if !yuklendi {
            model = NLEmbedding.wordEmbedding(for: .turkish)
            yuklendi = true
        }
        return model
    }

    /// Türkçe anlam modeli bu telefonda var mı?
    static var modelVar: Bool { modelAl() != nil }

    /// Ekranda göstermek için durum metni.
    static var durum: String {
        modelVar ? "Anlam modeli: var" : "veri yok (Türkçe anlam modeli bu telefonda yok)"
    }

    /// Soruya yakın anlamlı kelimeleri ekler. Model yoksa soruyu aynen döner.
    static func genislet(_ soru: String, komsu: Int = 3, maksKelime: Int = 4) -> String {
        guard let e = modelAl() else { return soru }
        var ek: [String] = []
        let kel = SBMetin.kelimeler(soru, minUzun: 4).filter { !SBMetin.durak.contains($0) }
        for k in kel.prefix(maksKelime) {
            for (komsuKelime, mesafe) in e.neighbors(for: k, maximumCount: komsu) {
                if mesafe < 0.8 && !ek.contains(komsuKelime) && komsuKelime != k {
                    ek.append(komsuKelime)
                }
            }
        }
        if ek.isEmpty { return soru }
        return soru + " " + ek.joined(separator: " ")
    }
}
