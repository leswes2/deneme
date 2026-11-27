// Sources/Saber/SBBildirim.swift
import Foundation
import UserNotifications

enum SBBildirim {
    /// Bir sonraki 08:00 için "dün şunları öğrendim" bildirimini kurar.
    @MainActor
    static func planla() {
        let cal = Calendar.current
        let simdi = Date()
        guard let sonraki = cal.nextDate(after: simdi,
                                         matching: DateComponents(hour: 8, minute: 0),
                                         matchingPolicy: .nextTime) else { return }
        let bitis = cal.startOfDay(for: sonraki)
        guard let bas = cal.date(byAdding: .day, value: -1, to: bitis) else { return }
        let a = Int(bas.timeIntervalSince1970)
        let b = Int(bitis.timeIntervalSince1970)

        let v = SBVeri.shared
        let sayfa = v.sayi("SELECT COUNT(*) FROM sayfa WHERE zaman >= \(a) AND zaman < \(b)")
        let olgu = v.sayi("SELECT COUNT(*) FROM olgu WHERE zaman >= \(a) AND zaman < \(b)")
        let ornek = v.sor("SELECT metin FROM olgu WHERE zaman >= \(a) AND zaman < \(b) ORDER BY onem DESC LIMIT 2")

        var govde = ""
        if sayfa == 0 && olgu == 0 {
            govde = "veri yok (dün uygulama kapalıydı)"
        } else {
            govde = "\(sayfa) sayfa okudum, \(olgu) olgu öğrendim."
            for o in ornek {
                govde += "\n• " + String(o.s("metin").prefix(90))
            }
        }
        let metin = govde
        let bilesen = cal.dateComponents([.year, .month, .day, .hour, .minute], from: sonraki)

        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { verildi, _ in
            guard verildi else { return }
            let icerik = UNMutableNotificationContent()
            icerik.title = "Saber: dün şunları öğrendim"
            icerik.body = metin
            icerik.sound = .default
            let tetik = UNCalendarNotificationTrigger(dateMatching: bilesen, repeats: false)
            let istek = UNNotificationRequest(identifier: "saber.gunluk", content: icerik, trigger: tetik)
            let merkez = UNUserNotificationCenter.current()
            merkez.removePendingNotificationRequests(withIdentifiers: ["saber.gunluk"])
            merkez.add(istek)
        }
    }
}
