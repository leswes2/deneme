// Sources/RAT/Cihaz.swift
// Cihaz veri modeli + mesaj + payload + store. @Observable, fine-grained güncelleme.

import Foundation
import Observation

enum Payload: Hashable {
    case text(String)
    case document(fileID: String, fileName: String, mimeType: String?)
}

struct CihazMesaji: Identifiable, Hashable {
    let id: String              // "\(updateId)-\(messageId)"
    let tarih: Date
    let gonderenId: Int64       // from.id (cihaz botu)
    let gonderenKullanici: String // from.username (@...bot)
    let payload: Payload
    let rawCaption: String?
}

@Observable
final class Cihaz {
    let botUserId: Int64        // from.id (birincil anahtar)
    var botUsername: String     // from.username (display)
    var model: String           // "🆔 Cihaz: MODEL | ID: ..." etiketinden
    var androidId: String?      // etiketten (ikincil çapraz kontrol)
    var sonGorulme: Date
    var sonMesaj: String = ""   // liste satırı tek property
    var mesajlar: [CihazMesaji] = []
    var uyarilar: [String] = [] // androidId çapraz kontrol uyuşmazlığı vb.

    init(botUserId: Int64, botUsername: String, model: String = "Bilinmeyen", androidId: String? = nil, sonGorulme: Date = Date()) {
        self.botUserId = botUserId
        self.botUsername = botUsername
        self.model = model
        self.androidId = androidId
        self.sonGorulme = sonGorulme
    }

    var baslik: String { model }
    var altBaslik: String {
        if botUsername.isEmpty { return "@bot" }
        return botUsername.hasPrefix("@") ? botUsername : "@\(botUsername)"
    }
}

@Observable
final class CihazStore {
    var cihazlar: [Int64: Cihaz] = [:] // from.id -> Cihaz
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

// Etiket ayrıştırma: "🆔 Cihaz: MODEL | ID: androidId\n..." → (model, androidId, kalanMetin)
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
