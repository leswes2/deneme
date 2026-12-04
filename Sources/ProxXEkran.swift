import SwiftUI
import UniformTypeIdentifiers

// MARK: - Yardımcılar

private func pxOnek(_ tur: ProxXTur) -> String {
    switch tur {
    case .socks5: return "socks5://"
    case .http: return "http://"
    case .https: return "http://"   // HTTPS listesi = CONNECT destekleyen HTTP proxy
    }
}

private func pxAnonKisa(_ a: String?) -> String {
    switch a ?? "" {
    case "elit": return "ELİT"
    case "anonim": return "ANON"
    case "bilinmiyor": return "?"
    default: return "—"
    }
}

private func pxAnonRenk(_ a: String?, _ t: ProxXTema) -> Color {
    switch a ?? "" {
    case "elit": return t.vurguYazi
    case "anonim": return t.orta
    default: return t.soluk
    }
}

private func pxKararlilikRenk(_ k: Int?, _ t: ProxXTema) -> Color {
    guard let k = k else { return t.soluk }
    if k >= 75 { return t.vurguYazi }
    if k >= 45 { return t.orta }
    return t.uyari
}

private enum PxSira: String, CaseIterable {
    case hiz = "Hız"
    case ulke = "Ülke"
    case kararlilik = "Kararlılık"
}

private enum PxHiz: String, CaseIterable {
    case hepsi = "Hepsi"
    case hizli = "< 700 ms"
    case orta = "< 2000 ms"
}

private enum PxAnon: String, CaseIterable {
    case hepsi = "Hepsi"
    case elit = "Elit"
    case anonim = "Anonim"
}

private enum PxBicim {
    case duz, onekli, csv
}

// MARK: - Paylaşım

struct ProxXPaylasim: Identifiable {
    let id = UUID()
    let url: URL
}

struct ProxXPaylasimSayfasi: UIViewControllerRepresentable {
    let ogeler: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: ogeler, applicationActivities: nil)
    }
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

struct ProxXDetayAnahtar: Identifiable {
    let id: String
}

// MARK: - Ana ekran

struct ProxXEkran: View {
    var body: some View {
        ProxXEkranIc().proxXTemali()
    }
}

private struct ProxXEkranIc: View {
    @Environment(\.proxXTema) private var t
    @StateObject private var socks5 = ProxXSekme(.socks5)
    @StateObject private var http = ProxXSekme(.http)
    @StateObject private var https = ProxXSekme(.https)
    @State private var secili: ProxXTur = .socks5

    private func sekme(_ x: ProxXTur) -> ProxXSekme {
        switch x {
        case .socks5: return socks5
        case .http: return http
        case .https: return https
        }
    }

    var body: some View {
        ZStack {
            t.zemin.ignoresSafeArea()
            VStack(spacing: 0) {
                baslik
                sekmeCubugu
                Rectangle().fill(t.cizgi).frame(height: 1)
                ProxXSekmeGorunum(sekme: sekme(secili))
                    .id(secili)
            }
        }
    }

    private var baslik: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Rectangle().fill(t.gradyan).frame(width: 4, height: 20)
                Text("PROXY")
                    .font(pxMono(20, .heavy))
                    .foregroundColor(t.yazi)
            }
            Text("herkese açık listeler · gerçek istekle test")
                .font(pxMono(10))
                .foregroundColor(t.soluk)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 10)
    }

    private var sekmeCubugu: some View {
        HStack(spacing: 0) {
            ForEach(ProxXTur.allCases) { x in
                sekmeDugmesi(x)
            }
        }
        .padding(.horizontal, 8)
    }

    private func sekmeDugmesi(_ x: ProxXTur) -> some View {
        let secildi = (x == secili)
        let n = sekme(x).sonuclar.count
        return Button {
            secili = x
        } label: {
            VStack(spacing: 6) {
                HStack(spacing: 5) {
                    Text(x.rawValue)
                        .font(pxMono(13, .bold))
                    if n > 0 {
                        Text("\(n)")
                            .font(pxMono(10, .bold))
                            .foregroundColor(secildi ? t.dolguYazisi : t.zemin)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(secildi ? t.vurgu : t.soluk)
                            .cornerRadius(2)
                    }
                }
                .foregroundColor(secildi ? t.vurguYazi : t.soluk)
                Rectangle()
                    .fill(secildi ? t.vurguYazi : Color.clear)
                    .frame(height: 2)
                    .neonGlow(t.vurgu, on: t.parlama && secildi, level: t.parlamaSeviye * 0.5)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Sekme içeriği

struct ProxXSekmeGorunum: View {
    @ObservedObject var sekme: ProxXSekme
    @Environment(\.proxXTema) private var t
    /// 0 = "liste bitene kadar" (sınırsız), diğerleri: istenen proxy sayısı
    @AppStorage("proxx_hedef") private var hedef: Int = 40
    @AppStorage("proxx_fav") private var favMetin: String = ""

    @State private var hedefMetin = ""
    @FocusState private var sayiOdak: Bool

    @State private var dosyaAc = false
    @State private var yapistirAc = false
    @State private var yapistirMetin = ""
    @State private var paylasim: ProxXPaylasim? = nil
    @State private var toast: String? = nil
    @State private var detay: ProxXDetayAnahtar? = nil
    @State private var kaynakEkleAc = false
    @State private var kaynakAcik = false

    @State private var arama = ""
    @State private var siralama: PxSira = .hiz
    @State private var hizF: PxHiz = .hepsi
    @State private var anonF: PxAnon = .hepsi
    @State private var ulkeF: String? = nil
    @State private var favSadece = false

    private let adetler = [10, 50, 100, 500]
    private let enCokHedef = 20000
    private let otoSecenekler = [0, 5, 10, 15, 30]

    private func ana(_ islem: @escaping @MainActor () -> Void) {
        Task { @MainActor in islem() }
    }

    private func bildir(_ m: String) {
        toast = m
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
            if toast == m { toast = nil }
        }
    }

    // MARK: Favoriler

    private var favler: Set<String> {
        Set(favMetin.split(separator: "\n").map { String($0) })
    }

    private func favDegistir(_ adres: String) {
        var f = favler
        if f.contains(adres) { f.remove(adres) } else { f.insert(adres) }
        favMetin = f.sorted().joined(separator: "\n")
        Haptics.light()
    }

    // MARK: Filtre ve sıralama

    private var ulkeler: [String] {
        Array(Set(sekme.sonuclar.compactMap { $0.ulke })).sorted()
    }

    private var filtreAktif: Bool {
        !arama.trimmingCharacters(in: .whitespaces).isEmpty || hizF != .hepsi || anonF != .hepsi || ulkeF != nil || favSadece
    }

    private var gorunen: [ProxXSonuc] {
        var l = sekme.sonuclar
        let q = arama.trimmingCharacters(in: .whitespaces).lowercased()
        if !q.isEmpty {
            l = l.filter { s in
                s.adres.lowercased().contains(q) || s.cikisIP.contains(q) || (s.ulke ?? "").lowercased().contains(q)
            }
        }
        switch hizF {
        case .hepsi: break
        case .hizli: l = l.filter { $0.gecikmeMs < 700 }
        case .orta: l = l.filter { $0.gecikmeMs < 2000 }
        }
        switch anonF {
        case .hepsi: break
        case .elit: l = l.filter { $0.anonimlik == "elit" }
        case .anonim: l = l.filter { $0.anonimlik == "anonim" }
        }
        if let u = ulkeF { l = l.filter { $0.ulke == u } }
        if favSadece {
            let f = favler
            l = l.filter { f.contains($0.adres) }
        }
        switch siralama {
        case .hiz:
            l.sort { $0.gecikmeMs < $1.gecikmeMs }
        case .ulke:
            l.sort {
                let a = $0.ulke ?? "~"
                let b = $1.ulke ?? "~"
                if a != b { return a < b }
                return $0.gecikmeMs < $1.gecikmeMs
            }
        case .kararlilik:
            l.sort {
                let a = $0.kararlilik ?? -1
                let b = $1.kararlilik ?? -1
                if a != b { return a > b }
                return $0.gecikmeMs < $1.gecikmeMs
            }
        }
        return l
    }

    private func filtreleriTemizle() {
        arama = ""
        hizF = .hepsi
        anonF = .hepsi
        ulkeF = nil
        favSadece = false
    }

    // MARK: Kopyalama / dışa aktarma

    private func metin(_ l: [ProxXSonuc], _ b: PxBicim) -> String {
        let onek = pxOnek(sekme.tur)
        switch b {
        case .duz:
            return l.map { $0.adres }.joined(separator: "\n")
        case .onekli:
            return l.map { onek + $0.adres }.joined(separator: "\n")
        case .csv:
            var satirlar = ["adres,cikis_ip,ulke,gecikme_ms,kararlilik,anonimlik"]
            for s in l {
                let u = s.ulke ?? ""
                let k = s.kararlilik.map { String($0) } ?? ""
                let a = s.anonimlik ?? ""
                satirlar.append("\(s.adres),\(s.cikisIP),\(u),\(s.gecikmeMs),\(k),\(a)")
            }
            return satirlar.joined(separator: "\n")
        }
    }

    private func kopyala(_ b: PxBicim, sadeceFav: Bool) {
        let f = favler
        let l = sadeceFav ? sekme.sonuclar.filter { f.contains($0.adres) } : gorunen
        if l.isEmpty {
            bildir(sadeceFav ? "Favori yok" : "Kopyalanacak proxy yok")
            return
        }
        UIPasteboard.general.string = metin(l, b)
        bildir("\(l.count) proxy kopyalandı")
    }

    private func disaAktar() {
        let l = gorunen
        guard !l.isEmpty else {
            bildir("Paylaşılacak liste yok")
            return
        }
        let f = DateFormatter()
        f.dateFormat = "yyyyMMdd-HHmm"
        let ad = "proxx-\(sekme.tur.rawValue.lowercased())-\(f.string(from: Date())).txt"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(ad)
        do {
            try metin(l, .duz).write(to: url, atomically: true, encoding: .utf8)
            paylasim = ProxXPaylasim(url: url)
        } catch {
            bildir("Dosya yazılamadı")
        }
    }

    // MARK: Gövde

    var body: some View {
        ZStack(alignment: .bottom) {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    not
                    adetSecici
                    anaButonlar
                    ikinciButonlar
                    durumPaneli
                    kaynakPaneli
                    filtreCubugu
                    liste
                }
                .padding(16)
            }
            if let m = toast {
                Text(m)
                    .font(pxMono(12, .bold))
                    .foregroundColor(t.dolguYazisi)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(t.gradyan)
                    .cornerRadius(4)
                    .neonGlow(t.vurgu, on: t.parlama, level: t.parlamaSeviye * 0.6)
                    .padding(.bottom, 18)
            }
        }
        .fileImporter(
            isPresented: $dosyaAc,
            allowedContentTypes: [.plainText, .text, .data],
            allowsMultipleSelection: false
        ) { sonuc in
            if case .success(let urller) = sonuc, let u = urller.first {
                let erisim = u.startAccessingSecurityScopedResource()
                defer { if erisim { u.stopAccessingSecurityScopedResource() } }
                if let d = try? Data(contentsOf: u) {
                    let m = String(decoding: d, as: UTF8.self)
                    ana { sekme.listeyiTestEt(metin: m) }
                } else {
                    bildir("Dosya okunamadı")
                }
            }
        }
        .sheet(item: $paylasim) { p in
            ProxXPaylasimSayfasi(ogeler: [p.url])
        }
        .sheet(isPresented: $yapistirAc) {
            yapistirSayfasi.proxXTemali()
        }
        .sheet(item: $detay) { d in
            ProxXDetay(sekme: sekme, adres: d.id).proxXTemali()
        }
        .sheet(isPresented: $kaynakEkleAc) {
            ProxXKaynakEkle(tur: sekme.tur).proxXTemali()
        }
    }

    // MARK: Parçalar

    private var not: some View {
        HStack(alignment: .top, spacing: 10) {
            Rectangle().fill(t.uyari).frame(width: 3)
            Text("Ücretsiz proxy'ler çabuk ölür. Kullanmadan hemen önce yeniden test et. Gizli bilgi geçirme.")
                .font(pxMono(11))
                .foregroundColor(t.soluk)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(10)
        .pxPanel()
    }

    private var adetSecici: some View {
        VStack(alignment: .leading, spacing: 8) {
            PxEtiket(metin: "Kaç proxy?")
            HStack(spacing: 6) {
                ForEach(adetler, id: \.self) { n in
                    adetDugmesi(n)
                }
            }
            HStack(spacing: 6) {
                TextField("Kendi sayın", text: $hedefMetin)
                    .keyboardType(.numberPad)
                    .focused($sayiOdak)
                    .font(pxMono(13, .bold))
                    .foregroundColor(t.yazi)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 9)
                    .pxPanel()
                    .disabled(sekme.calisiyor)
                if sayiOdak {
                    Button("Tamam") { sayiOdak = false }
                        .font(pxMono(12, .bold))
                        .foregroundColor(t.vurguYazi)
                        .buttonStyle(.plain)
                        .padding(.horizontal, 6)
                }
                sinirsizDugmesi
            }
            Text(hedef <= 0
                 ? "Liste bitene kadar: en çok \(enCokHedef) aday denenir, canlı çıkan hepsi listelenir."
                 : "En hızlı \(hedef) proxy listelenir (en çok \(enCokHedef)).")
                .font(pxMono(10))
                .foregroundColor(t.soluk)
                .fixedSize(horizontal: false, vertical: true)
        }
        .onAppear {
            if hedef > 0 { hedefMetin = "\(hedef)" }
        }
        .onChange(of: hedefMetin) { _, yeni in
            var d = yeni.filter { $0.isNumber }
            if d.count > 5 { d = String(d.prefix(5)) }
            if let n = Int(d), n > enCokHedef { d = "\(enCokHedef)" }
            if d != yeni {
                hedefMetin = d
                return
            }
            if let n = Int(d), n > 0 { hedef = n }
        }
    }

    private func adetDugmesi(_ n: Int) -> some View {
        let secildi = (n == hedef)
        return Button {
            hedef = n
            hedefMetin = "\(n)"
            sayiOdak = false
        } label: {
            Text("\(n)")
                .font(pxMono(13, .bold))
                .foregroundColor(secildi ? t.dolguYazisi : t.yazi)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
                .background(ZStack {
                    if secildi { Rectangle().fill(t.gradyan) } else { Rectangle().fill(t.panel) }
                })
                .overlay(
                    RoundedRectangle(cornerRadius: 4)
                        .stroke(t.cizgi, lineWidth: secildi ? 0 : 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: 4))
        }
        .buttonStyle(.plain)
        .disabled(sekme.calisiyor)
    }

    private var sinirsizDugmesi: some View {
        let secildi = (hedef <= 0)
        return Button {
            hedef = 0
            hedefMetin = ""
            sayiOdak = false
        } label: {
            Text("Liste bitene kadar")
                .font(pxMono(11, .bold))
                .foregroundColor(secildi ? t.dolguYazisi : t.yazi)
                .padding(.vertical, 11)
                .padding(.horizontal, 10)
                .background(ZStack {
                    if secildi { Rectangle().fill(t.gradyan) } else { Rectangle().fill(t.panel) }
                })
                .overlay(
                    RoundedRectangle(cornerRadius: 4)
                        .stroke(t.cizgi, lineWidth: secildi ? 0 : 1)
                )
                .clipShape(RoundedRectangle(cornerRadius: 4))
        }
        .buttonStyle(.plain)
        .disabled(sekme.calisiyor)
    }

    private var anaButonlar: some View {
        HStack(spacing: 10) {
            if sekme.calisiyor {
                Button("Durdur") { ana { sekme.durdur() } }
                    .buttonStyle(PxDugme(dolu: true))
            } else {
                Button("Çek ve test et") { ana { sekme.cekVeTest(hedef: hedef) } }
                    .buttonStyle(PxDugme(dolu: true))
                Button("Yenile") { ana { sekme.yenile(hedef: hedef) } }
                    .buttonStyle(PxDugme(dolu: false))
            }
        }
    }

    private func ciziliEtiket(_ ad: String) -> some View {
        Text(ad)
            .font(pxMono(13, .bold))
            .foregroundColor(t.vurguYazi)
            .padding(.vertical, 11)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity)
            .overlay(
                RoundedRectangle(cornerRadius: 4)
                    .stroke(t.vurguYazi.opacity(0.6), lineWidth: 1)
            )
    }

    private var ikinciButonlar: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Button("Yeniden test et") { ana { sekme.yenidenTest() } }
                    .buttonStyle(PxDugme(dolu: false))
                    .disabled(sekme.calisiyor || sekme.sonuclar.isEmpty)
                Menu {
                    Button("Dosyadan test et") { dosyaAc = true }
                    Button("Yapıştırarak test et") { yapistirAc = true }
                    Button("Kaynak ekle / yönet") { kaynakEkleAc = true }
                } label: {
                    ciziliEtiket("Kendi listem")
                }
                .disabled(sekme.calisiyor)
                .opacity(sekme.calisiyor ? 0.35 : 1)
            }
            HStack(spacing: 10) {
                Menu {
                    Button("ip:port (gösterilen liste)") { kopyala(.duz, sadeceFav: false) }
                    Button("\(pxOnek(sekme.tur))ip:port") { kopyala(.onekli, sadeceFav: false) }
                    Button("CSV (ülke, ms, kararlılık ile)") { kopyala(.csv, sadeceFav: false) }
                    Button("Sadece favoriler") { kopyala(.duz, sadeceFav: true) }
                } label: {
                    ciziliEtiket("Kopyala")
                }
                .disabled(sekme.sonuclar.isEmpty)
                .opacity(sekme.sonuclar.isEmpty ? 0.35 : 1)
                Button("Dosya / Paylaş") { disaAktar() }
                    .buttonStyle(PxDugme(dolu: false))
                    .disabled(sekme.sonuclar.isEmpty)
            }
        }
    }

    private var otoEtiketi: String {
        sekme.otomatikDk == 0 ? "kapalı" : "\(sekme.otomatikDk) dk"
    }

    private var durumRengi: Color {
        let m = sekme.durumMesaji
        if m.contains("alınamadı") || m.contains("bulunamadı") { return t.hata }
        return t.yazi
    }

    private var durumPaneli: some View {
        VStack(alignment: .leading, spacing: 8) {
            PxIlerleme(deger: sekme.ilerleme)
            Text(sekme.durumMesaji)
                .font(pxMono(12))
                .foregroundColor(durumRengi)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 12) {
                if sekme.kaynakToplam > 0 {
                    Text("kaynak \(sekme.kaynakOk)/\(sekme.kaynakToplam)")
                }
                if sekme.calisiyor && sekme.adayToplam > 0 {
                    Text("\(sekme.denenen)/\(sekme.adayToplam) denendi")
                }
                if let d = sekme.sonGuncelleme {
                    TimelineView(.periodic(from: Date(), by: 1)) { ctx in
                        Text(PxZaman.goreli(d, simdi: ctx.date))
                    }
                }
            }
            .font(pxMono(10))
            .foregroundColor(t.soluk)
            HStack(spacing: 14) {
                Menu {
                    ForEach(otoSecenekler, id: \.self) { d in
                        Button(d == 0 ? "Kapalı" : "\(d) dk") { ana { sekme.otomatikAyarla(dk: d) } }
                    }
                } label: {
                    Text("OTO YENİLE: \(otoEtiketi) ▾")
                        .font(pxMono(10, .bold))
                        .foregroundColor(t.vurguYazi)
                }
                if !sekme.kaynakRaporu.isEmpty {
                    Button {
                        withAnimation(Theme.spring) { kaynakAcik.toggle() }
                    } label: {
                        Text("KAYNAKLAR \(kaynakAcik ? "▴" : "▾")")
                            .font(pxMono(10, .bold))
                            .foregroundColor(t.vurguYazi)
                    }
                    .buttonStyle(.plain)
                }
            }
            if sekme.otomatikDk > 0 {
                Text("Otomatik yenileme yalnızca uygulama açıkken çalışır.")
                    .font(pxMono(10))
                    .foregroundColor(t.soluk)
            }
        }
    }

    // MARK: Kaynak raporu

    private var kaynakPaneli: some View {
        Group {
            if kaynakAcik && !sekme.kaynakRaporu.isEmpty {
                VStack(spacing: 0) {
                    HStack(spacing: 6) {
                        Text("KAYNAK").frame(maxWidth: .infinity, alignment: .leading)
                        Text("ADAY").frame(width: 44, alignment: .trailing)
                        Text("CANLI").frame(width: 52, alignment: .trailing)
                        Text("SKOR").frame(width: 44, alignment: .trailing)
                    }
                    .font(pxMono(9, .bold))
                    .foregroundColor(t.soluk)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    ForEach(sekme.kaynakRaporu) { r in
                        kaynakSatiri(r)
                    }
                }
                .pxPanel()
            }
        }
    }

    private func kaynakSatiri(_ r: ProxXKaynakRapor) -> some View {
        let skor = r.skor.map { String(format: "%.1f%%", $0 * 100) } ?? "—"
        let renk: Color = r.kotu || r.durum == "hata" ? t.hata : (r.durum == "atlandı" ? t.uyari : t.yazi)
        let durumEki = r.kotu ? " · kötü" : (r.durum == "ok" ? "" : " · " + r.durum)
        return VStack(spacing: 0) {
            Rectangle().fill(t.cizgi).frame(height: 1)
            HStack(spacing: 6) {
                Text(r.ad + durumEki)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .foregroundColor(renk)
                Text("\(r.aday)").frame(width: 44, alignment: .trailing)
                Text("\(r.canli)/\(r.denenen)").frame(width: 52, alignment: .trailing)
                Text(skor).frame(width: 44, alignment: .trailing)
            }
            .font(pxMono(10))
            .foregroundColor(t.yazi)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
        }
    }

    // MARK: Filtre çubuğu

    private func secenek(_ ad: String, _ secili: Bool, _ islem: @escaping () -> Void) -> some View {
        Button(action: islem) {
            if secili {
                Label(ad, systemImage: "checkmark")
            } else {
                Text(ad)
            }
        }
    }

    private func chipEtiket(_ baslik: String, _ deger: String, aktif: Bool) -> some View {
        HStack(spacing: 4) {
            Text(baslik).foregroundColor(t.soluk)
            Text(deger).foregroundColor(aktif ? t.vurguYazi : t.yazi)
        }
        .font(pxMono(10, .bold))
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .background(t.panel)
        .overlay(
            RoundedRectangle(cornerRadius: 4)
                .stroke(aktif ? t.vurguYazi.opacity(0.6) : t.cizgi, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 4))
    }

    private var filtreCubugu: some View {
        Group {
            if !sekme.sonuclar.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        Text("⌕").font(pxMono(14, .bold)).foregroundColor(t.soluk)
                        TextField("ip, port veya ülke ara", text: $arama)
                            .font(pxMono(12))
                            .foregroundColor(t.yazi)
                            .autocapitalization(.none)
                            .disableAutocorrection(true)
                        if !arama.isEmpty {
                            Button("✕") { arama = "" }
                                .font(pxMono(12, .bold))
                                .foregroundColor(t.soluk)
                                .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .pxPanel()

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            Menu {
                                ForEach(PxSira.allCases, id: \.self) { x in
                                    secenek(x.rawValue, siralama == x) { siralama = x }
                                }
                            } label: {
                                chipEtiket("SIRA", siralama.rawValue, aktif: siralama != .hiz)
                            }
                            Menu {
                                secenek("Hepsi", ulkeF == nil) { ulkeF = nil }
                                ForEach(ulkeler, id: \.self) { u in
                                    secenek(u, ulkeF == u) { ulkeF = u }
                                }
                            } label: {
                                chipEtiket("ÜLKE", ulkeF ?? "Hepsi", aktif: ulkeF != nil)
                            }
                            Menu {
                                ForEach(PxHiz.allCases, id: \.self) { x in
                                    secenek(x.rawValue, hizF == x) { hizF = x }
                                }
                            } label: {
                                chipEtiket("HIZ", hizF.rawValue, aktif: hizF != .hepsi)
                            }
                            Menu {
                                ForEach(PxAnon.allCases, id: \.self) { x in
                                    secenek(x.rawValue, anonF == x) { anonF = x }
                                }
                            } label: {
                                chipEtiket("ANONİM", anonF.rawValue, aktif: anonF != .hepsi)
                            }
                            Button {
                                favSadece.toggle()
                                Haptics.light()
                            } label: {
                                chipEtiket("★", favSadece ? "Sadece" : "Hepsi", aktif: favSadece)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
    }

    // MARK: Liste

    private var liste: some View {
        let l = gorunen
        let f = favler
        return VStack(spacing: 6) {
            if sekme.sonuclar.isEmpty && !sekme.calisiyor {
                bosDurum
            } else if !sekme.sonuclar.isEmpty {
                HStack {
                    PxEtiket(metin: "\(l.count) / \(sekme.sonuclar.count) proxy")
                    Spacer()
                    if filtreAktif {
                        Button("Filtreleri temizle") { filtreleriTemizle() }
                            .font(pxMono(10, .bold))
                            .foregroundColor(t.vurguYazi)
                            .buttonStyle(.plain)
                    }
                }
                if l.isEmpty {
                    Text("Filtreye uyan proxy yok.")
                        .font(pxMono(12))
                        .foregroundColor(t.soluk)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 6)
                } else {
                    sutunBasligi
                    LazyVStack(spacing: 6) {
                        ForEach(Array(l.enumerated()), id: \.element.id) { i, s in
                            ProxXSatir(
                                sira: i + 1,
                                s: s,
                                fav: f.contains(s.adres),
                                ac: { detay = ProxXDetayAnahtar(id: s.adres) },
                                kopyala: {
                                    UIPasteboard.general.string = s.adres
                                    Haptics.light()
                                    bildir("Kopyalandı: \(s.adres)")
                                },
                                favDegistir: { favDegistir(s.adres) }
                            )
                        }
                    }
                }
            }
        }
    }

    private var bosDurum: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Henüz liste yok.")
                .font(pxMono(12, .bold))
                .foregroundColor(t.yazi)
            Text("«Çek ve test et»e bas. Sonuçlar hız, ülke ve kararlılıkla listelenir; bir satıra dokunursan detay açılır.")
                .font(pxMono(11))
                .foregroundColor(t.soluk)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .pxPanel()
    }

    private var sutunBasligi: some View {
        HStack(spacing: 8) {
            Text("#").frame(width: 20, alignment: .leading)
            Text("ADRES").frame(maxWidth: .infinity, alignment: .leading)
            Text("ÜLKE").frame(width: 28)
            Text("KRR").frame(width: 28, alignment: .trailing)
            Text("MS").frame(width: 46, alignment: .trailing)
        }
        .font(pxMono(9, .bold))
        .foregroundColor(t.soluk)
        .padding(.horizontal, 10)
    }

    private var yapistirSayfasi: some View {
        ZStack {
            t.zemin.ignoresSafeArea()
            VStack(alignment: .leading, spacing: 12) {
                Text("LİSTENİ YAPIŞTIR")
                    .font(pxMono(14, .bold))
                    .foregroundColor(t.yazi)
                Text("Her satıra bir proxy: ip:port")
                    .font(pxMono(11))
                    .foregroundColor(t.soluk)
                TextEditor(text: $yapistirMetin)
                    .modifier(HideTextBackground())
                    .font(pxMono(13))
                    .foregroundColor(t.yazi)
                    .frame(minHeight: 220)
                    .padding(6)
                    .pxPanel()
                HStack(spacing: 10) {
                    Button("Panodan al") { yapistirMetin = UIPasteboard.general.string ?? "" }
                        .buttonStyle(PxDugme(dolu: false))
                    Button("Test et") {
                        let m = yapistirMetin
                        yapistirAc = false
                        ana { sekme.listeyiTestEt(metin: m) }
                    }
                    .buttonStyle(PxDugme(dolu: true))
                    .disabled(yapistirMetin.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                Button("Kapat") { yapistirAc = false }
                    .buttonStyle(PxDugme(dolu: false))
                Spacer()
            }
            .padding(16)
        }
    }
}

// MARK: - Satır

struct ProxXSatir: View {
    @Environment(\.proxXTema) private var t
    let sira: Int
    let s: ProxXSonuc
    let fav: Bool
    let ac: () -> Void
    let kopyala: () -> Void
    let favDegistir: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Text(String(format: "%02d", sira))
                .font(pxMono(10))
                .foregroundColor(t.soluk)
                .frame(width: 20, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    if fav {
                        Text("★").font(pxMono(11, .bold)).foregroundColor(t.orta)
                    }
                    Text(s.adres)
                        .font(pxMono(13, .semibold))
                        .foregroundColor(t.yazi)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                Text("\(s.cikisIP) · \(pxAnonKisa(s.anonimlik))")
                    .font(pxMono(9))
                    .foregroundColor(pxAnonRenk(s.anonimlik, t))
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(s.ulke ?? "—")
                .font(pxMono(11, .bold))
                .foregroundColor(t.soluk)
                .frame(width: 28)
            Text(s.kararlilik.map { String($0) } ?? "—")
                .font(pxMono(11, .bold))
                .foregroundColor(pxKararlilikRenk(s.kararlilik, t))
                .frame(width: 28, alignment: .trailing)
            Text("\(s.gecikmeMs)")
                .font(pxMono(12, .bold))
                .foregroundColor(t.gecikme(s.gecikmeMs))
                .frame(width: 46, alignment: .trailing)
        }
        .padding(.vertical, 9)
        .padding(.horizontal, 10)
        .pxPanel(vurgulu: fav)
        .contentShape(Rectangle())
        .onTapGesture { ac() }
        .contextMenu {
            Button("Adresi kopyala", action: kopyala)
            Button(fav ? "Favoriden çıkar" : "Favorile", action: favDegistir)
        }
    }
}

// MARK: - Detay

struct ProxXDetay: View {
    @ObservedObject var sekme: ProxXSekme
    let adres: String
    @Environment(\.proxXTema) private var t
    @Environment(\.presentationMode) private var pm
    @AppStorage("proxx_fav") private var favMetin: String = ""
    @State private var testDurum = ""
    @State private var testEdiyor = false
    @State private var toast: String? = nil

    private var s: ProxXSonuc? {
        sekme.sonuclar.first(where: { $0.adres == adres })
    }

    private var fav: Bool {
        Set(favMetin.split(separator: "\n").map { String($0) }).contains(adres)
    }

    private func favDegistir() {
        var f = Set(favMetin.split(separator: "\n").map { String($0) })
        if f.contains(adres) { f.remove(adres) } else { f.insert(adres) }
        favMetin = f.sorted().joined(separator: "\n")
        Haptics.light()
    }

    private func bildir(_ m: String) {
        toast = m
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) {
            if toast == m { toast = nil }
        }
    }

    private func tekrarTest() {
        guard !testEdiyor else { return }
        testEdiyor = true
        testDurum = "Test ediliyor…"
        Task { @MainActor in
            let r = await sekme.tekTest(adres: adres)
            testEdiyor = false
            if let r = r {
                testDurum = "Canlı · \(r.gecikmeMs) ms · çıkış \(r.cikisIP)"
                Haptics.success()
            } else {
                testDurum = "Ölü · yanıt yok veya IP gizlemiyor"
                Haptics.error()
            }
        }
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            t.zemin.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    ust
                    bilgiPaneli
                    gecmisPaneli
                    bicimler
                    eylemler
                    Button("Kapat") { pm.wrappedValue.dismiss() }
                        .buttonStyle(PxDugme(dolu: false))
                }
                .padding(16)
            }
            if let m = toast {
                Text(m)
                    .font(pxMono(12, .bold))
                    .foregroundColor(t.dolguYazisi)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(t.gradyan)
                    .cornerRadius(4)
                    .padding(.bottom, 18)
            }
        }
    }

    private var ust: some View {
        VStack(alignment: .leading, spacing: 4) {
            PxEtiket(metin: "\(sekme.tur.rawValue) proxy")
            Text(adres)
                .font(pxMono(20, .heavy))
                .foregroundColor(t.yazi)
            if let s = s, s.tunel == false {
                Text("HTTPS tüneli yok: HTTPS siteleri bu proxy'den geçmeyebilir.")
                    .font(pxMono(10))
                    .foregroundColor(t.uyari)
            }
        }
    }

    private func bilgi(_ ad: String, _ deger: String, renk: Color? = nil) -> some View {
        VStack(spacing: 0) {
            HStack {
                Text(ad).font(pxMono(11)).foregroundColor(t.soluk)
                Spacer()
                Text(deger).font(pxMono(12, .bold)).foregroundColor(renk ?? t.yazi)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            Rectangle().fill(t.cizgi).frame(height: 1)
        }
    }

    private var bilgiPaneli: some View {
        VStack(spacing: 0) {
            if let s = s {
                bilgi("Çıkış IP", s.cikisIP)
                bilgi("Ülke", s.ulke ?? "—")
                bilgi("Gecikme", "\(s.gecikmeMs) ms", renk: t.gecikme(s.gecikmeMs))
                bilgi("Kararlılık", s.kararlilik.map { "\($0)/100" } ?? "—", renk: pxKararlilikRenk(s.kararlilik, t))
                bilgi("Anonimlik", pxAnonKisa(s.anonimlik), renk: pxAnonRenk(s.anonimlik, t))
                bilgi("HTTPS tüneli", s.tunel == nil ? "—" : (s.tunel == true ? "çalışıyor" : "yok"))
            } else {
                bilgi("Durum", "listede yok")
            }
        }
        .pxPanel()
    }

    private var gecmisPaneli: some View {
        VStack(spacing: 0) {
            if let g = sekme.gecmis(adres) {
                bilgi("İlk görülme", PxZaman.goreli(g.ilk))
                bilgi("Son canlı", PxZaman.goreli(g.son))
                bilgi("Canlı çıkma", "\(g.canli)/\(g.deneme)  (\(Int((g.oran * 100).rounded()))%)")
            } else {
                bilgi("Geçmiş", "kayıt yok")
            }
        }
        .pxPanel()
    }

    private func kopyaSatiri(_ ad: String, _ deger: String) -> some View {
        Button {
            UIPasteboard.general.string = deger
            Haptics.light()
            bildir("Kopyalandı")
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                PxEtiket(metin: ad + " · dokun, kopyala")
                Text(deger)
                    .font(pxMono(12))
                    .foregroundColor(t.yazi)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
            .pxPanel()
        }
        .buttonStyle(.plain)
    }

    private var bicimler: some View {
        let onek = pxOnek(sekme.tur)
        let curl: String
        if sekme.tur == .socks5 {
            curl = "curl -x socks5h://\(adres) https://api.ipify.org"
        } else {
            curl = "curl -x http://\(adres) https://api.ipify.org"
        }
        return VStack(spacing: 8) {
            kopyaSatiri("ip:port", adres)
            kopyaSatiri("adres", onek + adres)
            kopyaSatiri("curl", curl)
        }
    }

    private var eylemler: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Button(testEdiyor ? "Test ediliyor…" : "Yeniden test et") { tekrarTest() }
                    .buttonStyle(PxDugme(dolu: true))
                    .disabled(testEdiyor)
                Button(fav ? "★ Favoriden çıkar" : "☆ Favorile") { favDegistir() }
                    .buttonStyle(PxDugme(dolu: false))
            }
            if !testDurum.isEmpty {
                Text(testDurum)
                    .font(pxMono(11))
                    .foregroundColor(testDurum.hasPrefix("Canlı") ? t.vurguYazi : t.hata)
            }
        }
    }
}

// MARK: - Kaynak ekle / yönet

struct ProxXKaynakEkle: View {
    let tur: ProxXTur
    @Environment(\.proxXTema) private var t
    @Environment(\.presentationMode) private var pm
    @State private var girdi = ""
    @State private var liste: [String] = []
    @State private var hata = ""

    private var anahtar: String { "proxx_ozel_" + tur.rawValue }

    private func yukle() {
        liste = UserDefaults.standard.stringArray(forKey: anahtar) ?? []
    }

    private func kaydet() {
        UserDefaults.standard.set(liste, forKey: anahtar)
    }

    private func ekle() {
        let g = girdi.trimmingCharacters(in: .whitespacesAndNewlines)
        guard g.hasPrefix("https://"), let u = URL(string: g), u.host != nil else {
            hata = "Adres https:// ile başlayan geçerli bir bağlantı olmalı."
            return
        }
        if liste.contains(g) {
            hata = "Bu kaynak zaten ekli."
            return
        }
        liste.append(g)
        kaydet()
        girdi = ""
        hata = ""
        Haptics.light()
    }

    private func sil(_ g: String) {
        liste.removeAll { $0 == g }
        kaydet()
    }

    var body: some View {
        ZStack {
            t.zemin.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("KENDİ KAYNAĞIN · \(tur.rawValue)")
                        .font(pxMono(14, .bold))
                        .foregroundColor(t.yazi)
                    Text("Her satırı ip:port (ya da tür://ip:port) olan düz metin bağlantısı ekle. Sonraki «Çek ve test et»te kullanılır. Yalnızca güvendiğin kaynağı ekle; gelen her proxy yine gerçek istekle test edilir.")
                        .font(pxMono(11))
                        .foregroundColor(t.soluk)
                        .fixedSize(horizontal: false, vertical: true)
                    TextField("https://…/liste.txt", text: $girdi)
                        .font(pxMono(12))
                        .foregroundColor(t.yazi)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                        .padding(10)
                        .pxPanel()
                    if !hata.isEmpty {
                        Text(hata).font(pxMono(11)).foregroundColor(t.hata)
                    }
                    Button("Ekle") { ekle() }
                        .buttonStyle(PxDugme(dolu: true))
                        .disabled(girdi.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    if liste.isEmpty {
                        Text("Eklenmiş kaynak yok.")
                            .font(pxMono(11))
                            .foregroundColor(t.soluk)
                    } else {
                        PxEtiket(metin: "Eklenenler")
                        ForEach(liste, id: \.self) { g in
                            HStack(spacing: 8) {
                                Text(g)
                                    .font(pxMono(11))
                                    .foregroundColor(t.yazi)
                                    .lineLimit(2)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                Button("Sil") { sil(g) }
                                    .font(pxMono(11, .bold))
                                    .foregroundColor(t.hata)
                                    .buttonStyle(.plain)
                            }
                            .padding(10)
                            .pxPanel()
                        }
                    }
                    Button("Kapat") { pm.wrappedValue.dismiss() }
                        .buttonStyle(PxDugme(dolu: false))
                }
                .padding(16)
            }
        }
        .onAppear { yukle() }
    }
}
