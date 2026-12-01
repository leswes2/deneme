import Foundation

private func eqKarar(_ kayitli: Bool, _ kayitliNot: String, _ yokNot: String) -> EQKarar {
    if kayitli { return (.kayitli, kayitliNot) }
    return (.yok, yokNot)
}

private func eqAnlasilamadi(_ y: EQYanit) -> EQKarar {
    return (.bilinmiyor, "Yanıt anlaşılamadı (\(y.kod))")
}

private func eqSizintiOzeti(_ adlar: [String]) -> String {
    let ilk = adlar.prefix(8).joined(separator: ", ")
    let fazla = adlar.count > 8 ? " +\(adlar.count - 8)" : ""
    return "\(adlar.count) sızıntıda bulundu: \(ilk)\(fazla)"
}

enum EQModuller {

    static func uygun(alan: String) -> [EQModul] {
        hepsi.filter { $0.alanlar.isEmpty || $0.alanlar.contains(alan) }
    }

    static let hepsi: [EQModul] = sosyal + teknoloji + hesaplar + sizinti

    // MARK: Sosyal ve eğlence

    static let sosyal: [EQModul] = [

        EQModul(ad: "Gravatar", kategori: "Profil") { e in
            let y = try await EQAg.istek("https://gravatar.com/avatar/\(EQAg.md5(e))?d=404&s=8", koruma: false)
            if y.kod == 200 { return (.kayitli, "Avatar bulundu") }
            if y.kod == 404 { return (.yok, "Avatar yok (hesap olsa da avatarı olmayabilir)") }
            return (.bilinmiyor, "Beklenmeyen kod \(y.kod)")
        },

        EQModul(ad: "Instagram", kategori: "Sosyal") { e in
            let ilk = try await EQAg.istek("https://www.instagram.com/accounts/emailsignup/", koruma: false)
            guard let tok = ilk.cerezler.first(where: { $0.name == "csrftoken" })?.value else {
                return (.bilinmiyor, "Oturum anahtarı alınamadı (\(ilk.kod))")
            }
            let rastgele = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
            let kullanici = "u" + String(rastgele.prefix(10))
            let form = EQAg.formGovde(["email": e, "username": kullanici,
                                       "first_name": "Ali Veli", "opt_into_one_tap": "false"])
            let y = try await EQAg.istek(
                "https://www.instagram.com/api/v1/web/accounts/web_create_ajax/attempt/",
                metot: "POST",
                baslik: ["Content-Type": "application/x-www-form-urlencoded",
                         "X-CSRFToken": tok,
                         "X-Requested-With": "XMLHttpRequest",
                         "X-IG-App-ID": "936619743392459",
                         "Referer": "https://www.instagram.com/accounts/emailsignup/"],
                govde: form)
            guard let j = y.json as? [String: Any] else { return eqAnlasilamadi(y) }
            if let hata = j["errors"] as? [String: Any] {
                if let liste = hata["email"] as? [[String: Any]] {
                    let kodlar = liste.compactMap { $0["code"] as? String }
                    if kodlar.contains("email_is_taken") {
                        return (.kayitli, "E-posta başka hesapta kullanılıyor")
                    }
                    return (.bilinmiyor, "E-posta hatası: " + kodlar.joined(separator: ", "))
                }
                return (.bilinmiyor, "E-posta için hata dönmedi (kesin değil)")
            }
            if let m = j["message"] as? String { throw EQHata.engel("Instagram: " + m) }
            return eqAnlasilamadi(y)
        },

        EQModul(ad: "Pinterest", kategori: "Sosyal") { e in
            let veri: [String: Any] = ["options": ["email": e], "context": [String: String]()]
            guard let g = EQAg.jsonGovde(veri), let s = String(data: g, encoding: .utf8) else {
                throw EQHata.belirsiz("İstek hazırlanamadı")
            }
            let adres = "https://www.pinterest.com/_ngjs/resource/EmailExistsResource/get/?source_url=%2F&data=\(EQAg.kodla(s))"
            let y = try await EQAg.istek(adres, baslik: ["X-Requested-With": "XMLHttpRequest"])
            guard let j = y.json as? [String: Any],
                  let rr = j["resource_response"] as? [String: Any],
                  let b = rr["data"] as? Bool else { return eqAnlasilamadi(y) }
            return eqKarar(b, "E-posta kayıtlı", "Kayıt bulunamadı")
        },

        EQModul(ad: "X (Twitter)", kategori: "Sosyal") { e in
            let y = try await EQAg.istek("https://api.twitter.com/i/users/email_available.json?email=\(EQAg.kodla(e))")
            guard let j = y.json as? [String: Any], let t = j["taken"] as? Bool else {
                return eqAnlasilamadi(y)
            }
            return eqKarar(t, "E-posta kayıtlı", "E-posta kayıtlı değil")
        },

        EQModul(ad: "Plurk", kategori: "Sosyal") { e in
            let y = try await EQAg.istek("https://www.plurk.com/Users/isEmailFound",
                                         metot: "POST",
                                         baslik: ["Content-Type": "application/x-www-form-urlencoded"],
                                         govde: EQAg.formGovde(["email": e]))
            let m = y.metin.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if m == "true" { return (.kayitli, "E-posta kayıtlı") }
            if m == "false" { return (.yok, "E-posta kayıtlı değil") }
            return eqAnlasilamadi(y)
        },

        EQModul(ad: "Imgur", kategori: "Medya") { e in
            _ = try await EQAg.istek("https://imgur.com/register?redirect=%2Fuser", koruma: false)
            let y = try await EQAg.istek("https://imgur.com/signin/ajax_email_available",
                                         metot: "POST",
                                         baslik: ["Content-Type": "application/x-www-form-urlencoded; charset=UTF-8",
                                                  "X-Requested-With": "XMLHttpRequest",
                                                  "Referer": "https://imgur.com/register?redirect=%2Fuser"],
                                         govde: EQAg.formGovde(["email": e]))
            guard let j = y.json as? [String: Any],
                  let d = j["data"] as? [String: Any],
                  let a = d["available"] as? Bool else { return eqAnlasilamadi(y) }
            return eqKarar(!a, "E-posta kayıtlı", "E-posta müsait")
        },

        EQModul(ad: "Spotify", kategori: "Müzik") { e in
            let y = try await EQAg.istek("https://spclient.wg.spotify.com/signup/public/v1/account?validate=1&email=\(EQAg.kodla(e))")
            guard let j = y.json as? [String: Any], let s = j["status"] as? Int else {
                return eqAnlasilamadi(y)
            }
            if s == 20 { return (.kayitli, "E-posta zaten kayıtlı") }
            if s == 1 { return (.yok, "Kayıt için müsait") }
            return (.bilinmiyor, "Durum kodu \(s)")
        },

        EQModul(ad: "Strava", kategori: "Spor") { e in
            let y = try await EQAg.istek("https://www.strava.com/athletes/email_unique?email=\(EQAg.kodla(e))")
            let m = y.metin.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if m == "false" { return (.kayitli, "E-posta kayıtlı") }
            if m == "true" { return (.yok, "E-posta kayıtlı değil") }
            return eqAnlasilamadi(y)
        },

        EQModul(ad: "Duolingo", kategori: "Eğitim") { e in
            let y = try await EQAg.istek("https://www.duolingo.com/2017-06-30/users?email=\(EQAg.kodla(e))")
            guard let j = y.json as? [String: Any], let u = j["users"] as? [Any] else {
                return eqAnlasilamadi(y)
            }
            return eqKarar(!u.isEmpty, "Hesap var", "Hesap yok")
        },

        EQModul(ad: "Chess.com", kategori: "Oyun") { e in
            let y = try await EQAg.istek("https://www.chess.com/callback/email/available?email=\(EQAg.kodla(e))")
            guard let j = y.json as? [String: Any] else { return eqAnlasilamadi(y) }
            if let b = j["isAvailable"] as? Bool { return eqKarar(!b, "E-posta kayıtlı", "E-posta müsait") }
            if let b = j["available"] as? Bool { return eqKarar(!b, "E-posta kayıtlı", "E-posta müsait") }
            return eqAnlasilamadi(y)
        }
    ]

    // MARK: Teknoloji

    static let teknoloji: [EQModul] = [

        EQModul(ad: "Replit", kategori: "Teknoloji") { e in
            let y = try await EQAg.istek("https://replit.com/data/user/exists",
                                         metot: "POST",
                                         baslik: ["Content-Type": "application/json",
                                                  "Origin": "https://replit.com",
                                                  "Referer": "https://replit.com/signup",
                                                  "X-Requested-With": "XMLHttpRequest"],
                                         govde: EQAg.jsonGovde(["email": e]))
            guard let j = y.json as? [String: Any], let b = j["exists"] as? Bool else {
                return eqAnlasilamadi(y)
            }
            return eqKarar(b, "Hesap var", "Hesap yok")
        },

        EQModul(ad: "Firefox Hesabı", kategori: "Teknoloji") { e in
            let y = try await EQAg.istek("https://api.accounts.firefox.com/v1/account/status",
                                         metot: "POST",
                                         baslik: ["Content-Type": "application/json"],
                                         govde: EQAg.jsonGovde(["email": e]))
            guard let j = y.json as? [String: Any], let b = j["exists"] as? Bool else {
                return eqAnlasilamadi(y)
            }
            return eqKarar(b, "Hesap var", "Hesap yok")
        },

        EQModul(ad: "Adobe", kategori: "Teknoloji") { e in
            let y = try await EQAg.istek("https://auth.services.adobe.com/signin/v2/users/accounts",
                                         metot: "POST",
                                         baslik: ["Content-Type": "application/json;charset=utf-8",
                                                  "X-IMS-ClientId": "adobedotcom2",
                                                  "Origin": "https://auth.services.adobe.com",
                                                  "Referer": "https://auth.services.adobe.com/"],
                                         govde: EQAg.jsonGovde(["username": e, "usernameType": "EMAIL"]))
            if let l = y.json as? [Any] {
                if l.isEmpty { return (.bilinmiyor, "Hesap bulunamadı (Adobe yanıtı kesin değil)") }
                return (.kayitli, "Adobe hesabı var")
            }
            return eqAnlasilamadi(y)
        },

        EQModul(ad: "WordPress.com", kategori: "Teknoloji") { e in
            let y = try await EQAg.istek("https://public-api.wordpress.com/rest/v1.1/users/\(EQAg.kodla(e))/auth-options")
            if y.kod == 200 { return (.kayitli, "Hesap var") }
            if y.kod == 404 { return (.yok, "Hesap yok") }
            return (.bilinmiyor, "Beklenmeyen kod \(y.kod)")
        },

        EQModul(ad: "LastPass", kategori: "Teknoloji") { e in
            let y = try await EQAg.istek("https://lastpass.com/create_account.php?check=avail&skipcontent=1&mistype=1&username=\(EQAg.kodla(e))")
            let m = y.metin.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if m == "no" { return (.kayitli, "E-posta kayıtlı") }
            if m == "ok" { return (.yok, "E-posta müsait") }
            return eqAnlasilamadi(y)
        }
    ]

    // MARK: Ana hesaplar

    static let hesaplar: [EQModul] = [

        EQModul(ad: "Microsoft (iş/okul)", kategori: "Hesap") { e in
            let y = try await EQAg.istek("https://login.microsoftonline.com/common/GetCredentialType?mkt=en-US",
                                         metot: "POST",
                                         baslik: ["Content-Type": "application/json"],
                                         govde: EQAg.jsonGovde(["Username": e]))
            guard let j = y.json as? [String: Any] else { return eqAnlasilamadi(y) }
            if let t = j["ThrottleStatus"] as? Int, t == 1 { throw EQHata.engel("Microsoft hız sınırı") }
            guard let r = j["IfExistsResult"] as? Int else { return (.bilinmiyor, "Sonuç alanı yok") }
            switch r {
            case 0: return (.kayitli, "Microsoft/Entra hesabı var")
            case 5, 6: return (.kayitli, "Başka kimlik sağlayıcıda hesap var")
            case 1: return (.yok, "Microsoft iş/okul hesabı yok")
            default: return (.bilinmiyor, "Sonuç kodu \(r)")
            }
        },

        EQModul(ad: "Microsoft (kişisel)", kategori: "Hesap") { e in
            let uaid = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
            let g: [String: Any] = ["username": e, "uaid": uaid, "isOtherIdpSupported": false,
                                    "checkPhones": false, "isSignup": false]
            let y = try await EQAg.istek("https://login.live.com/GetCredentialType.srf",
                                         metot: "POST",
                                         baslik: ["Content-Type": "application/json"],
                                         govde: EQAg.jsonGovde(g))
            guard let j = y.json as? [String: Any] else { return eqAnlasilamadi(y) }
            if let t = j["ThrottleStatus"] as? Int, t == 1 { throw EQHata.engel("Microsoft hız sınırı") }
            guard let r = j["IfExistsResult"] as? Int else { return (.bilinmiyor, "Sonuç alanı yok") }
            switch r {
            case 0: return (.kayitli, "Microsoft kişisel hesabı var")
            case 1: return (.yok, "Microsoft kişisel hesabı yok")
            default: return (.bilinmiyor, "Sonuç kodu \(r)")
            }
        },

        EQModul(ad: "Gmail (hesap çerezi)", kategori: "Hesap",
                alanlar: ["gmail.com", "googlemail.com"]) { e in
            let y = try await EQAg.istek("https://mail.google.com/mail/gxlu?email=\(EQAg.kodla(e))", koruma: false)
            let c = y.basliklar["set-cookie"] ?? ""
            if c.contains("COMPASS") { return (.kayitli, "Google hesap çerezi döndü") }
            return (.bilinmiyor, "Çerez gelmedi (hesap yok veya yöntem artık çalışmıyor)")
        }
    ]

    // MARK: Sızıntı

    static let sizinti: [EQModul] = [

        EQModul(ad: "Sızıntılar (XposedOrNot)", kategori: "Sızıntı") { e in
            let y = try await EQAg.istek("https://api.xposedornot.com/v1/check-email/\(EQAg.kodla(e))")
            if y.kod == 404 { return (.yok, "Bilinen sızıntıda yok") }
            guard y.kod == 200, let j = y.json as? [String: Any] else { return eqAnlasilamadi(y) }
            var adlar: [String] = []
            if let b = j["breaches"] as? [[Any]] {
                for grup in b {
                    for x in grup {
                        if let s = x as? String { adlar.append(s) }
                    }
                }
            } else if let b = j["breaches"] as? [String] {
                adlar = b
            }
            if adlar.isEmpty { return (.bilinmiyor, "Sızıntı listesi okunamadı") }
            return (.kayitli, eqSizintiOzeti(adlar))
        }
    ]

    // MARK: HIBP (anahtar girilirse)

    static func hibp(anahtar: String) -> EQModul {
        EQModul(ad: "Sızıntılar (HIBP)", kategori: "Sızıntı") { e in
            let y = try await EQAg.istek("https://haveibeenpwned.com/api/v3/breachedaccount/\(EQAg.kodla(e))?truncateResponse=true",
                                         baslik: ["hibp-api-key": anahtar, "user-agent": "DarkTools"])
            if y.kod == 401 { throw EQHata.engel("HIBP anahtarı geçersiz") }
            if y.kod == 404 { return (.yok, "Bilinen sızıntıda yok") }
            if y.kod == 200 {
                guard let liste = y.json as? [[String: Any]] else { return (.bilinmiyor, "Yanıt anlaşılamadı") }
                let adlar = liste.compactMap { $0["Name"] as? String }
                if adlar.isEmpty { return (.bilinmiyor, "Sızıntı listesi okunamadı") }
                return (.kayitli, eqSizintiOzeti(adlar))
            }
            return (.bilinmiyor, "Beklenmeyen kod \(y.kod)")
        }
    }
}
