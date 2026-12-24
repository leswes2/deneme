// Sources/RAT/Cihaz.swift
// Düzeltme: Cihaz -> Hashable + Equatable (botUserId üzerinden). Diğer her şey aynı.

import Foundation
import Observation

enum Payload: Hashable {
    case text(String)
    case document(fileID: String, fileName: String, mimeType: String?)
}

struct CihazMesaji: Identifiable, Hashable {
    let id: String
    let tarih: Date
    let gonderenId: Int64
    let gonderenKullanici: String
    let payload: Payload
    let rawCaption: String?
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

    init(botUserId: Int64, botUsername: String, model: String = "Bilinmeyen", androidId: String? = nil, sonGorulme: Date = Date()) {
        self.botUserId = botUserId
        self.botUsername = botUsername
        self.model = model
        self.androidId = androidId
        self.sonGorulme = sonGorulme
    }

    static func == (lhs: Cihaz, rhs: Cihaz) -> Bool {
        lhs.botUserId == rhs.botUserId
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(botUserId)
    }

    var baslik: String { model }
    var altBaslik: String {
        if botUsername.isEmpty { return "@bot" }
        return botUsername.hasPrefix("@") ? botUsername : "@\(botUsername)"
    }
}

@Observable
final class CihazStore {
    var cihazlar: [Int64: Cihaz] = [:]
    var sonHata: String? = nil
    var pollAktif: Bool = false

    func cihazGetir(veyaOlustur id: Int64, username: String) -> Cihaz {
        if let c = cihazlar[id] {
            if !username.isEmpty && c.botUsername != username { c.botUsername = username }
            return c
        }
        let c = Cihaz(botUserId: id, botUsername: username)
        cihazlar[id] = c
        return c
    }

    func mesajEkle(cihaz: Cihaz, mesaj: CihazMesaji) {
        if cihaz.mesajlar.contains(where: { $0.id == mesaj.id }) { return }
        cihaz.mesajlar.append(mesaj)
        cihaz.sonGorulme = mesaj.tarih
        switch mesaj.payload {
        case .text(let t):
            let tek = t.replacingOccurrences(of: "\n", with: " ")
            cihaz.sonMesaj = String(tek.prefix(90))
        case .document(_, let name, _):
            cihaz.sonMesaj = "📎 \(name)"
        }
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
