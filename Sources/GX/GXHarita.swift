// Sources/GX/GXHarita.swift
import Foundation

struct GXHaritaHata: Error {
    let metin: String
}

struct GXHarita: GXModul {
    let ad = "Harita"

    func calistir(_ giris: GXGiris, _ rapor: GXRapor) async {
        await rapor.durumYaz(ad, .calisiyor)

        guard GXOturum.oturumAcik() else {
            await rapor.durumYaz(ad, .veriYok("oturum yok"))
            return
        }

        var gaia: String? = giris.gaiaID
        if gaia == nil || gaia?.isEmpty == true {
            let mevcut = await rapor.bulgular
            gaia = mevcut.first(where: { $0.tur == .kimlik && $0.aciklama == "Gaia ID" })?.deger
        }
        guard let id = gaia, !id.isEmpty else {
            await rapor.durumYaz(ad, .veriYok("Gaia ID yok"))
            return
        }

        let cerez: String? = GXOturum.cerezBasligi(alan: "google.com")
        guard let cerezBasligi = cerez, !cerezBasligi.isEmpty else {
            await rapor.durumYaz(ad, .veriYok("çerez yok"))
            return
        }

        let profil = "https://www.google.com/maps/contrib/\(id)"
        var sayi = 0
        if await rapor.ekle(GXBulgu(modul: ad, tur: .hesap, deger: profil, kaynak: profil,
                                    guven: .guclu, aciklama: "Maps katkı profili")) {
            sayi += 1
        }

        var token = ""
        var gorulenFoto = Set<String>()
        var sayfa = 0
        var sonHata: String? = nil

        while sayfa < 3 {
            sayfa += 1
            switch await Self.cek(id: id, token: token, cerez: cerezBasligi) {
            case .failure(let h):
                sonHata = h.metin
            case .success(let kok):
                let yorumlar = (Self.yol(kok, [2]) as? [Any]) ?? []
                for y in yorumlar {
                    let yer = (Self.yol(y, [1, 2]) as? String) ?? "yer bilinmiyor"
                    var metinler: [String] = []
                    var urller: [String] = []
                    Self.topla(y, &metinler, &urller)

                    let yorum = metinler
                        .filter { $0 != yer && !$0.hasPrefix("http") && $0.count >= 15 }
                        .max(by: { $0.count < $1.count })

                    if let m = yorum {
                        let kisa = m.count > 300 ? String(m.prefix(300)) + "…" : m
                        if await rapor.ekle(GXBulgu(modul: ad, tur: .yorum, deger: "\(yer): \(kisa)",
                                                    kaynak: profil, guven: .orta,
                                                    aciklama: "Maps yorumu")) {
                            sayi += 1
                        }
                    }
                    for u in urller where !gorulenFoto.contains(u) {
                        gorulenFoto.insert(u)
                        if await rapor.ekle(GXBulgu(modul: ad, tur: .foto, deger: u, kaynak: profil,
                                                    guven: .orta,
                                                    aciklama: "Maps fotoğrafı · \(yer)")) {
                            sayi += 1
                        }
                    }
                }
                if let t = Self.yol(kok, [1]) as? String, !t.isEmpty, !yorumlar.isEmpty {
                    token = t
                    continue
                }
            }
            break
        }

        if sayi > 1 {
            await rapor.durumYaz(ad, .bitti(sayi))
        } else if let h = sonHata {
            await rapor.durumYaz(ad, .hata(h))
        } else {
            await rapor.durumYaz(ad, .veriYok("herkese açık yorum/foto yok"))
        }
    }

    // MARK: - Ağ

    private static func cek(id: String, token: String, cerez: String) async -> Result<Any, GXHaritaHata> {
        let pb = "!1m6!1s\(id)!6m4!4m1!1e1!4m1!1e1!2m2!1i20!2s\(token)"
            + "!7e81!8m9!2b1!3b1!5b1!7b1!12m4!1b1!2b1!4m1!1e1!11m0!13m1!1e1"
        var bilesen = URLComponents(string: "https://www.google.com/maps/rpc/listugcposts")!
        bilesen.queryItems = [
            URLQueryItem(name: "authuser", value: "0"),
            URLQueryItem(name: "hl", value: "tr"),
            URLQueryItem(name: "gl", value: "tr"),
            URLQueryItem(name: "pb", value: pb)
        ]
        guard let url = bilesen.url else { return .failure(GXHaritaHata(metin: "URL kurulamadı")) }

        var istek = URLRequest(url: url)
        istek.timeoutInterval = 25
        istek.httpShouldHandleCookies = false
        istek.setValue(cerez, forHTTPHeaderField: "Cookie")
        istek.setValue("https://www.google.com/maps/contrib/\(id)", forHTTPHeaderField: "Referer")
        istek.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1",
                       forHTTPHeaderField: "User-Agent")

        do {
            let (veri, yanit) = try await URLSession.shared.data(for: istek)
            if let h = yanit as? HTTPURLResponse, h.statusCode != 200 {
                return .failure(GXHaritaHata(metin: "HTTP \(h.statusCode)"))
            }
            var metin = String(decoding: veri, as: UTF8.self)
            if metin.hasPrefix(")]}'") { metin = String(metin.dropFirst(4)) }
            guard let d = metin.trimmingCharacters(in: .whitespacesAndNewlines).data(using: .utf8),
                  let json = try? JSONSerialization.jsonObject(with: d) else {
                return .failure(GXHaritaHata(metin: "yanıt çözülemedi"))
            }
            return .success(json)
        } catch {
            return .failure(GXHaritaHata(metin: "ağ: \(error.localizedDescription)"))
        }
    }

    // MARK: - Ayrıştırma

    private static func yol(_ kok: Any?, _ p: [Int]) -> Any? {
        var simdi = kok
        for i in p {
            guard let dizi = simdi as? [Any], i >= 0, i < dizi.count else { return nil }
            simdi = dizi[i]
        }
        return simdi
    }

    private static func topla(_ x: Any?, _ metinler: inout [String], _ urller: inout [String]) {
        if let s = x as? String {
            if s.contains("googleusercontent.com") && s.hasPrefix("http") {
                if !urller.contains(s) { urller.append(s) }
            } else {
                metinler.append(s)
            }
        } else if let dizi = x as? [Any] {
            for e in dizi { topla(e, &metinler, &urller) }
        }
    }
}
