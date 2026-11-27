// Sources/Saber/SBHatirlat.swift
import Foundation
import UserNotifications

enum SBHatirlat {

    private static let tr = Locale(identifier: "tr_TR")

    private static func bul(_ desen: String, _ s: String) -> NSTextCheckingResult? {
        guard let re = try? NSRegularExpression(pattern: desen) else { return nil }
        return re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s))
    }

    private static func parca(_ r: NSTextCheckingResult, _ i: Int, _ s: String) -> String? {
        guard i < r.numberOfRanges, let g = Range(r.range(at: i), in: s) else { return nil }
        return String(s[g])
    }

    /// Hatırlatma isteği değilse nil döner.
    static func kur(_ m: String) -> String? {
        let low = m.lowercased(with: tr)
        let anahtar = ["anımsat", "hatırlat", "animsat", "hatirlat"]
        if !anahtar.contains(where: { low.contains($0) }) { return nil }

        let ornek = "veri yok (zaman anlaşılmadı; örnek: yarın 15:00'te anımsat toplantı)"
        let cal = Calendar.current
        let simdi = Date()
        var hedef: Date? = nil
        var silinecek: [String] = []

        // "10 dakika sonra", "2 saat sonra"
        if let r = bul("(\\d+)\\s*(dakika|dk|saat)\\s*sonra", low),
           let sayiS = parca(r, 1, low), let sayi = Double(sayiS),
           let birim = parca(r, 2, low), let tam = parca(r, 0, low) {
            let sn = birim == "saat" ? sayi * 3600 : sayi * 60
            hedef = simdi.addingTimeInterval(sn)
            silinecek.append(tam)
        } else {
            var gun = 0
            var gunVar = false
            if low.contains("yarın") { gun = 1; gunVar = true }
            if low.contains("öbür gün") || low.contains("ertesi") { gun = 2; gunVar = true }
            if low.contains("bugün") { gunVar = true }

            var saat: Int? = nil
            var dak = 0
            if let r = bul("(\\d{1,2})[:.](\\d{2})", low),
               let a = parca(r, 1, low), let b = parca(r, 2, low), let tam = parca(r, 0, low) {
                saat = Int(a); dak = Int(b) ?? 0
                silinecek.append(tam)
            } else if let r = bul("saat\\s*(\\d{1,2})", low),
                      let a = parca(r, 1, low), let tam = parca(r, 0, low) {
                saat = Int(a); dak = 0
                silinecek.append(tam)
            }
            guard let sa = saat, sa >= 0, sa <= 23, dak >= 0, dak <= 59 else { return ornek }

            var bilesen = cal.dateComponents([.year, .month, .day], from: simdi)
            bilesen.hour = sa
            bilesen.minute = dak
            bilesen.second = 0
            guard var d = cal.date(from: bilesen) else { return ornek }
            if gun > 0, let e = cal.date(byAdding: .day, value: gun, to: d) { d = e }
            if !gunVar && d <= simdi, let e = cal.date(byAdding: .day, value: 1, to: d) { d = e }
            if d <= simdi { return "veri yok (bu zaman geçmişte kaldı)" }
            hedef = d
        }

        guard let zaman = hedef else { return ornek }

        // Metni ayıkla
        var govde = low
        for s in silinecek { govde = govde.replacingOccurrences(of: s, with: " ") }
        let durak: Set<String> = ["yarın", "bugün", "anımsat", "hatırlat", "animsat", "hatirlat",
                                  "anımsatır", "hatırlatır", "mısın", "misin", "te", "ta", "de", "da",
                                  "saat", "sonra", "öbür", "ertesi", "gün", "bana", "lütfen"]
        let kelimeler = govde.split(whereSeparator: { !($0.isLetter || $0.isNumber) })
            .map { String($0) }
            .filter { !durak.contains($0) }
        let metin = kelimeler.isEmpty ? "Hatırlatma" : kelimeler.joined(separator: " ")

        planla(metin: metin, zaman: zaman)

        let f = DateFormatter()
        f.locale = tr
        f.dateFormat = "d MMMM HH:mm"
        return "Tamam, \(f.string(from: zaman)) için kurdum: \(metin). Bildirim izni kapalıysa çıkmaz."
    }

    private static func planla(metin: String, zaman: Date) {
        let merkez = UNUserNotificationCenter.current()
        merkez.requestAuthorization(options: [.alert, .sound]) { ok, _ in
            if !ok { return }
            let icerik = UNMutableNotificationContent()
            icerik.title = "Saber: hatırlatma"
            icerik.body = metin
            icerik.sound = .default
            let sn = max(1, zaman.timeIntervalSinceNow)
            let tetik = UNTimeIntervalNotificationTrigger(timeInterval: sn, repeats: false)
            let istek = UNNotificationRequest(identifier: "sb_hat_" + UUID().uuidString,
                                              content: icerik, trigger: tetik)
            merkez.add(istek, withCompletionHandler: nil)
        }
    }
}
