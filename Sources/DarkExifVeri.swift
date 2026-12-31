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
    let make, model, software, lens: String
    let focal: Double
    let focal35: Int
    let fN: Double
    let iso, yil, ay: Int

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
        XVCihaz("Apple", "iPhone 13 Pro", "17.6", "iPhone 13 Pro back triple camera 5.7mm f/1.5", 5.7, 26, 1.5, 50, 2021, 9),
        XVCihaz("Apple", "iPhone 14 Pro", "18.0", "iPhone 14 Pro back triple camera 6.86mm f/1.78", 6.86, 24, 1.78, 64, 2022, 9),
        XVCihaz("Apple", "iPhone 15 Pro", "18.1", "iPhone 15 Pro back triple camera 6.765mm f/1.78", 6.765, 24, 1.78, 64, 2023, 9),
        XVCihaz("Apple", "iPhone 15 Pro Max", "18.2", "iPhone 15 Pro Max back triple camera 6.765mm f/1.78", 6.765, 24, 1.78, 64, 2023, 9),
        XVCihaz("Apple", "iPhone 16 Pro", "18.3", "iPhone 16 Pro back triple camera 6.765mm f/1.78", 6.765, 24, 1.78, 64, 2024, 9),
        XVCihaz("Apple", "iPhone 16 Pro Max", "18.5", "iPhone 16 Pro Max back triple camera 6.765mm f/1.78", 6.765, 24, 1.78, 64, 2024, 9),
        XVCihaz("Apple", "iPhone 17 Pro", "26.1", "iPhone 17 Pro back triple camera 6.765mm f/1.78", 6.765, 24, 1.78, 64, 2025, 9),
        XVCihaz("Apple", "iPhone 17 Pro Max", "26.1", "iPhone 17 Pro Max back triple camera 6.765mm f/1.78", 6.765, 24, 1.78, 64, 2025, 9),
        XVCihaz("samsung", "SM-S918B", "S918BXXS8DXK1", "Samsung S23 Ultra Rear Wide Camera", 6.3, 23, 1.7, 50, 2023, 2),
        XVCihaz("samsung", "SM-S928B", "S928BXXU4AXKE", "Samsung S24 Ultra Rear Wide Camera", 6.3, 23, 1.7, 50, 2024, 1),
        XVCihaz("samsung", "SM-S938B", "S938BXXU3AYD5", "Samsung S25 Ultra Rear Wide Camera", 6.3, 23, 1.7, 50, 2025, 2),
        XVCihaz("Google", "Pixel 8 Pro", "HDR+ 1.0.585804401zd", "Pixel 8 Pro back camera 6.9mm f/1.68", 6.9, 24, 1.68, 50, 2023, 10),
        XVCihaz("Google", "Pixel 9 Pro", "HDR+ 1.0.658956000zd", "Pixel 9 Pro back camera 6.9mm f/1.68", 6.9, 24, 1.68, 50, 2024, 9),
        XVCihaz("SONY", "ILCE-7M4", "ILCE-7M4 v2.00", "FE 35mm F1.4 GM", 35, 35, 4, 100, 2021, 12),
        XVCihaz("SONY", "ILCE-7RM5", "ILCE-7RM5 v2.00", "FE 24-70mm F2.8 GM II", 50, 50, 4, 100, 2022, 12),
        XVCihaz("SONY", "ILCE-1", "ILCE-1 v2.00", "FE 70-200mm F2.8 GM OSS II", 135, 135, 4, 100, 2021, 3),
        XVCihaz("Canon", "Canon EOS R5", "Firmware Version 1.8.1", "RF50mm F1.2 L USM", 50, 50, 4, 100, 2020, 7),
        XVCihaz("Canon", "Canon EOS R3", "Firmware Version 1.6.0", "RF24-70mm F2.8 L IS USM", 35, 35, 4, 100, 2021, 11),
        XVCihaz("Canon", "Canon EOS R6m2", "Firmware Version 1.4.0", "RF24-105mm F4 L IS USM", 50, 50, 4, 100, 2022, 12),
        XVCihaz("NIKON CORPORATION", "NIKON Z 8", "Ver.02.00", "NIKKOR Z 50mm f/1.8 S", 50, 50, 4, 100, 2023, 5),
        XVCihaz("NIKON CORPORATION", "NIKON Z 9", "Ver.05.00", "NIKKOR Z 24-70mm f/2.8 S", 35, 35, 4, 64, 2021, 12),
        XVCihaz("LEICA CAMERA AG", "LEICA Q3", "2.0.0", "SUMMILUX 1:1.7/28 ASPH.", 28, 28, 4, 100, 2023, 6),
        XVCihaz("FUJIFILM", "X-T5", "Digital Camera X-T5 Ver2.00", "XF23mmF1.4 R LM WR", 23, 35, 4, 125, 2022, 11),
        XVCihaz("Hasselblad", "X2D 100C", "3.0.0", "XCD 55V", 55, 43, 4, 64, 2022, 9)
    ]

    static let enstantaneler: [Int] = [30, 40, 50, 60, 80, 100, 125, 160, 200, 250, 320, 400, 500,
                                       640, 800, 1000, 1250, 1600, 2000, 2500, 3200, 4000, 5000, 6400, 8000]

    static func enYakinEnstantane(_ saniye: Double) -> Int {
        guard saniye > 0 else { return 125 }
        let hedef = 1.0 / saniye
        return enstantaneler.min { abs(log(Double($0) / hedef)) < abs(log(Double($1) / hedef)) } ?? 125
    }

    private static func s(_ ad: String, _ alt: Double, _ veri: String, _ tz: String = "Europe/Istanbul") -> XVSehir {
        XVSehir(ad, tz, alt, veri)
    }

    private static let turkiye: [XVSehir] = [
        s("İstanbul", 60, "Adalar:40.876,29.091;Arnavutköy:41.185,28.740;Ataşehir:40.983,29.127;Avcılar:40.980,28.722;Bağcılar:41.039,28.856;Bahçelievler:40.998,28.861;Bakırköy:40.980,28.872;Başakşehir:41.093,28.802;Bayrampaşa:41.035,28.912;Beşiktaş:41.043,29.007;Beykoz:41.123,29.096;Beylikdüzü:41.001,28.642;Beyoğlu:41.037,28.977;Büyükçekmece:41.020,28.585;Çatalca:41.143,28.461;Çekmeköy:41.033,29.179;Esenler:41.043,28.876;Esenyurt:41.034,28.680;Eyüpsultan:41.048,28.934;Fatih:41.018,28.950;Gaziosmanpaşa:41.064,28.912;Güngören:41.022,28.872;Kadıköy:40.990,29.027;Kağıthane:41.085,28.970;Kartal:40.890,29.190;Küçükçekmece:41.000,28.780;Maltepe:40.935,29.155;Pendik:40.877,29.235;Sancaktepe:41.002,29.231;Sarıyer:41.167,29.057;Silivri:41.074,28.246;Sultanbeyli:40.968,29.262;Sultangazi:41.106,28.868;Şile:41.175,29.613;Şişli:41.060,28.987;Tuzla:40.816,29.303;Ümraniye:41.025,29.098;Üsküdar:41.023,29.015;Zeytinburnu:40.994,28.904"),
        s("Ankara", 900, "Çankaya:39.918,32.862;Keçiören:39.979,32.866;Yenimahalle:39.966,32.810;Mamak:39.925,32.915;Etimesgut:39.947,32.678;Sincan:39.970,32.585;Altındağ:39.945,32.875;Gölbaşı:39.790,32.805"),
        s("İzmir", 25, "Konak:38.418,27.129;Karşıyaka:38.459,27.115;Bornova:38.466,27.219;Buca:38.385,27.175;Çeşme:38.323,26.303"),
        s("Bursa", 150, "Osmangazi:40.198,29.060;Nilüfer:40.214,28.985;Yıldırım:40.190,29.085"),
        s("Antalya", 40, "Muratpaşa:36.885,30.705;Konyaaltı:36.874,30.636;Alanya:36.544,31.999;Manavgat:36.787,31.443"),
        s("Adana", 25, "Seyhan:36.991,35.325;Çukurova:37.045,35.290"),
        s("Gaziantep", 850, "Şahinbey:37.050,37.380;Şehitkamil:37.078,37.370"),
        s("Konya", 1020, "Selçuklu:37.900,32.490;Meram:37.855,32.440"),
        s("Diyarbakır", 660, "Bağlar:37.905,40.200;Kayapınar:37.937,40.170"),
        s("Kocaeli", 20, "İzmit:40.765,29.940;Gebze:40.802,29.431"),
        s("Mersin", 10, "Yenişehir:36.790,34.595"),
        s("Kayseri", 1050, "Melikgazi:38.720,35.495"),
        s("Eskişehir", 790, "Tepebaşı:39.790,30.505"),
        s("Samsun", 10, "İlkadım:41.286,36.330"),
        s("Trabzon", 40, "Ortahisar:41.004,39.717"),
        s("Erzurum", 1890, "Yakutiye:39.907,41.275"),
        s("Van", 1730, "İpekyolu:38.500,43.390"),
        s("Şanlıurfa", 520, "Haliliye:37.160,38.800"),
        s("Muğla", 10, "Bodrum:37.035,27.430;Fethiye:36.622,29.116;Marmaris:36.855,28.274")
    ]

    private static let dunya: [XVUlke] = [
        XVUlke(ad: "Rusya", sehirler: [
            s("Moskova", 155, "Tverskoy:55.767,37.605;Arbat:55.751,37.591;Sokolniki:55.793,37.677;Yugo-Zapadnaya:55.664,37.483;Maryino:55.650,37.744", "Europe/Moscow"),
            s("St. Petersburg", 10, "Nevsky:59.933,30.343;Petrogradsky:59.966,30.311", "Europe/Moscow"),
            s("Kazan", 60, "Merkez:55.796,49.108", "Europe/Moscow"),
            s("Soçi", 30, "Merkez:43.585,39.723", "Europe/Moscow"),
            s("Yekaterinburg", 250, "Merkez:56.838,60.605", "Asia/Yekaterinburg"),
            s("Novosibirsk", 150, "Merkez:55.030,82.920", "Asia/Novosibirsk"),
            s("Vladivostok", 30, "Merkez:43.116,131.882", "Asia/Vladivostok")
        ]),
        XVUlke(ad: "ABD", sehirler: [
            s("New York", 10, "Manhattan:40.758,-73.985;Brooklyn:40.678,-73.944;Queens:40.728,-73.795;Bronx:40.845,-73.865", "America/New_York"),
            s("Washington", 20, "Downtown:38.904,-77.034", "America/New_York"),
            s("Miami", 2, "Downtown:25.775,-80.194;Wynwood:25.801,-80.199", "America/New_York"),
            s("Chicago", 180, "Loop:41.882,-87.628;Lincoln Park:41.921,-87.651", "America/Chicago"),
            s("Houston", 15, "Downtown:29.760,-95.370", "America/Chicago"),
            s("Los Angeles", 90, "Hollywood:34.093,-118.329;Downtown:34.045,-118.250;Santa Monica:34.019,-118.491", "America/Los_Angeles"),
            s("San Francisco", 20, "Mission:37.760,-122.415;SoMa:37.778,-122.405", "America/Los_Angeles"),
            s("Seattle", 50, "Capitol Hill:47.623,-122.321", "America/Los_Angeles")
        ]),
        XVUlke(ad: "Almanya", sehirler: [
            s("Berlin", 35, "Mitte:52.520,13.405;Kreuzberg:52.498,13.403", "Europe/Berlin"),
            s("Münih", 520, "Altstadt:48.137,11.575", "Europe/Berlin"),
            s("Köln", 55, "Innenstadt:50.937,6.960", "Europe/Berlin")
        ]),
        XVUlke(ad: "İngiltere", sehirler: [
            s("Londra", 20, "Westminster:51.499,-0.133;Camden:51.539,-0.143;Hackney:51.545,-0.055", "Europe/London"),
            s("Manchester", 40, "Merkez:53.480,-2.242", "Europe/London")
        ]),
        XVUlke(ad: "Fransa", sehirler: [s("Paris", 35, "Le Marais:48.859,2.359;Montmartre:48.886,2.343", "Europe/Paris")]),
        XVUlke(ad: "İtalya", sehirler: [s("Roma", 20, "Trastevere:41.889,12.470", "Europe/Rome"), s("Milano", 120, "Duomo:45.464,9.190", "Europe/Rome")]),
        XVUlke(ad: "İspanya", sehirler: [s("Madrid", 650, "Centro:40.417,-3.704", "Europe/Madrid"), s("Barselona", 12, "Eixample:41.392,2.165", "Europe/Madrid")]),
        XVUlke(ad: "Hollanda", sehirler: [s("Amsterdam", 0, "Centrum:52.373,4.893", "Europe/Amsterdam")]),
        XVUlke(ad: "Japonya", sehirler: [s("Tokyo", 40, "Shibuya:35.662,139.704;Shinjuku:35.694,139.703", "Asia/Tokyo"), s("Osaka", 10, "Namba:34.667,135.500", "Asia/Tokyo")]),
        XVUlke(ad: "Güney Kore", sehirler: [s("Seul", 40, "Gangnam:37.497,127.028", "Asia/Seoul")]),
        XVUlke(ad: "BAE", sehirler: [s("Dubai", 5, "Marina:25.080,55.140;Deira:25.271,55.308", "Asia/Dubai")]),
        XVUlke(ad: "Azerbaycan", sehirler: [s("Bakü", 0, "Sebail:40.366,49.835;Nerimanov:40.409,49.868", "Asia/Baku")]),
        XVUlke(ad: "Kanada", sehirler: [s("Toronto", 76, "Downtown:43.653,-79.383", "America/Toronto")]),
        XVUlke(ad: "Brezilya", sehirler: [s("São Paulo", 760, "Paulista:-23.561,-46.656", "America/Sao_Paulo")]),
        XVUlke(ad: "Avustralya", sehirler: [s("Sydney", 25, "CBD:-33.869,151.209;Bondi:-33.891,151.277", "Australia/Sydney")])
    ]

    static let ulkeler: [XVUlke] = [XVUlke(ad: "Türkiye", sehirler: turkiye)] + dunya
}
