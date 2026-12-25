// Sources/RAT/Cihaz.swift
// Sınırsız mesaj saklama (200 limiti kaldırıldı).
// Kalıcılık: UserDefaults JSON. Silme: cihazSil / topluSil / tumunuSil.

import Foundation
import Observation

enum Payload: Hashable, Codable {
    case text(String)
    case document(fileID: String, fileName: String, mimeType: String?)

    enum CodingKeys: String, CodingKey { case tip, metin, fileID, fileName, mimeType }
    enum Tip: String, Codable { case text, document }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let tip = try c.decode(Tip.self, forKey: .tip)
        switch tip {
        case .text:
            self = .text(try c.decode(String.self, forKey: .metin))
        case .document:
            self = .document(
                fileID: try c.decode(String.self, forKey: .fileID),
                fileName: try c.decode(String.self, forKey: .fileName),
                mimeType: try c.decodeIfPresent(String.self, forKey: .mimeType)
            )
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .text(let t):
            try c.encode(Tip.text, forKey: .tip)
            try c.encode(t, forKey: .metin)
        case .document(let fid, let name, let mime):
            try c.encode(Tip.document, forKey: .tip)
            try c.encode(fid, forKey: .fileID)
            try c.encode(name, forKey: .fileName)
            try c.encodeIfPresent(mime, forKey: .mimeType)
        }
    }
}

struct CihazMesaji: Identifiable, Hashable, Codable {
    let id: String
    let tarih: Date
    let gonderenId: Int64
    let gonderenKullanici: String
    let payload: Payload
    let rawCaption: String?
}

struct CihazKayit: Codable {
    let botUserId: Int64
    var botUsername: String
    var model: String
    var androidId: String?
    var sonGorulme: Date
    var sonMesaj: String
    var mesajlar: [CihazMesaji]
    var uyarilar: [String]
}

@Observable
final class Cihaz: Hashable {
    let botUserId: Int64
    var botUsername: String
    var model: String
    var androidId: String?
    var sonGorulme: Date
    var sonMesaj: String = ""
    var mesajlar: [CihazMesaji] = []
    var uyarilar: [String] = []

    init(botUserId: Int64, botUsername: String, model: String = "Bilinmeyen", androidId: String? = nil, sonGorulme: Date = Date(), sonMesaj: String = "", mesajlar: [CihazMesaji] = [], uyarilar: [String] = []) {
        self.botUserId = botUserId
        self.botUsername = botUsername
        self.model = model
        self.androidId = androidId
        self.sonGorulme = sonGorulme
        self.sonMesaj = sonMesaj
        self.mesajlar = mesajlar
        self.uyarilar = uyarilar
    }

    static func == (lhs: Cihaz, rhs: Cihaz) -> Bool { lhs.botUserId == rhs.botUserId }
    func hash(into hasher: inout Hasher) { hasher.combine(botUserId) }

    var baslik: String { model }
    var altBaslik: String {
        if botUsername.isEmpty { return "@bot" }
        return botUsername.hasPrefix("@") ? botUsername : "@\(botUsername)"
    }

    func kaydaCevir() -> CihazKayit {
        CihazKayit(botUserId: botUserId, botUsername: botUsername, model: model, androidId: androidId, sonGorulme: sonGorulme, sonMesaj: sonMesaj, mesajlar: mesajlar, uyarilar: uyarilar)
    }
}

@Observable
final class CihazStore {
    var cihazlar: [Int64: Cihaz] = [:]
    var sonHata: String? = nil
    var pollAktif: Bool = false

    private let kayitKey = "rat_cihaz_store_v1"
    private var yuklendi = false

    init() {
        yukle()
    }

    // MARK: Kalıcılık

    func yukle() {
        guard !yuklendi else { return }
        yuklendi = true
        guard let data = UserDefaults.standard.data(forKey: kayitKey) else { return }
        do {
            let kayitlar = try JSONDecoder().decode([CihazKayit].self, from: data)
            for k in kayitlar {
                let c = Cihaz(
                    botUserId: k.botUserId,
                    botUsername: k.botUsername,
                    model: k.model,
                    androidId: k.androidId,
                    sonGorulme: k.sonGorulme,
                    sonMesaj: k.sonMesaj,
                    mesajlar: k.mesajlar,
                    uyarilar: k.uyarilar
                )
                cihazlar[k.botUserId] = c
            }
        } catch {
            UserDefaults.standard.removeObject(forKey: kayitKey)
        }
    }

    func kaydet() {
        let kayitlar = cihazlar.values.map { $0.kaydaCevir() }
        do {
            let data = try JSONEncoder().encode(kayitlar)
            UserDefaults.standard.set(data, forKey: kayitKey)
        } catch { }
    }

    // MARK: İşlem

    func cihazGetir(veyaOlustur id: Int64, username: String) -> Cihaz {
        if let c = cihazlar[id] {
            if !username.isEmpty && c.botUsername != username { c.botUsername = username }
            return c
        }
        let c = Cihaz(botUserId: id, botUsername: username)
        cihazlar[id] = c
        kaydet()
        return c
    }

    func mesajEkle(cihaz: Cihaz, mesaj: CihazMesaji) {
        if cihaz.mesajlar.contains(where: { $0.id == mesaj.id }) { return }
        cihaz.mesajlar.append(mesaj) // sınırsız
        cihaz.sonGorulme = mesaj.tarih
        switch mesaj.payload {
        case .text(let t):
            let tek = t.replacingOccurrences(of: "\n", with: " ")
            cihaz.sonMesaj = String(tek.prefix(90))
        case .document(_, let name, _):
            cihaz.sonMesaj = "📎 \(name)"
        }
        kaydet()
    }

    func cihazSil(_ id: Int64) {
        cihazlar.removeValue(forKey: id)
        kaydet()
    }

    func topluSil(_ ids: [Int64]) {
        for id in ids { cihazlar.removeValue(forKey: id) }
        kaydet()
    }

    func tumunuSil() {
        cihazlar.removeAll()
        kaydet()
    }

    func siralanmis() -> [Cihaz] {
        cihazlar.values.sorted { $0.sonGorulme > $1.sonGorulme }
    }
}

enum CihazEtiketi {
    static func ayristir(_ metin: String) -> (model: String?, androidId: String?, govde: String) {
        let satirlar = metin.components(separatedBy: "\n")
        guard let ilk = satirlar.first, ilk.contains("🆔 Cihaz:") || ilk.contains("Cihaz:") else {
            return (nil, nil, metin)
        }
        var model: String? = nil
        var aid: String? = nil
        let govde = ilk
            .replacingOccurrences(of: "🆔 ", with: "")
            .replacingOccurrences(of: "Cihaz: ", with: "")
        let parcalar = govde.components(separatedBy: "|")
        if let p0 = parcalar.first {
            let m = p0.trimmingCharacters(in: .whitespaces)
            if !m.isEmpty { model = m }
        }
        if parcalar.count > 1 {
            let p1 = parcalar[1].replacingOccurrences(of: "ID:", with: "").trimmingCharacters(in: .whitespaces)
            if !p1.isEmpty { aid = p1 }
        }
        let kalanSatirlar = satirlar.dropFirst().joined(separator: "\n")
        return (model, aid, kalanSatirlar)
    }
}
