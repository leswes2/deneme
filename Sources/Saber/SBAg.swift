// Sources/Saber/SBAg.swift
import Foundation

struct SBAgHata: Error { let sebep: String }

struct SBIndirme {
    let url: URL
    let veri: Data
    let tur: String
}

struct SBSayfaVeri {
    var url: URL
    var baslik: String
    var metin: String
    var linkler: [URL]
    var dil: String
}

struct SBAramaSonuc {
    var baslik: String
    var url: String
    var ozet: String
    var kaynak: String
}

struct SBBeslemeOge {
    var baslik: String = ""
    var link: String = ""
    var ozet: String = ""
    var tarih: String = ""
}

// Yönlendirmeleri tek tek denetler
final class SBYonlendirme: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    let yasakli: [String]
    var sayac = 0
    var engel: String?

    init(yasakli: [String]) { self.yasakli = yasakli }

    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest,
                    completionHandler: @escaping (URLRequest?) -> Void) {
        sayac += 1
        guard sayac <= 5, let u = request.url else {
            engel = "çok fazla yönlendirme"
            completionHandler(nil)
            return
        }
        if let sebep = SBAg.guvenlikSebebi(u, yasakli: yasakli) {
            engel = "yönlendirme engellendi: " + sebep
            completionHandler(nil)
            return
        }
        completionHandler(request)
    }
}

enum SBAg {
    static let ajan = "SaberBot/1.0 (kisisel asistan)"

    // MARK: Güvenlik

    static func guvenlikSebebi(_ url: URL, yasakli: [String]) -> String? {
        guard let sema = url.scheme?.lowercased(), sema == "http" || sema == "https" else {
            return "yalnız http/https izinli"
        }
        guard let h = url.host?.lowercased(), !h.isEmpty else { return "alan adı yok" }
        if let p = url.port, p != 80 && p != 443 { return "port izinli değil" }
        if h == "localhost" || h.hasSuffix(".local") || h.hasSuffix(".internal") || h.hasSuffix(".localdomain") {
            return "yerel adres"
        }
        for y in yasakli {
            let k = y.lowercased().trimmingCharacters(in: .whitespaces)
            if k.isEmpty { continue }
            if h == k || h.hasSuffix("." + k) { return "yasaklı alan" }
        }
        guard let liste = adresler(h), !liste.isEmpty else { return "alan adı çözülemedi" }
        for a in liste {
            if ozelMi(a.0, a.1) { return "özel ağ adresi (SSRF engeli)" }
        }
        return nil
    }

    static func adresler(_ host: String) -> [(Int32, [UInt8])]? {
        var ipucu = addrinfo()
        ipucu.ai_family = AF_UNSPEC
        ipucu.ai_socktype = SOCK_STREAM
        var sonuc: UnsafeMutablePointer<addrinfo>?
        guard getaddrinfo(host, nil, &ipucu, &sonuc) == 0, let ilk = sonuc else { return nil }
        defer { freeaddrinfo(sonuc) }
        var liste: [(Int32, [UInt8])] = []
        var p: UnsafeMutablePointer<addrinfo>? = ilk
        while let a = p {
            if a.pointee.ai_family == AF_INET {
                a.pointee.ai_addr.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { s in
                    var ip = s.pointee.sin_addr
                    let b = withUnsafeBytes(of: &ip) { Array($0) }
                    liste.append((AF_INET, b))
                }
            } else if a.pointee.ai_family == AF_INET6 {
                a.pointee.ai_addr.withMemoryRebound(to: sockaddr_in6.self, capacity: 1) { s in
                    var ip = s.pointee.sin6_addr
                    let b = withUnsafeBytes(of: &ip) { Array($0) }
                    liste.append((AF_INET6, b))
                }
            }
            p = a.pointee.ai_next
        }
        return liste
    }

    static func ozelMi(_ aile: Int32, _ b: [UInt8]) -> Bool {
        if aile == AF_INET && b.count == 4 { return ozelV4(b) }
        if aile == AF_INET6 && b.count == 16 {
            if b.allSatisfy({ x in x == 0 }) { return true }
            if b[0..<15].allSatisfy({ x in x == 0 }) && b[15] == 1 { return true }
            if b[0] == 0xfe && (b[1] & 0xc0) == 0x80 { return true }
            if (b[0] & 0xfe) == 0xfc { return true }
            if b[0] == 0xff { return true }
            if b[0..<10].allSatisfy({ x in x == 0 }) && b[10] == 0xff && b[11] == 0xff {
                return ozelV4(Array(b[12..<16]))
            }
            return false
        }
        return true
    }

    static func ozelV4(_ b: [UInt8]) -> Bool {
        let a = b[0], c = b[1]
        if a == 0 || a == 10 || a == 127 { return true }
        if a == 169 && c == 254 { return true }
        if a == 172 && c >= 16 && c <= 31 { return true }
        if a == 192 && c == 168 { return true }
        if a == 100 && c >= 64 && c <= 127 { return true }
        if a >= 224 { return true }
        return false
    }

    // MARK: İndirme

    static func indir(_ url: URL, yasakli: [String], azamiBayt: Int = 2_000_000) async throws -> SBIndirme {
        if let sebep = guvenlikSebebi(url, yasakli: yasakli) { throw SBAgHata(sebep: sebep) }
        var istek = URLRequest(url: url)
        istek.timeoutInterval = 20
        istek.setValue(ajan, forHTTPHeaderField: "User-Agent")
        istek.setValue("tr,en;q=0.7", forHTTPHeaderField: "Accept-Language")
        let ayar = URLSessionConfiguration.ephemeral
        ayar.timeoutIntervalForRequest = 20
        ayar.timeoutIntervalForResource = 40
        let oturum = URLSession(configuration: ayar)
        let koruma = SBYonlendirme(yasakli: yasakli)
        defer { oturum.finishTasksAndInvalidate() }
        do {
            let (bayt, yanit) = try await oturum.bytes(for: istek, delegate: koruma)
            if let e = koruma.engel { throw SBAgHata(sebep: e) }
            guard let http = yanit as? HTTPURLResponse else { throw SBAgHata(sebep: "geçersiz yanıt") }
            guard (200..<300).contains(http.statusCode) else {
                throw SBAgHata(sebep: "HTTP \(http.statusCode)")
            }
            let tur = (http.value(forHTTPHeaderField: "Content-Type") ?? "").lowercased()
            let izinli = tur.isEmpty || tur.contains("text") || tur.contains("html") || tur.contains("xml") || tur.contains("json")
            if !izinli { throw SBAgHata(sebep: "içerik türü desteklenmiyor") }
            var veri = Data()
            for try await b in bayt {
                veri.append(b)
                if veri.count >= azamiBayt { break }
            }
            return SBIndirme(url: http.url ?? url, veri: veri, tur: tur)
        } catch let h as SBAgHata {
            throw h
        } catch {
            if let e = koruma.engel { throw SBAgHata(sebep: e) }
            throw SBAgHata(sebep: "ağ hatası")
        }
    }

    static func metneCevir(_ veri: Data, tur: String) -> String {
        var kod: String.Encoding?
        if let r = tur.range(of: "charset=") {
            let ad = String(tur[r.upperBound...]).trimmingCharacters(in: CharacterSet(charactersIn: " \"';"))
            if ad == "iso-8859-9" || ad == "windows-1254" { kod = .windowsCP1254 }
            else if ad == "iso-8859-1" { kod = .isoLatin1 }
        }
        if let k = kod, let s = String(data: veri, encoding: k) { return s }
        if let s = String(data: veri, encoding: .utf8) { return s }
        if veri.count > 3, let s = String(data: veri.dropLast(3), encoding: .utf8) { return s }
        return String(data: veri, encoding: .windowsCP1254) ?? String(decoding: veri, as: UTF8.self)
    }

    static func sayfaGetir(_ url: URL, yasakli: [String], robotsUyar: Bool = true) async throws -> SBSayfaVeri {
        if robotsUyar {
            let izin = await SBRobots.shared.izinVar(url, yasakli: yasakli)
            if !izin { throw SBAgHata(sebep: "robots.txt izin vermiyor") }
        }
        let r = try await indir(url, yasakli: yasakli)
        let html = metneCevir(r.veri, tur: r.tur)
        return SBHtml.ayristir(html, taban: r.url)
    }

    static func beslemeGetir(_ url: URL, yasakli: [String]) async throws -> [SBBeslemeOge] {
        let izin = await SBRobots.shared.izinVar(url, yasakli: yasakli)
        if !izin { throw SBAgHata(sebep: "robots.txt izin vermiyor") }
        let r = try await indir(url, yasakli: yasakli)
        let ogeler = SBRSS.ayristir(r.veri)
        if ogeler.isEmpty { throw SBAgHata(sebep: "besleme boş veya çözülemedi") }
        return ogeler
    }

    // MARK: Web arama

    static func ara(_ sorgu: String, yasakli: [String]) async -> (sonuclar: [SBAramaSonuc], sebep: String?) {
        var tum: [SBAramaSonuc] = []
        var hatalar: [String] = []
        do {
            tum += try await vikipediAra(sorgu, yasakli: yasakli)
        } catch let h as SBAgHata {
            hatalar.append("Vikipedi: " + h.sebep)
        } catch {
            hatalar.append("Vikipedi: hata")
        }
        do {
            tum += try await ddgAra(sorgu, yasakli: yasakli)
        } catch let h as SBAgHata {
            hatalar.append("DuckDuckGo: " + h.sebep)
        } catch {
            hatalar.append("DuckDuckGo: hata")
        }
        if tum.isEmpty && hatalar.isEmpty { hatalar.append("sonuç bulunamadı") }
        return (tum, hatalar.isEmpty ? nil : hatalar.joined(separator: "; "))
    }

    static func vikipediAra(_ sorgu: String, yasakli: [String]) async throws -> [SBAramaSonuc] {
        var b = URLComponents(string: "https://tr.wikipedia.org/w/api.php")!
        b.queryItems = [
            URLQueryItem(name: "action", value: "opensearch"),
            URLQueryItem(name: "search", value: sorgu),
            URLQueryItem(name: "limit", value: "5"),
            URLQueryItem(name: "format", value: "json")
        ]
        guard let u = b.url else { throw SBAgHata(sebep: "geçersiz adres") }
        let r = try await indir(u, yasakli: yasakli, azamiBayt: 300_000)
        guard let j = try? JSONSerialization.jsonObject(with: r.veri) as? [Any], j.count >= 4,
              let basliklar = j[1] as? [String],
              let ozetler = j[2] as? [String],
              let adresler = j[3] as? [String] else {
            throw SBAgHata(sebep: "yanıt çözülemedi")
        }
        var cikti: [SBAramaSonuc] = []
        for i in 0..<basliklar.count where i < adresler.count {
            let oz = i < ozetler.count ? ozetler[i] : ""
            cikti.append(SBAramaSonuc(baslik: basliklar[i], url: adresler[i], ozet: oz, kaynak: "Vikipedi"))
        }
        return cikti
    }

    static func ddgAra(_ sorgu: String, yasakli: [String]) async throws -> [SBAramaSonuc] {
        var b = URLComponents(string: "https://html.duckduckgo.com/html/")!
        b.queryItems = [URLQueryItem(name: "q", value: sorgu)]
        guard let u = b.url else { throw SBAgHata(sebep: "geçersiz adres") }
        let r = try await indir(u, yasakli: yasakli, azamiBayt: 800_000)
        let html = metneCevir(r.veri, tur: r.tur)
        let baglar = SBHtml.eslesmeler("<a[^>]*class=\"result__a\"[^>]*href=\"([^\"]+)\"[^>]*>(.*?)</a>", html)
        let ozetler = SBHtml.eslesmeler("class=\"result__snippet\"[^>]*>(.*?)</a>", html)
        if baglar.isEmpty { throw SBAgHata(sebep: "sonuç ayrıştırılamadı (engellenmiş olabilir)") }
        var cikti: [SBAramaSonuc] = []
        for (i, m) in baglar.enumerated() {
            if cikti.count >= 6 { break }
            guard let adres = ddgAdres(m[1]) else { continue }
            let baslik = SBHtml.duzMetin(m[2])
            let oz = i < ozetler.count ? SBHtml.duzMetin(ozetler[i][1]) : ""
            cikti.append(SBAramaSonuc(baslik: baslik, url: adres, ozet: oz, kaynak: "DuckDuckGo"))
        }
        return cikti
    }

    static func ddgAdres(_ ham: String) -> String? {
        var s = SBHtml.varlikCoz(ham)
        if s.hasPrefix("//") { s = "https:" + s }
        if let bil = URLComponents(string: s),
           let v = bil.queryItems?.first(where: { q in q.name == "uddg" })?.value {
            return v
        }
        return s.hasPrefix("http") ? s : nil
    }
}

// MARK: robots.txt

actor SBRobots {
    static let shared = SBRobots()
    private var onbellek: [String: (izin: [String], yasak: [String], zaman: Date)] = [:]

    func izinVar(_ url: URL, yasakli: [String]) async -> Bool {
        guard let host = url.host?.lowercased(), let sema = url.scheme else { return false }
        let anahtar = sema + "://" + host
        var kayit = onbellek[anahtar]
        if kayit == nil || Date().timeIntervalSince(kayit!.zaman) > 6 * 3600 {
            var izin: [String] = []
            var yasak: [String] = []
            if let rurl = URL(string: anahtar + "/robots.txt"),
               let r = try? await SBAg.indir(rurl, yasakli: yasakli, azamiBayt: 300_000) {
                let metin = SBAg.metneCevir(r.veri, tur: r.tur)
                let k = SBRobots.coz(metin)
                izin = k.izin
                yasak = k.yasak
            }
            kayit = (izin, yasak, Date())
            onbellek[anahtar] = kayit
        }
        var yol = url.path.isEmpty ? "/" : url.path
        if let q = url.query { yol += "?" + q }
        var enUzunYasak = -1
        var enUzunIzin = -1
        for y in kayit!.yasak where yol.hasPrefix(y) { enUzunYasak = max(enUzunYasak, y.count) }
        for i in kayit!.izin where yol.hasPrefix(i) { enUzunIzin = max(enUzunIzin, i.count) }
        if enUzunYasak < 0 { return true }
        return enUzunIzin >= enUzunYasak
    }

    static func coz(_ metin: String) -> (izin: [String], yasak: [String]) {
        var gruplar: [String: (izin: [String], yasak: [String])] = [:]
        var ajanlar: [String] = []
        var oncekiAjan = false
        for ham in metin.components(separatedBy: .newlines) {
            var satir = ham
            if let d = satir.firstIndex(of: "#") { satir = String(satir[..<d]) }
            satir = satir.trimmingCharacters(in: .whitespaces)
            guard let ik = satir.firstIndex(of: ":") else { continue }
            let ad = satir[..<ik].lowercased().trimmingCharacters(in: .whitespaces)
            var deger = String(satir[satir.index(after: ik)...]).trimmingCharacters(in: .whitespaces)
            if ad == "user-agent" {
                if !oncekiAjan { ajanlar = [] }
                ajanlar.append(deger.lowercased())
                oncekiAjan = true
                continue
            }
            oncekiAjan = false
            if ad == "disallow" || ad == "allow" {
                if deger.isEmpty { continue }
                if deger.hasSuffix("$") { deger.removeLast() }
                if let y = deger.firstIndex(of: "*") { deger = String(deger[..<y]) }
                if deger.isEmpty { continue }
                for a in ajanlar {
                    var g = gruplar[a] ?? ([], [])
                    if ad == "allow" { g.izin.append(deger) } else { g.yasak.append(deger) }
                    gruplar[a] = g
                }
            }
        }
        if let g = gruplar["saber"] ?? gruplar["saberbot"] { return g }
        if let g = gruplar["*"] { return g }
        return ([], [])
    }
}

// MARK: HTML ayrıştırıcı (paketsiz)

enum SBHtml {
    static func eslesmeler(_ desen: String, _ metin: String) -> [[String]] {
        guard let re = try? NSRegularExpression(pattern: desen, options: [.caseInsensitive, .dotMatchesLineSeparators]) else { return [] }
        let ns = metin as NSString
        let bulunan = re.matches(in: metin, range: NSRange(location: 0, length: ns.length))
        return bulunan.map { m in
            (0..<m.numberOfRanges).map { i in
                let r = m.range(at: i)
                return r.location == NSNotFound ? "" : ns.substring(with: r)
            }
        }
    }

    static func degistir(_ desen: String, _ metin: String, _ yerine: String) -> String {
        guard let re = try? NSRegularExpression(pattern: desen, options: [.caseInsensitive, .dotMatchesLineSeparators]) else { return metin }
        let n = (metin as NSString).length
        return re.stringByReplacingMatches(in: metin, range: NSRange(location: 0, length: n), withTemplate: yerine)
    }

    static func varlikCoz(_ s: String) -> String {
        guard s.contains("&") else { return s }
        var c = s
        let tablo: [(String, String)] = [("&nbsp;", " "), ("&quot;", "\""), ("&apos;", "'"), ("&lt;", "<"), ("&gt;", ">")]
        for t in tablo { c = c.replacingOccurrences(of: t.0, with: t.1) }
        for m in eslesmeler("&#(x?)([0-9a-fA-F]+);", c) {
            let sayi: UInt32? = m[1].isEmpty ? UInt32(m[2]) : UInt32(m[2], radix: 16)
            if let n = sayi, let u = Unicode.Scalar(n) {
                c = c.replacingOccurrences(of: m[0], with: String(Character(u)))
            }
        }
        return c.replacingOccurrences(of: "&amp;", with: "&")
    }

    static func duzMetin(_ html: String) -> String {
        var t = degistir("<[^>]+>", html, " ")
        t = varlikCoz(t)
        t = degistir("\\s+", t, " ")
        return t.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func ayristir(_ html: String, taban: URL) -> SBSayfaVeri {
        var baslik = ""
        if let m = eslesmeler("<title[^>]*>(.*?)</title>", html).first {
            baslik = duzMetin(m[1])
        }
        var dil = ""
        if let m = eslesmeler("<html[^>]*lang=[\"']?([a-zA-Z-]+)", html).first {
            dil = m[1].lowercased()
        }
        var g = degistir("<!--.*?-->", html, " ")
        g = degistir("<(script|style|noscript|svg|template)[^>]*>.*?</\\1>", g, " ")

        var linkler: [URL] = []
        var gorulen = Set<String>()
        for m in eslesmeler("<a\\s[^>]*href=[\"']([^\"']+)[\"']", g) {
            if linkler.count >= 200 { break }
            let ham = varlikCoz(m[1]).trimmingCharacters(in: .whitespaces)
            if ham.hasPrefix("#") || ham.lowercased().hasPrefix("javascript:") || ham.lowercased().hasPrefix("mailto:") { continue }
            guard let hedef = URL(string: ham, relativeTo: taban)?.absoluteURL,
                  var bil = URLComponents(url: hedef, resolvingAgainstBaseURL: true) else { continue }
            bil.fragment = nil
            guard let son = bil.url, let sema = son.scheme?.lowercased(), sema == "http" || sema == "https" else { continue }
            if gorulen.insert(son.absoluteString).inserted { linkler.append(son) }
        }

        var t = degistir("</(p|div|li|h[1-6]|tr|section|article|blockquote)>", g, "\n")
        t = degistir("<br\\s*/?>", t, "\n")
        t = degistir("<[^>]+>", t, " ")
        t = varlikCoz(t)
        t = degistir("[ \\t\\u{00A0}]+", t, " ")
        let satirlar = t.components(separatedBy: .newlines)
            .map { s in s.trimmingCharacters(in: .whitespaces) }
            .filter { s in !s.isEmpty }
        var metin = satirlar.joined(separator: "\n")
        if metin.count > 100_000 { metin = String(metin.prefix(100_000)) }
        return SBSayfaVeri(url: taban, baslik: baslik, metin: metin, linkler: linkler, dil: dil)
    }
}

// MARK: RSS / Atom

final class SBRSS: NSObject, XMLParserDelegate {
    var ogeler: [SBBeslemeOge] = []
    private var mevcut: SBBeslemeOge?
    private var tampon = ""

    static func ayristir(_ veri: Data) -> [SBBeslemeOge] {
        let p = XMLParser(data: veri)
        let d = SBRSS()
        p.delegate = d
        p.shouldResolveExternalEntities = false
        p.parse()
        return d.ogeler
    }

    func parser(_ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
                qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]) {
        let n = elementName.lowercased()
        if n == "item" || n == "entry" {
            mevcut = SBBeslemeOge()
        } else if mevcut != nil, n == "link", let h = attributeDict["href"],
                  (attributeDict["rel"] ?? "alternate") == "alternate" {
            mevcut?.link = h
        }
        tampon = ""
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        tampon += string
    }

    func parser(_ parser: XMLParser, foundCDATA CDATABlock: Data) {
        tampon += String(data: CDATABlock, encoding: .utf8) ?? ""
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?, qualifiedName qName: String?) {
        let n = elementName.lowercased()
        let t = tampon.trimmingCharacters(in: .whitespacesAndNewlines)
        tampon = ""
        if n == "item" || n == "entry" {
            if let o = mevcut, !o.link.isEmpty || !o.baslik.isEmpty {
                var k = o
                k.ozet = SBHtml.duzMetin(k.ozet)
                if k.ozet.count > 1500 { k.ozet = String(k.ozet.prefix(1500)) }
                ogeler.append(k)
            }
            mevcut = nil
            return
        }
        guard mevcut != nil else { return }
        switch n {
        case "title":
            if mevcut?.baslik.isEmpty == true { mevcut?.baslik = SBHtml.duzMetin(t) }
        case "link":
            if !t.isEmpty { mevcut?.link = t }
        case "description", "summary", "content", "content:encoded":
            if mevcut?.ozet.isEmpty == true || n == "content:encoded" { mevcut?.ozet = t }
        case "pubdate", "updated", "published", "dc:date":
            if mevcut?.tarih.isEmpty == true { mevcut?.tarih = t }
        default:
            break
        }
    }
}
