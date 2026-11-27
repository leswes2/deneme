// Sources/GX/GXGoogle.swift
import Foundation

// Google modülü: e-postadan Gaia ID, profil adı ve fotoğrafı (People API, oturumla)

struct GXGoogle: GXModul {
    let ad = "Google"

    private static let anahtar = "AIzaSyAa8yy0GdcGPHdtD083HiGGx_S0vMPScDM"
    private static let kaynak = "https://drive.google.com"

    private static let maske = [
        "requestMask.includeField.paths=person.email",
        "requestMask.includeField.paths=person.gender",
        "requestMask.includeField.paths=person.metadata",
        "requestMask.includeField.paths=person.name",
        "requestMask.includeField.paths=person.photo",
        "requestMask.includeField.paths=person.cover_photo",
        "requestMask.includeField.paths=person.read_only_profile_info",
        "extensionSet.extensionNames=HANGOUTS_ADDITIONAL_DATA",
        "extensionSet.extensionNames=HANGOUTS_OFF_NETWORK_GAIA_GET",
        "coreIdParams.useRealtimeNotificationExpandedAcls=true",
        "requestMask.includeContainer=PROFILE",
        "requestMask.includeContainer=DOMAIN_PROFILE",
        "requestMask.includeContainer=CONTACT"
    ].joined(separator: "&")

    private static func tamBoyut(_ url: String) -> String {
        if let r = url.range(of: "=s[0-9]+(-[a-z0-9-]+)?$", options: .regularExpression) {
            return String(url[..<r.lowerBound]) + "=s0"
        }
        if url.contains("googleusercontent.com") && !url.contains("=") { return url + "=s0" }
        return url
    }

    private static func container(_ o: [String: Any]) -> String {
        ((o["metadata"] as? [String: Any])?["container"] as? String) ?? ""
    }

    func calistir(_ giris: GXGiris, _ rapor: GXRapor) async {
        guard let eposta = GXGiris.epostaTemizle(giris.eposta) else {
            if !giris.gaiaID.isEmpty {
                await rapor.durumYaz(ad, .veriYok("sadece Gaia ID ile arama bu sürümde yok, e-posta gir"))
            } else {
                await rapor.durumYaz(ad, .veriYok("e-posta girilmedi"))
            }
            return
        }
        guard GXOturum.oturumAcik() else {
            await rapor.durumYaz(ad, .veriYok("Google oturumu yok, önce giriş yap"))
            return
        }
        guard let yetki = GXOturum.sapisidHash(origin: GXGoogle.kaynak) else {
            await rapor.durumYaz(ad, .hata("SAPISID çerezi bulunamadı"))
            return
        }
        await rapor.durumYaz(ad, .calisiyor)

        let kodlu = eposta.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? eposta
        let adres = "https://people-pa.googleapis.com/v2/people/lookup?id=" + kodlu
            + "&type=EMAIL&matchType=EXACT&" + GXGoogle.maske
        guard let url = URL(string: adres) else {
            await rapor.durumYaz(ad, .hata("adres oluşturulamadı"))
            return
        }

        var istek = URLRequest(url: url)
        istek.timeoutInterval = 15
        istek.httpShouldHandleCookies = false
        let tumCerez = GXOturum.cerezler().map { $0.ad + "=" + $0.deger }.joined(separator: "; ")
        istek.setValue(tumCerez, forHTTPHeaderField: "Cookie")
        istek.setValue(GXGoogle.anahtar, forHTTPHeaderField: "X-Goog-Api-Key")
        istek.setValue(yetki, forHTTPHeaderField: "Authorization")
        istek.setValue(GXGoogle.kaynak, forHTTPHeaderField: "Origin")
        istek.setValue(GXGoogle.kaynak + "/", forHTTPHeaderField: "Referer")
        istek.setValue("0", forHTTPHeaderField: "X-Goog-AuthUser")
        istek.setValue("Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0 Safari/537.36", forHTTPHeaderField: "User-Agent")

        let veri: Data
        let kod: Int
        do {
            let (d, y) = try await URLSession.shared.data(for: istek)
            veri = d
            kod = (y as? HTTPURLResponse)?.statusCode ?? 0
        } catch {
            await rapor.durumYaz(ad, .hata("bağlantı: " + error.localizedDescription))
            return
        }

        if kod == 401 || kod == 403 {
            await rapor.durumYaz(ad, .hata("HTTP \(kod): oturum süresi dolmuş veya Google reddetti, yeniden giriş yap"))
            return
        }
        if kod == 429 {
            await rapor.durumYaz(ad, .hata("hız sınırı, biraz bekle"))
            return
        }
        if kod == 404 {
            await rapor.durumYaz(ad, .veriYok("bu e-posta için Google profili bulunamadı"))
            return
        }
        if kod != 200 {
            let ham = String(data: veri.prefix(200), encoding: .utf8) ?? ""
            await rapor.durumYaz(ad, .hata("HTTP \(kod) " + ham))
            return
        }

        guard let kok = (try? JSONSerialization.jsonObject(with: veri, options: [])) as? [String: Any] else {
            let ham = String(data: veri.prefix(200), encoding: .utf8) ?? ""
            await rapor.durumYaz(ad, .hata("yanıt JSON değil: " + ham))
            return
        }
        guard let kisiler = kok["people"] as? [String: Any], !kisiler.isEmpty else {
            await rapor.durumYaz(ad, .veriYok("yanıtta kişi yok (profil gizli veya yok)"))
            return
        }

        for (gaia, ham) in kisiler {
            guard let k = ham as? [String: Any] else { continue }
            let id = (k["personId"] as? String) ?? gaia
            await rapor.ekle(GXBulgu(modul: ad, tur: .kimlik, deger: id, kaynak: GXGoogle.kaynak,
                                     guven: .guclu, aciklama: "Gaia ID"))
            await rapor.ekle(GXBulgu(modul: ad, tur: .hesap,
                                     deger: "https://www.google.com/maps/contrib/" + id,
                                     guven: .guclu, aciklama: "Google Maps katkı profili (açılırsa yorum ve fotoğraflar görünür)"))

            for n in (k["name"] as? [[String: Any]]) ?? [] {
                let c = GXGoogle.container(n)
                let seviye: GXGuven = (c == "PROFILE" || c == "DOMAIN_PROFILE") ? .guclu : .zayif
                if let s = n["displayName"] as? String {
                    await rapor.ekle(GXBulgu(modul: ad, tur: .ad, deger: s, kaynak: GXGoogle.kaynak,
                                             guven: seviye, aciklama: "Google adı (" + (c.isEmpty ? "bilinmiyor" : c) + ")"))
                }
            }

            for f in (k["photo"] as? [[String: Any]]) ?? [] {
                guard let u = f["url"] as? String else { continue }
                let varsayilan = (f["isDefault"] as? Bool) == true
                let c = GXGoogle.container(f)
                if varsayilan {
                    await rapor.ekle(GXBulgu(modul: ad, tur: .diger, deger: "Profil fotoğrafı yok (varsayılan harf simgesi)",
                                             kaynak: u, guven: .orta))
                } else {
                    let seviye: GXGuven = (c == "PROFILE" || c == "DOMAIN_PROFILE") ? .guclu : .zayif
                    await rapor.ekle(GXBulgu(modul: ad, tur: .foto, deger: GXGoogle.tamBoyut(u), kaynak: u,
                                             guven: seviye, aciklama: "Google profil fotoğrafı (" + c + ")"))
                }
            }

            for f in (k["coverPhoto"] as? [[String: Any]]) ?? [] {
                guard let u = f["url"] as? String, (f["isDefault"] as? Bool) != true else { continue }
                await rapor.ekle(GXBulgu(modul: ad, tur: .foto, deger: GXGoogle.tamBoyut(u), kaynak: u,
                                         guven: .orta, aciklama: "Google kapak fotoğrafı"))
            }

            for e in (k["email"] as? [[String: Any]]) ?? [] {
                if let s = (e["value"] as? String)?.lowercased(), !GXEposta.ayniKutu(s, eposta) {
                    await rapor.ekle(GXBulgu(modul: ad, tur: .eposta, deger: s, kaynak: GXGoogle.kaynak,
                                             guven: .orta, aciklama: "Profilde görünen ek e-posta"))
                }
            }
        }

        let n = await rapor.bulguSayisi(ad)
        if n == 0 {
            await rapor.durumYaz(ad, .veriYok("yanıt geldi ama okunabilir alan yok"))
        } else {
            await rapor.durumYaz(ad, .bitti(n))
        }
    }
}
