import SwiftUI
import UIKit

// MARK: - Renkler / yardımcılar
let sifXBg = Color(hex: "0B0D10")
let sifXPanelRenk = Color(hex: "12161B")
let sifXCizgi = Color(hex: "262D36")
let sifXYazi = Color(hex: "E6EAF0")
let sifXSoluk = Color(hex: "7C8794")

func sifXMono(_ s: CGFloat, _ w: Font.Weight = .regular) -> Font {
    .system(size: s, weight: w, design: .monospaced)
}

extension View {
    func sifXKutu() -> some View {
        self.padding(12).background(sifXPanelRenk).overlay(Rectangle().stroke(sifXCizgi, lineWidth: 1))
    }
    func sifXToastKatman() -> some View { modifier(SifXToastKatman()) }
}

struct SifXToastKatman: ViewModifier {
    @ObservedObject private var t = SifXToast.shared
    @AppStorage("accentHex") private var accentHex = Theme.defaultHex
    func body(content: Content) -> some View {
        content.overlay(
            VStack {
                Spacer()
                if let m = t.mesaj {
                    Text(m)
                        .font(sifXMono(12, .bold))
                        .foregroundColor(sifXBg)
                        .padding(.horizontal, 14).padding(.vertical, 8)
                        .background(Color(hex: accentHex))
                        .padding(.bottom, 28)
                        .transition(.opacity)
                }
            }
            .allowsHitTesting(false)
            .animation(.easeOut(duration: 0.15), value: t.mesaj)
        )
    }
}

// MARK: - Bileşenler
struct SifXDugme: View {
    let t: String
    var dolu = false
    let eylem: () -> Void
    @AppStorage("accentHex") private var accentHex = Theme.defaultHex
    var body: some View {
        let accent = Color(hex: accentHex)
        Button(action: eylem) {
            Text(t)
                .font(sifXMono(12, .bold))
                .kerning(1)
                .foregroundColor(dolu ? sifXBg : accent)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 11)
                .background(dolu ? accent : Color.clear)
                .overlay(Rectangle().stroke(accent, lineWidth: 1))
                .shadow(color: accent.opacity(0.25), radius: 6)
        }
        .buttonStyle(.plain)
    }
}

struct SifXGucBar: View {
    let sifre: String
    var body: some View {
        let g = SifXGuc.olc(sifre)
        HStack(spacing: 8) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Rectangle().fill(sifXCizgi)
                    Rectangle().fill(g.renk).frame(width: geo.size.width * CGFloat(g.oran))
                }
            }
            .frame(height: 4)
            Text(g.etiket).font(sifXMono(10, .bold)).foregroundColor(g.renk)
        }
    }
}

struct SifXAlan: View {
    let baslik: String
    @Binding var metin: String
    var ipucu: String = ""
    var klavye: UIKeyboardType = .default
    var monoYazi = false
    var gizlenebilir = false
    var kopya = false
    @State private var gizle = true
    @AppStorage("accentHex") private var accentHex = Theme.defaultHex

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(baslik.uppercased())
                .font(sifXMono(10, .bold)).kerning(1).foregroundColor(sifXSoluk)
            HStack(spacing: 10) {
                Group {
                    if gizlenebilir && gizle {
                        SecureField(ipucu, text: $metin)
                    } else {
                        TextField(ipucu, text: $metin)
                    }
                }
                .keyboardType(klavye)
                .disableAutocorrection(true)
                .autocapitalization(.none)
                .font(monoYazi ? sifXMono(15) : Font.system(size: 15))
                .foregroundColor(sifXYazi)
                if gizlenebilir {
                    Button { gizle.toggle() } label: {
                        Image(systemName: gizle ? "eye" : "eye.slash").foregroundColor(sifXSoluk)
                    }.buttonStyle(.plain)
                }
                if kopya && !metin.isEmpty {
                    Button { SifXPano.kopyala(metin) } label: {
                        Image(systemName: "doc.on.doc").foregroundColor(Color(hex: accentHex))
                    }.buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10).padding(.vertical, 10)
            .background(sifXBg)
            .overlay(Rectangle().stroke(sifXCizgi, lineWidth: 1))
        }
    }
}

enum SifXSayfa: Identifiable {
    case hesap(SifXHesap)
    case kart(SifXKart)
    var id: String {
        switch self {
        case .hesap(let h): return "h" + h.id.uuidString
        case .kart(let k): return "k" + k.id.uuidString
        }
    }
}

// MARK: - Ana ekran (kilit)
struct SifXView: View {
    let active: Bool
    @AppStorage("accentHex") private var accentHex = Theme.defaultHex
    @Environment(\.scenePhase) private var phase
    @State private var acik = false
    @State private var mesaj = ""
    @State private var sorgu = false
    @State private var yenidenSor = false

    var body: some View {
        ZStack {
            sifXBg.ignoresSafeArea()
            if acik {
                SifXIcerik(kilitle: { kilitle() })
            } else {
                kilitEkrani
            }
        }
        .environment(\.colorScheme, .dark)
        .onChange(of: active) { a in
            if a { ac() } else { kilitle() }
        }
        .onChange(of: phase) { p in
            if p == .background {
                yenidenSor = active
                kilitle()
            } else if p == .active && yenidenSor {
                yenidenSor = false
                if active && !acik { ac() }
            }
        }
    }

    private var kilitEkrani: some View {
        let accent = Color(hex: accentHex)
        return VStack(spacing: 16) {
            Image(systemName: "lock.fill").font(.system(size: 34)).foregroundColor(accent)
            Text("ŞİFRELER").font(sifXMono(18, .bold)).kerning(3).foregroundColor(sifXYazi)
            if !mesaj.isEmpty {
                Text(mesaj).font(sifXMono(12)).foregroundColor(sifXSoluk).multilineTextAlignment(.center)
            }
            SifXDugme(t: "AÇ", dolu: true) { ac() }.frame(width: 160)
        }
        .padding(24)
    }

    private func kilitle() {
        acik = false
        SifXStore.shared.temizle()
    }

    private func ac() {
        if sorgu || acik { return }
        sorgu = true
        mesaj = ""
        SifXKilit.dogrula { ok, m in
            sorgu = false
            if ok {
                SifXStore.shared.yukle()
                acik = true
                Haptics.success()
            } else {
                mesaj = m
                Haptics.error()
            }
        }
    }
}

// MARK: - İçerik
struct SifXIcerik: View {
    let kilitle: () -> Void
    @ObservedObject private var store = SifXStore.shared
    @AppStorage("accentHex") private var accentHex = Theme.defaultHex
    @State private var sekme = 0
    @State private var ara = ""
    @State private var girdi = ""
    @State private var secenekler: [SifXSecenek] = []
    @State private var sayfa: SifXSayfa? = nil

    var body: some View {
        let accent = Color(hex: accentHex)
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Text("ŞİFRELER").font(sifXMono(18, .bold)).kerning(3).foregroundColor(sifXYazi)
                    Spacer()
                    Button { kilitle() } label: {
                        Image(systemName: "lock.fill").foregroundColor(accent).padding(6)
                    }.buttonStyle(.plain)
                }
                if let h = store.hata {
                    Text(h).font(sifXMono(11)).foregroundColor(Color(hex: "E5484D"))
                }
                guclendirKart(accent)
                sekmeBar(accent)
                aramaAlani
                if sekme == 0 { hesapListesi(accent) } else { kartListesi(accent) }
                SifXDugme(t: sekme == 0 ? "+ HESAP EKLE" : "+ KART EKLE", dolu: true) {
                    if sekme == 0 { sayfa = SifXSayfa.hesap(SifXHesap()) }
                    else { sayfa = SifXSayfa.kart(SifXKart()) }
                }
            }
            .padding(16)
        }
        .sheet(item: $sayfa) { s in sayfaIcerik(s) }
        .sifXToastKatman()
    }

    // Şifre güçlendir
    private func guclendirKart(_ accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("ŞİFRE GÜÇLENDİR").font(sifXMono(12, .bold)).kerning(1).foregroundColor(accent)
            SifXAlan(baslik: "Şifreni yaz", metin: $girdi, ipucu: "güçlendirilecek şifre", monoYazi: true, gizlenebilir: true)
            if !girdi.isEmpty { SifXGucBar(sifre: girdi) }
            SifXDugme(t: "3 SEÇENEK ÜRET") {
                secenekler = SifXUret.guclendir(girdi)
                Haptics.light()
            }
            ForEach(secenekler) { s in secenekSatiri(s, accent) }
        }
        .sifXKutu()
    }

    private func secenekSatiri(_ s: SifXSecenek, _ accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(s.baslik).font(sifXMono(11, .bold)).foregroundColor(sifXYazi)
            Text(s.deger).font(sifXMono(14)).foregroundColor(accent).fixedSize(horizontal: false, vertical: true)
            SifXGucBar(sifre: s.deger)
            Text(s.aciklama).font(sifXMono(10)).foregroundColor(sifXSoluk).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                SifXDugme(t: "KOPYALA") { SifXPano.kopyala(s.deger) }
                SifXDugme(t: "HESABA EKLE") { sayfa = SifXSayfa.hesap(SifXHesap(sifre: s.deger)) }
            }
        }
        .padding(10)
        .background(sifXBg)
        .overlay(Rectangle().stroke(sifXCizgi, lineWidth: 1))
    }

    private func sekmeBar(_ accent: Color) -> some View {
        HStack(spacing: 0) {
            sekmeDugme("HESAPLAR (\(store.hesaplar.count))", 0, accent)
            sekmeDugme("KARTLAR (\(store.kartlar.count))", 1, accent)
        }
    }

    private func sekmeDugme(_ t: String, _ i: Int, _ accent: Color) -> some View {
        Button { sekme = i; Haptics.light() } label: {
            VStack(spacing: 6) {
                Text(t).font(sifXMono(12, .bold)).foregroundColor(sekme == i ? accent : sifXSoluk)
                Rectangle().fill(sekme == i ? accent : sifXCizgi).frame(height: 2)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
    }

    private var aramaAlani: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundColor(sifXSoluk)
            TextField("ara", text: $ara)
                .font(sifXMono(14)).foregroundColor(sifXYazi)
                .disableAutocorrection(true).autocapitalization(.none)
        }
        .padding(10).background(sifXBg)
        .overlay(Rectangle().stroke(sifXCizgi, lineWidth: 1))
    }

    // Hesaplar
    private var filtreliHesaplar: [SifXHesap] {
        let l = store.hesaplar.filter { h in
            ara.isEmpty || h.platform.localizedCaseInsensitiveContains(ara)
                || h.kullanici.localizedCaseInsensitiveContains(ara)
                || h.etiket.localizedCaseInsensitiveContains(ara)
                || h.site.localizedCaseInsensitiveContains(ara)
        }
        return l.sorted { a, b in
            if a.favori != b.favori { return a.favori }
            return a.platform.localizedCaseInsensitiveCompare(b.platform) == .orderedAscending
        }
    }

    private func hesapListesi(_ accent: Color) -> some View {
        VStack(spacing: 8) {
            if filtreliHesaplar.isEmpty {
                Text("Kayıt yok.").font(sifXMono(12)).foregroundColor(sifXSoluk)
            }
            ForEach(filtreliHesaplar) { h in hesapSatiri(h, accent) }
        }
    }

    private func hesapSatiri(_ h: SifXHesap, _ accent: Color) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(h.platform.isEmpty ? "(adsız)" : h.platform).font(sifXMono(14, .bold)).foregroundColor(sifXYazi)
                if !h.kullanici.isEmpty { Text(h.kullanici).font(sifXMono(12)).foregroundColor(sifXSoluk) }
                if !h.etiket.isEmpty { Text("#" + h.etiket).font(sifXMono(10)).foregroundColor(accent) }
            }
            Spacer()
            if h.favori { Image(systemName: "star.fill").font(.system(size: 12)).foregroundColor(accent) }
            if !h.sifre.isEmpty {
                Button { SifXPano.kopyala(h.sifre) } label: {
                    Image(systemName: "key.fill").foregroundColor(accent).padding(8)
                }.buttonStyle(.plain)
            }
        }
        .padding(.vertical, 10).padding(.trailing, 6).padding(.leading, 14)
        .background(sifXPanelRenk)
        .overlay(Rectangle().stroke(sifXCizgi, lineWidth: 1))
        .overlay(Rectangle().fill(accent).frame(width: 3), alignment: .leading)
        .contentShape(Rectangle())
        .onTapGesture { sayfa = SifXSayfa.hesap(h) }
    }

    // Kartlar
    private var filtreliKartlar: [SifXKart] {
        let l = store.kartlar.filter { k in
            ara.isEmpty || k.ad.localizedCaseInsensitiveContains(ara)
                || k.banka.localizedCaseInsensitiveContains(ara)
                || k.sahip.localizedCaseInsensitiveContains(ara)
        }
        return l.sorted { a, b in
            if a.favori != b.favori { return a.favori }
            return a.ad.localizedCaseInsensitiveCompare(b.ad) == .orderedAscending
        }
    }

    private func kartListesi(_ accent: Color) -> some View {
        VStack(spacing: 8) {
            if filtreliKartlar.isEmpty {
                Text("Kayıt yok.").font(sifXMono(12)).foregroundColor(sifXSoluk)
            }
            ForEach(filtreliKartlar) { k in kartSatiri(k, accent) }
        }
    }

    private func kartSatiri(_ k: SifXKart, _ accent: Color) -> some View {
        let baslik = k.ad.isEmpty ? (k.banka.isEmpty ? "Kart" : k.banka) : k.ad
        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text(baslik).font(sifXMono(14, .bold)).foregroundColor(sifXYazi)
                Text(SifXFmt.maske(k.numara)).font(sifXMono(12)).foregroundColor(sifXSoluk)
                if !k.skt.isEmpty { Text("SKT " + k.skt).font(sifXMono(10)).foregroundColor(accent) }
            }
            Spacer()
            if k.favori { Image(systemName: "star.fill").font(.system(size: 12)).foregroundColor(accent) }
            if !k.numara.isEmpty {
                Button { SifXPano.kopyala(SifXFmt.rakamlar(k.numara)) } label: {
                    Image(systemName: "creditcard.fill").foregroundColor(accent).padding(8)
                }.buttonStyle(.plain)
            }
        }
        .padding(.vertical, 10).padding(.trailing, 6).padding(.leading, 14)
        .background(sifXPanelRenk)
        .overlay(Rectangle().stroke(sifXCizgi, lineWidth: 1))
        .overlay(Rectangle().fill(accent).frame(width: 3), alignment: .leading)
        .contentShape(Rectangle())
        .onTapGesture { sayfa = SifXSayfa.kart(k) }
    }

    @ViewBuilder private func sayfaIcerik(_ s: SifXSayfa) -> some View {
        switch s {
        case .hesap(let h):
            SifXHesapForm(h: h,
                          yeni: !store.hesaplar.contains(where: { $0.id == h.id }),
                          kaydet: { store.ekleHesap($0) },
                          sil: { store.silHesap(h.id) })
        case .kart(let k):
            SifXKartForm(k: k,
                         yeni: !store.kartlar.contains(where: { $0.id == k.id }),
                         kaydet: { store.ekleKart($0) },
                         sil: { store.silKart(k.id) })
        }
    }
}

// MARK: - Hesap formu
struct SifXHesapForm: View {
    @State private var h: SifXHesap
    let yeni: Bool
    let kaydet: (SifXHesap) -> Void
    let sil: () -> Void
    @Environment(\.presentationMode) private var pm
    @AppStorage("accentHex") private var accentHex = Theme.defineHexPlaceholder
    @State private var silOnay = false
    @State private var uzunluk = 20

    init(h: SifXHesap, yeni: Bool, kaydet: @escaping (SifXHesap) -> Void, sil: @escaping () -> Void) {
        _h = State(initialValue: h)
        self.yeni = yeni
        self.kaydet = kaydet
        self.sil = sil
    }

    var body: some View {
        let accent = Color(hex: accentHex)
        let gecerli = !h.platform.trimmingCharacters(in: .whitespaces).isEmpty
        ZStack {
            sifXBg.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Button { pm.wrappedValue.dismiss() } label: {
                            Text("İPTAL").font(sifXMono(12, .bold)).foregroundColor(sifXSoluk)
                        }.buttonStyle(.plain)
                        Spacer()
                        Text(yeni ? "YENİ HESAP" : "HESAP").font(sifXMono(13, .bold)).kerning(2).foregroundColor(sifXYazi)
                        Spacer()
                        Button {
                            var x = h
                            x.tarih = Date()
                            kaydet(x)
                            Haptics.success()
                            pm.wrappedValue.dismiss()
                        } label: {
                            Text("KAYDET").font(sifXMono(12, .bold)).foregroundColor(accent)
                        }
                        .buttonStyle(.plain)
                        .opacity(gecerli ? 1 : 0.35)
                        .disabled(!gecerli)
                    }
                    SifXAlan(baslik: "Platform", metin: $h.platform, ipucu: "örn: Instagram")
                    SifXAlan(baslik: "Kullanıcı adı / e-posta", metin: $h.kullanici, ipucu: "kullanıcı adı", kopya: true)
                    SifXAlan(baslik: "Şifre", metin: $h.sifre, ipucu: "şifre", monoYazi: true, gizlenebilir: true, kopya: true)
                    SifXGucBar(sifre: h.sifre)
                    HStack(spacing: 10) {
                        SifXDugme(t: "ÜRET") { h.sifre = SifXUret.rastgele(uzunluk: uzunluk); Haptics.light() }
                        Stepper(value: $uzunluk, in: 8...64) {
                            Text("UZUNLUK \(uzunluk)").font(sifXMono(11, .bold)).foregroundColor(sifXSoluk)
                        }
                    }
                    SifXAlan(baslik: "Site adresi", metin: $h.site, ipucu: "https://", klavye: .URL)
                    SifXAlan(baslik: "Etiket", metin: $h.etiket, ipucu: "örn: sosyal, oyun")
                    SifXAlan(baslik: "Not", metin: $h.notlar, ipucu: "not")
                    Toggle(isOn: $h.favori) {
                        Text("FAVORİ").font(sifXMono(12, .bold)).foregroundColor(sifXYazi)
                    }
                    .toggleStyle(SwitchToggleStyle(tint: accent))
                    if !gecerli {
                        Text("Kaydetmek için platform adı gerekli.").font(sifXMono(11)).foregroundColor(Color(hex: "F5A524"))
                    }
                    if !yeni {
                        SifXDugme(t: "SİL") { silOnay = true }
                    }
                }
                .padding(16)
            }
        }
        .environment(\.colorScheme, .dark)
        .alert("Silinsin mi?", isPresented: $silOnay) {
            Button("Sil", role: .destructive) {
                sil()
                pm.wrappedValue.dismiss()
            }
            Button("Vazgeç", role: .cancel) {}
        }
        .sifXToastKatman()
    }
}

// MARK: - Kart formu
struct SifXKartForm: View {
    @State private var k: SifXKart
    let yeni: Bool
    let kaydet: (SifXKart) -> Void
    let sil: () -> Void
    @Environment(\.presentationMode) private var pm
    @AppStorage("accentHex") private var accentHex = Theme.defineHexPlaceholder
    @State private var silOnay = false

    init(k: SifXKart, yeni: Bool, kaydet: @escaping (SifXKart) -> Void, sil: @escaping () -> Void) {
        _k = State(initialValue: k)
        self.yeni = yeni
        self.kaydet = kaydet
        self.sil = sil
    }

    var body: some View {
        let accent = Color(hex: accentHex)
        let gecerli = !k.ad.trimmingCharacters(in: .whitespaces).isEmpty || !SifXFmt.rakamlar(k.numara).isEmpty
        let noBag = Binding<String>(get: { k.numara }, set: { k.numara = SifXFmt.grupla($0) })
        let sktBag = Binding<String>(get: { k.skt }, set: { k.skt = SifXFmt.sktBicim($0) })
        let cvvBag = Binding<String>(get: { k.cvv }, set: { k.cvv = SifXFmt.cvvBicim($0) })
        let hane = SifXFmt.rakamlar(k.numara).count
        ZStack {
            sifXBg.ignoresSafeArea()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Button { pm.wrappedValue.dismiss() } label: {
                            Text("İPTAL").font(sifXMono(12, .bold)).foregroundColor(sifXSoluk)
                        }.buttonStyle(.plain)
                        Spacer()
                        Text(yeni ? "YENİ KART" : "KART").font(sifXMono(13, .bold)).kerning(2).foregroundColor(sifXYazi)
                        Spacer()
                        Button {
                            var x = k
                            x.tarih = Date()
                            kaydet(x)
                            Haptics.success()
                            pm.wrappedValue.dismiss()
                        } label: {
                            Text("KAYDET").font(sifXMono(12, .bold)).foregroundColor(accent)
                        }
                        .buttonStyle(.plain)
                        .opacity(gecerli ? 1 : 0.35)
                        .disabled(!gecerli)
                    }
                    SifXAlan(baslik: "Kart adı", metin: $k.ad, ipucu: "örn: Maaş kartı")
                    SifXAlan(baslik: "Kart sahibi", metin: $k.sahip, ipucu: "kartın üzerindeki isim", kopya: true)
                    SifXAlan(baslik: "Kart numarası", metin: noBag, ipucu: "0000 0000 0000 0000", klavye: .numberPad, monoYazi: true, kopya: true)
                    if hane > 0 {
                        if SifXFmt.luhn(k.numara) {
                            Text("✓ numara doğru biçimde (\(hane) hane)").font(sifXMono(11)).foregroundColor(Color(hex: "30A46C"))
                        } else {
                            Text("✗ numara hatalı veya eksik (\(hane) hane)").font(sifXMono(11)).foregroundColor(Color(hex: "E5484D"))
                        }
                    }
                    HStack(alignment: .top, spacing: 10) {
                        SifXAlan(baslik: "Son kullanma", metin: sktBag, ipucu: "AA/YY", klavye: .numberPad, monoYazi: true, kopya: true)
                        SifXAlan(baslik: "CVV", metin: cvvBag, ipucu: "000", klavye: .numberPad, monoYazi: true, gizlenebilir: true, kopya: true)
                    }
                    if let u = SifXFmt.sktUyari(k.skt) {
                        Text("✗ " + u).font(sifXMono(11)).foregroundColor(Color(hex: "E5484D"))
                    }
                    if !k.cvv.isEmpty && k.cvv.count < 3 {
                        Text("✗ CVV 3 veya 4 hane olmalı").font(sifXMono(11)).foregroundColor(Color(hex: "E5484D"))
                    }
                    SifXAlan(baslik: "Banka", metin: $k.banka, ipucu: "banka adı")
                    SifXAlan(baslik: "Not", metin: $k.notlar, ipucu: "not")
                    Toggle(isOn: $k.favori) {
                        Text("FAVORİ").font(sifXMono(12, .bold)).foregroundColor(sifXYazi)
                    }
                    .toggleStyle(SwitchToggleStyle(tint: accent))
                    if !gecerli {
                        Text("Kaydetmek için kart adı veya numara gerekli.").font(sifXMono(11)).foregroundColor(Color(hex: "F5A524"))
                    }
                    if !yeni {
                        SifXDugme(t: "SİL") { silOnay = true }
                    }
                }
                .padding(16)
            }
        }
        .environment(\.colorScheme, .dark)
        .alert("Silinsin mi?", isPresented: $silOnay) {
            Button("Sil", role: .destructive) {
                sil()
                pm.wrappedValue.dismiss()
            }
            Button("Vazgeç", role: .cancel) {}
        }
        .sifXToastKatman()
    }
}
