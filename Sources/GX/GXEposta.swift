// Sources/GX/GXEposta.swift
import Foundation
import CryptoKit

// E-posta modülü: normalizasyon, Gravatar, PGP (keys.openpgp.org)

struct GXEposta: GXModul {
    let ad = "E-posta"

    // MARK: - Yardımcılar

    static func kanon(_ e: String) -> String {
        let l = e.lowercased()
        let p = l.split(separator: "@", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
        guard p.count == 2 else { return l }
        if p[1] == "gmail.com" || p[1] == "googlemail.com" {
            let temel = p[0].split(separator: "+", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? p[0]
            return temel.replacingOccurrences(of: ".", with: "") + "@gmail.com"
        }
        return l
    }

    static func ayniKutu(_ a: String, _ b: String) -> Bool {
        kanon(a) == kanon(b)
    }

    static func varyantlar(_ e: String) -> [String] {
        let p = e.split(separator: "@", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
        guard p.count == 2 else { return [e] }
        let yerel = p[0]
        let alan = p[1]
        let artisiz = yerel.split(separator: "+", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? yerel
        var liste: [String] = [e]
        if alan == "gmail.com" || alan == "googlemail.com" {
            let noktasiz = artisiz.replacingOccurrences(of: ".", with: "")
            liste.append(artisiz + "@" + alan)
            liste.append(noktasiz + "@gmail.com")
            liste.append(noktasiz + "@googlemail.com")
        } else if artisiz != yerel {
            liste.append(artisiz + "@" + alan)
        }
        var gorulen = Set<String>()
        var cikti: [String] = []
        for s in liste where !gorulen.contains(s) {
            gorulen.insert(s)
            cikti.append(s)
        }
        return cikti
    }

    private static func sha256(_ s: String) -> String {
        SHA256.hash(data: Data(s.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    private static func md5(_ s: String) -> String {
        Insecure.MD5.hash(data: Data(s.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    private static func kodla(_ s: String) -> String {
        s.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? s
    }

    private static func tarih(_ unix: Double) -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.timeZone = TimeZone(identifier: "UTC")
        f.locale = Locale(identifier: "en_US_POSIX")
        return f.string(from: Date(timeIntervalSince1970: unix))
    }

    private static func algoAdi(_ a: Int) -> String {
        switch a {
        case 1, 2, 3: return "RSA"
        case 16: return "ElGamal"
        case 17: return "DSA"
        case 18: return "ECDH"
        case 19: return "ECDSA"
        case 22: return "EdDSA"
        default: return "algo \(a)"
        }
    }

    private func al(_ adres: String) async -> (Int, Data?) {
        guard let url = URL(string: adres) else { return (-1, nil) }
        var istek = URLRequest(url: url)
        istek.timeoutInterval = 12
        istek.setValue("GX/1.0", forHTTPHeaderField: "User-Agent")
        do {
            let (veri, yanit) = try await URLSession.shared.data(for: istek)
            return ((yanit as? HTTPURLResponse)?.statusCode ?? 0, veri)
        } catch {
            return (-1, nil)
        }
    }

    private func json(_ d: Data?) -> [String: Any]? {
        guard let d = d else { return nil }
        return (try? JSONSerialization.jsonObject(with: d, options: [])) as? [String: Any]
    }

    // MARK: - Çalıştır

    func calistir(_ giris: GXGiris, _ rapor: GXRapor) async {
        guard let eposta = GXGiris.epostaTemizle(giris.eposta) else {
            await rapor.durumYaz(ad, .veriYok("e-posta girilmedi"))
            return
        }
        await rapor.durumYaz(ad, .calisiyor)

        let alan = eposta.split(separator: "@").last.map(String.init) ?? ""
        let yerel = eposta.split(separator: "@").first.map(String.init) ?? ""
        let gmail = (alan == "gmail.com" || alan == "googlemail.com")
        let liste = GXEposta.varyantlar(eposta)
        var hatalar: [String] = []

        // 1) Normalizasyon
        let kanon = GXEposta.kanon(eposta)
        if kanon != eposta {
            await rapor.ekle(GXBulgu(modul: ad, tur: .eposta, deger: kanon,
                                     guven: .guclu,
                                     aciklama: "Kanonik posta kutusu (nokta, +etiket, googlemail yok sayıldı)"))
        }
        if gmail {
            for v in liste where v != eposta && v != kanon {
                await rapor.ekle(GXBulgu(modul: ad, tur: .eposta, deger: v,
                                         guven: .guclu,
                                         aciklama: "Aynı Gmail kutusuna giden eşdeğer adres"))
            }
        }
        let temelAd = yerel.split(separator: "+", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? yerel
        await rapor.ekle(GXBulgu(modul: ad, tur: .kullaniciAdi, deger: temelAd,
                                 guven: .zayif,
                                 aciklama: "Adresin yerel kısmı, başka sitelerde aynı ad kullanılmış olabilir"))
        if let artik = yerel.split(separator: "+", maxSplits: 1, omittingEmptySubsequences: false).dropFirst().first, !artik.isEmpty {
            await rapor.ekle(GXBulgu(modul: ad, tur: .diger, deger: "+etiket: " + artik,
                                     guven: .orta,
                                     aciklama: "Kişi bu adresle bir servise kayıt olmuş olabilir"))
        }

        // 2) Gravatar
        var gravatarDenendi = false
        for v in liste {
            let seviye: GXGuven = GXEposta.ayniKutu(v, eposta) ? .guclu : .zayif
            let sha = GXEposta.sha256(v)
            let md = GXEposta.md5(v)
            let kaynakURL = "https://api.gravatar.com/v3/profiles/" + sha
            var profilVar = false

            let (kod, veri) = await al(kaynakURL)
            if kod == 200, let o = json(veri) {
                profilVar = true
                gravatarDenendi = true
                if let s = o["display_name"] as? String {
                    await rapor.ekle(GXBulgu(modul: ad, tur: .ad, deger: s, kaynak: kaynakURL, guven: seviye, aciklama: "Gravatar görünen ad"))
                }
                let fn = (o["first_name"] as? String) ?? ""
                let ln = (o["last_name"] as? String) ?? ""
                if !fn.isEmpty || !ln.isEmpty {
                    await rapor.ekle(GXBulgu(modul: ad, tur: .ad, deger: (fn + " " + ln).trimmingCharacters(in: .whitespaces), kaynak: kaynakURL, guven: seviye, aciklama: "Gravatar ad soyad"))
                }
                if let s = o["location"] as? String {
                    await rapor.ekle(GXBulgu(modul: ad, tur: .konum, deger: s, kaynak: kaynakURL, guven: seviye, aciklama: "Gravatar profil konumu (kişinin yazdığı)"))
                }
                if let s = o["description"] as? String {
                    await rapor.ekle(GXBulgu(modul: ad, tur: .diger, deger: "Bio: " + s, kaynak: kaynakURL, guven: seviye))
                }
                if let s = o["avatar_url"] as? String {
                    await rapor.ekle(GXBulgu(modul: ad, tur: .foto, deger: s, kaynak: kaynakURL, guven: seviye, aciklama: "Gravatar fotoğrafı"))
                }
                if let s = o["job_title"] as? String, !s.isEmpty {
                    await rapor.ekle(GXBulgu(modul: ad, tur: .diger, deger: "Meslek: " + s, kaynak: kaynakURL, guven: seviye))
                }
                if let s = o["company"] as? String, !s.isEmpty {
                    await rapor.ekle(GXBulgu(modul: ad, tur: .diger, deger: "Şirket: " + s, kaynak: kaynakURL, guven: seviye))
                }
                if let s = o["profile_url"] as? String {
                    await rapor.ekle(GXBulgu(modul: ad, tur: .hesap, deger: s, kaynak: kaynakURL, guven: seviye, aciklama: "Gravatar profil sayfası"))
                }
                if let s = o["registration_date"] as? String {
                    await rapor.ekle(GXBulgu(modul: ad, tur: .tarih, deger: "Gravatar kaydı: " + String(s.prefix(10)), kaynak: kaynakURL, guven: seviye))
                }
                for h in (o["verified_accounts"] as? [[String: Any]]) ?? [] {
                    if (h["is_hidden"] as? Bool) == true { continue }
                    let servis = (h["service_label"] as? String) ?? (h["service_type"] as? String) ?? "hesap"
                    if let u = h["url"] as? String {
                        await rapor.ekle(GXBulgu(modul: ad, tur: .hesap, deger: u, kaynak: kaynakURL, guven: seviye,
                                                 aciklama: "Gravatar'da doğrulanmış hesap (" + servis + ")"))
                        if let son = u.split(separator: "/").last {
                            let kisa = String(son).replacingOccurrences(of: "@", with: "")
                            if !kisa.isEmpty {
                                await rapor.ekle(GXBulgu(modul: ad, tur: .kullaniciAdi, deger: kisa, kaynak: u, guven: seviye,
                                                         aciklama: servis + " kullanıcı adı"))
                            }
                        }
                    }
                }
            } else if kod == 429 {
                hatalar.append("Gravatar hız sınırı")
            } else if kod == -1 {
                hatalar.append("Gravatar bağlantı hatası")
            } else if kod != 404 {
                hatalar.append("Gravatar HTTP \(kod)")
            }
            if kod == 200 || kod == 404 { gravatarDenendi = true }

            // Fotoğraf var mı (profil olmasa da olabilir)
            for h in [sha, md] {
                let adres = "https://gravatar.com/avatar/" + h + "?d=404&s=400"
                let (ak, _) = await al(adres)
                if ak == 200 {
                    await rapor.ekle(GXBulgu(modul: ad, tur: .foto, deger: "https://gravatar.com/avatar/" + h + "?s=400",
                                             kaynak: adres, guven: seviye,
                                             aciklama: profilVar ? "Gravatar fotoğrafı" : "Gravatar fotoğrafı (profil sayfası yok)"))
                    break
                }
            }
        }

        // 3) PGP
        var gorulenParmak = Set<String>()
        var pgpDenendi = false
        for v in liste {
            let seviye: GXGuven = GXEposta.ayniKutu(v, eposta) ? .guclu : .zayif
            let adres = "https://keys.openpgp.org/pks/lookup?op=index&options=mr&search=" + GXEposta.kodla(v)
            let (kod, veri) = await al(adres)
            if kod == 404 { pgpDenendi = true; continue }
            if kod != 200 {
                hatalar.append(kod == -1 ? "PGP bağlantı hatası" : "PGP HTTP \(kod)")
                continue
            }
            pgpDenendi = true
            guard let veri = veri, let metin = String(data: veri, encoding: .utf8), metin.contains("pub:") else { continue }

            var parmak = ""
            var notlar: [String] = []
            var kimlikler: [String] = []
            for satir in metin.split(separator: "\n") {
                let f = satir.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
                if f.first == "pub", f.count >= 7 {
                    parmak = f[1]
                    let algo = GXEposta.algoAdi(Int(f[2]) ?? 0)
                    notlar.append(algo + " " + f[3] + " bit")
                    if let t = Double(f[4]) { notlar.append("oluşturma " + GXEposta.tarih(t)) }
                    if f[6].contains("r") { notlar.append("iptal edilmiş") }
                    if f[6].contains("e") { notlar.append("süresi dolmuş") }
                } else if f.first == "uid", f.count >= 2 {
                    kimlikler.append(f[1].removingPercentEncoding ?? f[1])
                }
            }
            if parmak.isEmpty || gorulenParmak.contains(parmak) { continue }
            gorulenParmak.insert(parmak)

            await rapor.ekle(GXBulgu(modul: ad, tur: .anahtar, deger: parmak, kaynak: adres, guven: seviye,
                                     aciklama: "PGP anahtarı: " + notlar.joined(separator: ", ")))
            for k in kimlikler {
                // "Ad Soyad <adres>" biçimi
                if let a = k.firstIndex(of: "<") {
                    let isim = k[..<a].trimmingCharacters(in: .whitespaces)
                    if !isim.isEmpty {
                        await rapor.ekle(GXBulgu(modul: ad, tur: .ad, deger: isim, kaynak: adres, guven: seviye,
                                                 aciklama: "PGP kimliğinde yazan ad (sahibi e-postayı doğrulamış)"))
                    }
                    if let b = k.firstIndex(of: ">"), a < b {
                        let ep = String(k[k.index(after: a)..<b]).lowercased()
                        if !ep.isEmpty && !GXEposta.ayniKutu(ep, eposta) {
                            await rapor.ekle(GXBulgu(modul: ad, tur: .eposta, deger: ep, kaynak: adres, guven: seviye,
                                                     aciklama: "Aynı PGP anahtarındaki ek e-posta"))
                        }
                    }
                } else if !k.isEmpty {
                    await rapor.ekle(GXBulgu(modul: ad, tur: .kimlik, deger: k, kaynak: adres, guven: seviye,
                                             aciklama: "PGP kimliği"))
                }
            }
        }

        // Durum
        let n = await rapor.bulguSayisi(ad)
        if n == 0 {
            if !hatalar.isEmpty {
                await rapor.durumYaz(ad, .hata(hatalar.joined(separator: ", ")))
            } else if gravatarDenendi || pgpDenendi {
                await rapor.durumYaz(ad, .veriYok("Gravatar ve PGP'de kayıt yok"))
            } else {
                await rapor.durumYaz(ad, .veriYok("kaynaklara ulaşılamadı"))
            }
        } else {
            await rapor.durumYaz(ad, .bitti(n))
        }
    }
}
