// Sources/Saber/SBAyar.swift
import Foundation

enum SBAyar {
    enum K {
        static let ad = "sb_ad"
        static let hitap = "sb_hitap"
        static let sahipler = "sb_sahipler"
        static let saglayici = "sb_saglayici"
        static let model = "sb_model"
        static let endpoint = "sb_endpoint"
        static let ilgi = "sb_ilgi"
        static let feedler = "sb_feedler"
        static let yasakli = "sb_yasakli"
        static let gunlukLimit = "sb_gunlukLimit"
        static let siteBasiLimit = "sb_siteBasiLimit"
        static let beklemeSn = "sb_beklemeSn"
        static let azamiDerinlik = "sb_azamiDerinlik"
    }

    private static var d: UserDefaults { UserDefaults.standard }

    // MARK: Yardımcılar (liste = satır satır metin)
    static func listeye(_ s: String) -> [String] {
        s.split(whereSeparator: { $0 == "\n" || $0 == "," })
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
    }

    static func listeden(_ a: [String]) -> String {
        a.joined(separator: "\n")
    }

    private static func metinOku(_ k: String, _ vars: String) -> String {
        let s = (d.string(forKey: k) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return s.isEmpty ? vars : s
    }

    private static func tamOku(_ k: String) -> Int? {
        d.object(forKey: k) == nil ? nil : d.integer(forKey: k)
    }

    private static func ondalikOku(_ k: String) -> Double? {
        d.object(forKey: k) == nil ? nil : d.double(forKey: k)
    }

    // MARK: Varsayılanlar
    static let varsayilanAd = "Saber"
    static let varsayilanHitap = "Efendim"
    static let varsayilanSahipler = ["leswes2", "emre"]
    static let varsayilanEndpoint = "https://api.anthropic.com/v1/messages"
    static let varsayilanModel = "claude-sonnet-5-5"
    static let varsayilanSaglayici = "anthropic"   // "anthropic" veya "openai"

    // MARK: Ayarlar
    static var ad: String {
        get { metinOku(K.ad, varsayilanAd) }
        set { d.set(newValue, forKey: K.ad) }
    }

    static var hitap: String {
        get { metinOku(K.hitap, varsayilanHitap) }
        set { d.set(newValue, forKey: K.hitap) }
    }

    static var sahipler: [String] {
        get {
            let l = listeye(d.string(forKey: K.sahipler) ?? "")
            return l.isEmpty ? varsayilanSahipler : l
        }
        set { d.set(listeden(newValue), forKey: K.sahipler) }
    }

    static var saglayici: String {
        get { metinOku(K.saglayici, varsayilanSaglayici) }
        set { d.set(newValue, forKey: K.saglayici) }
    }

    static var model: String {
        get { metinOku(K.model, varsayilanModel) }
        set { d.set(newValue, forKey: K.model) }
    }

    static var endpoint: String {
        get { metinOku(K.endpoint, varsayilanEndpoint) }
        set { d.set(newValue, forKey: K.endpoint) }
    }

    static var ilgiAlanlari: [String] {
        get { listeye(d.string(forKey: K.ilgi) ?? "") }
        set { d.set(listeden(newValue), forKey: K.ilgi) }
    }

    static var feedler: [String] {
        get { listeye(d.string(forKey: K.feedler) ?? "") }
        set { d.set(listeden(newValue), forKey: K.feedler) }
    }

    static var yasakli: [String] {
        get { listeye(d.string(forKey: K.yasakli) ?? "") }
        set { d.set(listeden(newValue), forKey: K.yasakli) }
    }

    // MARK: Mesajda sahip adı geçiyor mu
    static func sahipGecti(_ mesaj: String) -> Bool {
        let k = SBMetin.kucuk(mesaj)
        return sahipler.contains { k.contains(SBMetin.kucuk($0)) }
    }

    // MARK: Tarayıcı ayarı üretimi
    // Boş bırakılan alanlar SBTarayiciAyar'ın kendi varsayılanında kalır.
    static func tarayiciAyar() -> SBTarayiciAyar {
        var a = SBTarayiciAyar()
        if let x = tamOku(K.gunlukLimit), x > 0 { a.gunlukLimit = x }
        if let x = tamOku(K.siteBasiLimit), x > 0 { a.siteBasiLimit = x }
        if let x = ondalikOku(K.beklemeSn), x > 0 { a.beklemeSn = x }
        if let x = tamOku(K.azamiDerinlik), x > 0 { a.azamiDerinlik = x }
        let y = yasakli
        if !y.isEmpty { a.yasakli = y }
        let f = feedler
        if !f.isEmpty { a.feedler = f }
        let i = ilgiAlanlari
        if !i.isEmpty { a.ilgiAlanlari = i }
        return a
    }
}
