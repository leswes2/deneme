// Sources/DarkExifVeri.swift
import Foundation

struct XVSemt: Hashable {
    let ad: String
    let lat: Double
    let lon: Double
}

struct XVSehir {
    let ad: String
    let tz: String
    let alt: Double
    let semtler: [XVSemt]

    /// veri: "Ad:enlem,boylam;Ad:enlem,boylam"
    init(_ ad: String, _ tz: String, _ alt: Double, _ veri: String) {
        self.ad = ad
        self.tz = tz
        self.alt = alt
        self.semtler = veri.split(separator: ";").compactMap { parca -> XVSemt? in
            let a = parca.split(separator: ":")
            guard a.count == 2 else { return nil }
            let k = a[1].split(separator: ",")
            guard k.count == 2, let lat = Double(k[0]), let lon = Double(k[1]) else { return nil }
            return XVSemt(ad: String(a[0]), lat: lat, lon: lon)
        }
    }
}

struct XVUlke {
    let ad: String
    let sehirler: [XVSehir]
}

struct XVCihaz {
    let make: String
    let model: String
    let software: String
    let lens: String
    let focal: Double
    let focal35: Int
    let fN: Double
    let iso: Int
    let yil: Int
    let ay: Int

    init(_ make: String, _ model: String, _ software: String, _ lens: String,
         _ focal: Double, _ focal35: Int, _ fN: Double, _ iso: Int, _ yil: Int, _ ay: Int) {
        self.make = make
        self.model = model
        self.software = software
        self.lens = lens
        self.focal = focal
        self.focal35 = focal35
        self.fN = fN
        self.iso = iso
        self.yil = yil
        self.ay = ay
    }
}

enum XV {
    static let cihazlar: [XVCihaz] = [
        XVCihaz("Apple", "iPhone 15 Pro", "18.1", "iPhone 15 Pro back triple camera 6.765mm f/1.78", 6.765, 24, 1.78, 64, 2023, 10),
        XVCihaz("Apple", "iPhone 16 Pro", "18.3", "iPhone 16 Pro back triple camera 6.765mm f/1.78", 6.765, 24, 1.78, 64, 2024, 10),
        XVCihaz("Apple", "iPhone 17 Pro", "26.1", "iPhone 17 Pro back triple camera 6.765mm f/1.78", 6.765, 24, 1.78, 64, 2025, 10),
        XVCihaz("samsung", "SM-S928B", "S928BXXU4AXKE", "Samsung S24 Ultra Rear Wide Camera", 6.3, 23, 1.7, 50, 2024, 2),
        XVCihaz("Google", "Pixel 8 Pro", "HDR+ 1.0.585804401zd", "Pixel 8 Pro back camera 6.9mm f/1.68", 6.9, 24, 1.68, 50, 2023, 11),
        XVCihaz("SONY", "ILCE-7M4", "ILCE-7M4 v2.00", "FE 35mm F1.4 GM", 35, 35, 4, 100, 2022, 1),
        XVCihaz("Canon", "Canon EOS R5", "Firmware Version 1.8.1", "RF50mm F1.2 L USM", 50, 50, 4, 100, 2020, 8),
        XVCihaz("NIKON CORPORATION", "NIKON Z 8", "Ver.02.00", "NIKKOR Z 50mm f/1.8 S", 50, 50, 4, 100, 2023, 6),
        XVCihaz("LEICA CAMERA AG", "LEICA Q3", "2.0.0", "SUMMILUX 1:1.7/28 ASPH.", 28, 28, 4, 100, 2023, 7),
        XVCihaz("FUJIFILM", "X-T5", "Digital Camera X-T5 Ver2.00", "XF23mmF1.4 R LM WR", 23, 35, 4, 125, 2022, 12)
    ]

    static let enstantaneler: [Int] = [30, 40, 50, 60, 80, 100, 125, 160, 200, 250, 320, 400, 500,
                                       640, 800, 1000, 1250, 1600, 2000, 2500, 3200, 4000, 5000, 6400, 8000]

    static func enYakinEnstantane(_ saniye: Double) -> Int {
        guard saniye > 0 else { return 125 }
        let hedef = 1.0 / saniye
        return enstantaneler.min { abs(log(Double($0) / hedef)) < abs(log(Double($1) / hedef)) } ?? 125
    }

    static let ulkeler: [XVUlke] = [
        XVUlke(ad: "Türkiye", sehirler: [
            XVSehir("İstanbul", "Europe/Istanbul", 60, "Bağcılar:41.039,28.856;Bahçelievler:40.998,28.861;Güngören:41.022,28.872;Esenler:41.043,28.876;Esenyurt:41.034,28.680;Başakşehir:41.093,28.802;Küçükçekmece:41.000,28.780;Sultangazi:41.106,28.868;Fatih:41.018,28.950;Beyoğlu:41.037,28.977;Şişli:41.060,28.987;Beşiktaş:41.043,29.007;Kadıköy:40.990,29.027;Üsküdar:41.023,29.015;Pendik:40.877,29.235"),
            XVSehir("Ankara", "Europe/Istanbul", 900, "Çankaya:39.918,32.862;Keçiören:39.979,32.866;Yenimahalle:39.966,32.810;Mamak:39.925,32.915;Etimesgut:39.947,32.678"),
            XVSehir("İzmir", "Europe/Istanbul", 25, "Konak:38.418,27.129;Karşıyaka:38.459,27.115;Bornova:38.466,27.219;Buca:38.385,27.175"),
            XVSehir("Bursa", "Europe/Istanbul", 150, "Osmangazi:40.198,29.060;Nilüfer:40.214,28.985"),
            XVSehir("Antalya", "Europe/Istanbul", 40, "Muratpaşa:36.885,30.705;Konyaaltı:36.874,30.636;Alanya:36.544,31.999"),
            XVSehir("Adana", "Europe/Istanbul", 25, "Seyhan:36.991,35.325;Çukurova:37.045,35.290"),
            XVSehir("Gaziantep", "Europe/Istanbul", 850, "Şahinbey:37.050,37.380;Şehitkamil:37.078,37.370"),
            XVSehir("Konya", "Europe/Istanbul", 1020, "Selçuklu:37.900,32.490;Meram:37.855,32.440"),
            XVSehir("Diyarbakır", "Europe/Istanbul", 660, "Bağlar:37.905,40.200;Kayapınar:37.937,40.170"),
            XVSehir("Trabzon", "Europe/Istanbul", 40, "Ortahisar:41.004,39.717")
        ]),
        XVUlke(ad: "Rusya", sehirler: [
            XVSehir("Moskova", "Europe/Moscow", 155, "Tverskoy:55.767,37.605;Arbat:55.751,37.591;Sokolniki:55.793,37.677;Yugo-Zapadnaya:55.664,37.483"),
            XVSehir("St. Petersburg", "Europe/Moscow", 10, "Nevsky:59.933,30.343;Petrogradsky:59.966,30.311"),
            XVSehir("Kazan", "Europe/Moscow", 60, "Merkez:55.796,49.108"),
            XVSehir("Yekaterinburg", "Asia/Yekaterinburg", 250, "Merkez:56.838,60.605"),
            XVSehir("Novosibirsk", "Asia/Novosibirsk", 150, "Merkez:55.030,82.920")
        ]),
        XVUlke(ad: "ABD", sehirler: [
            XVSehir("New York", "America/New_York", 10, "Manhattan:40.758,-73.985;Brooklyn:40.678,-73.944;Queens:40.728,-73.795;Bronx:40.845,-73.865"),
            XVSehir("Los Angeles", "America/Los_Angeles", 90, "Hollywood:34.093,-118.329;Downtown:34.045,-118.250;Santa Monica:34.019,-118.491"),
            XVSehir("Chicago", "America/Chicago", 180, "Loop:41.882,-87.628;Lincoln Park:41.921,-87.651"),
            XVSehir("Miami", "America/New_York", 2, "Downtown:25.775,-80.194;Wynwood:25.801,-80.199"),
            XVSehir("Houston", "America/Chicago", 15, "Downtown:29.760,-95.370")
        ]),
        XVUlke(ad: "Almanya", sehirler: [
            XVSehir("Berlin", "Europe/Berlin", 35, "Mitte:52.520,13.405;Kreuzberg:52.498,13.403"),
            XVSehir("Köln", "Europe/Berlin", 55, "Innenstadt:50.937,6.960")
        ]),
        XVUlke(ad: "İngiltere", sehirler: [
            XVSehir("Londra", "Europe/London", 20, "Westminster:51.499,-0.133;Camden:51.539,-0.143;Hackney:51.545,-0.055")
        ]),
        XVUlke(ad: "Fransa", sehirler: [
            XVSehir("Paris", "Europe/Paris", 35, "Le Marais:48.859,2.359;Montmartre:48.886,2.343")
        ]),
        XVUlke(ad: "Japonya", sehirler: [
            XVSehir("Tokyo", "Asia/Tokyo", 40, "Shibuya:35.662,139.704;Shinjuku:35.694,139.703")
        ]),
        XVUlke(ad: "BAE", sehirler: [
            XVSehir("Dubai", "Asia/Dubai", 5, "Marina:25.080,55.140;Deira:25.271,55.308")
        ]),
        XVUlke(ad: "Azerbaycan", sehirler: [
            XVSehir("Bakü", "Asia/Baku", 0, "Sebail:40.366,49.835;Nerimanov:40.409,49.868")
        ])
    ]
}
