import SwiftUI
import UIKit

// MARK: - Renkler / yardımcılar
let sifXBg = Color(hex: "07090C")
let sifXPanelRenk = Color(hex: "0E1218")
let sifXCizgi = Color(hex: "232B35")
let sifXYazi = Color(hex: "EAF0F7")
let sifXSoluk = Color(hex: "7F8B99")

func sifXMono(_ s: CGFloat, _ w: Font.Weight = .regular) -> Font {
    .system(size: s, weight: w, design: .monospaced)
}

// Vurgu rengini neon parlaklığa çeker
func sifXNeon(_ hex: String) -> Color {
    var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
    UIColor(Color(hex: hex)).getHue(&h, saturation: &s, brightness: &b, alpha: &a)
    let sat: CGFloat = s < 0.2 ? s : max(s, 0.85)
    return Color(hue: Double(h), saturation: Double(sat), brightness: 1.0)
}

// İki köşesi kesik şekil
struct SifXKesik: Shape {
    var kesim: CGFloat = 10
    func path(in r: CGRect) -> Path {
        var p = Path()
        let c = min(kesim, min(r.width, r.height) / 2)
        p.move(to: CGPoint(x: r.minX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX - c, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.minY + c))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX + c, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY - c))
        p.closeSubpath()
        return p
    }
}

extension View {
    func sifXKutu(_ accent: Color) -> some View {
        self.padding(14)
            .background(SifXKesik(kesim: 14).fill(sifXPanelRenk))
            .overlay(SifXKesik(kesim: 14).stroke(accent.opacity(0.55), lineWidth: 1))
            .shadow(color: accent.opacity(0.18), radius: 10)
    }
    func sifXToastKatman() -> some View { modifier(SifXToastKatman()) }
}

// MARK: - Arka plan
struct SifXArka: View {
    @AppStorage("accentHex") private var accentHex = Theme.defaultHex
    var body: some View {
        let a = sifXNeon(accentHex)
        ZStack {
            LinearGradient(colors: [Color(hex: "05070A"), Color(hex: "0C1016")], startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [a.opacity(0.20), Color.clear], center: .topLeading, startRadius: 0, endRadius: 380)
            RadialGradient(colors: [a.opacity(0.10), Color.clear], center: .bottomTrailing, startRadius: 0, endRadius: 320)
        }
        .ignoresSafeArea()
    }
}

// MARK: - Bildirim katmanı
struct SifXToastKatman: ViewModifier {
    @ObservedObject private var t = SifXToast.shared
    @AppStorage("accentHex") private var accentHex = Theme.defaultHex
    func body(content: Content) -> some View {
        let accent = sifXNeon(accentHex)
        return content.overlay(
            VStack {
                Spacer()
                if let m = t.mesaj {
                    Text(m)
                        .font(sifXMono(12, .bold))
                        .foregroundColor(Color(hex: "05070A"))
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .background(SifXKesik(kesim: 8).fill(accent))
                        .shadow(color: accent.opacity(0.7), radius: 12)
                        .padding(.bottom, 30)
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
        let accent = sifXNeon(accentHex)
        Button(action: eylem) {
            Text(t)
                .font(sifXMono(12, .bold))
                .kerning(1.5)
                .foregroundColor(dolu ? Color(hex: "05070A") : accent)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(SifXKesik(kesim: 8).fill(dolu ? accent : accent.opacity(0.08)))
                .overlay(SifXKesik(kesim: 8).stroke(accent, lineWidth: 1))
                .contentShape(SifXKesik(kesim: 8))
                .shadow(color: accent.opacity(dolu ? 0.6 : 0.35), radius: dolu ? 10 : 6)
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
                    Rectangle().fill(g.renk)
                        .frame(width: geo.size.width * CGFloat(g.oran))
                        .shadow(color: g.renk.opacity(0.8), radius: 4)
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
        let accent = sifXNeon(accentHex)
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
                        Image(systemName: gizle ? "eye" : "eye.slash").foregroundColor(sifXSoluk).padding(4)
                    }.buttonStyle(.plain)
                }
                if kopya && !metin.isEmpty {
                    Button { SifXPano.kopyala(metin) } label: {
                        Image(systemName: "doc.on.doc").foregroundColor(accent).padding(4)
                    }.buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 11)
            .background(SifXKesik(kesim: 8).fill(sifXBg))
            .overlay(SifXKesik(kesim: 8).stroke(accent.opacity(0.35), lineWidth: 1))
        }
    }
}

struct SifXUstBar: View {
    let baslik: String
    let aktif: Bool
    let iptal: () -> Void
    let kaydet: () -> Void
    @AppStorage("accentHex") private var accentHex = Theme.defaultHex
    var body: some View {
        let accent = sifXNeon(accentHex)
        HStack {
            Button(action: iptal) {
                Text("İPTAL").font(sifXMono(12, .bold)).foregroundColor(sifXSoluk).padding(8)
            }.buttonStyle(.plain)
            Spacer()
            Text(baslik).font(sifXMono(13, .bold)).kerning(2).foregroundColor(sifXYazi)
                .shadow(color: accent.opacity(0.7), radius: 6)
            Spacer()
            Button(action: kaydet) {
                Text("KAYDET").font(sifXMono(12, .bold)).foregroundColor(accent).padding(8)
            }
            .buttonStyle(.plain)
            .opacity(aktif ? 1 : 0.35)
            .disabled(!aktif)
        }
    }
}

struct SifXKartGorsel: View {
    let k: SifXKart
    let accent: Color
    var kopya = false
    var body: some View {
        let baslik = k.ad.isEmpty ? (k.banka.isEmpty ? "KART" : k.banka) : k.ad
        let gosterNo = SifXFmt.rakamlar(k.numara).isEmpty ? "•••• •••• •••• ••••" : SifXFmt.maske(k.numara)
        let rakamVar = !SifXFmt.rakamlar(k.numara).isEmpty
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(baslik.uppercased()).font(sifXMono(12, .bold)).kerning(1).foregroundColor(accent)
                Spacer()
                if k.favori {
                    Image(systemName: "star.fill").font(.system(size: 12)).foregroundColor(accent)
                }
                if kopya && rakamVar {
                    Button { SifXPano.kopyala(SifXFmt.rakamlar(k.numara)) } label: {
                        Image(systemName: "doc.on.doc").font(.system(size: 14)).foregroundColor(accent).padding(4)
                    }.buttonStyle(.plain)
                }
            }
            RoundedRectangle(cornerRadius: 4)
                .fill(LinearGradient(colors: [accent, accent.opacity(0.4)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 38, height: 27)
            Text(gosterNo).font(sifXMono(18, .bold)).foregroundColor(sifXYazi)
                .shadow(color: accent.opacity(0.5), radius: 4)
            HStack {
                Text(k.sahip.isEmpty ? "KART SAHİBİ" : k.sahip.uppercased())
                    .font(sifXMono(11)).foregroundColor(sifXSoluk).lineLimit(1)
                Spacer()
                Text(k.skt.isEmpty ? "AA/YY" : k.skt).font(sifXMono(12, .bold)).foregroundColor(sifXYazi)
            }
        }
        .padding(16)
        .background(SifXKesik(kesim: 18).fill(LinearGradient(colors: [accent.opacity(0.28), Color(hex: "0A0D12")], startPoint: .topLeading, endPoint: .bottomTrailing)))
        .overlay(SifXKesik(kesim: 18).stroke(accent.opacity(0.85), lineWidth: 1.2))
        .shadow(color: accent.opacity(0.4), radius: 12)
        .contentShape(SifXKesik(kesim: 18))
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

    var body: some View {
        ZStack {
            SifXArka()
            if acik {
                SifXIcerik(kilitle: { kilitle() })
            } else {
                kilitEkrani
            }
        }
        .environment(\.colorScheme, .dark)
        .onChange(of: phase) { p in
            if p == .background { kilitle() }
        }
    }

    private var kilitEkrani: some View {
        let accent = sifXNeon(accentHex)
        return VStack(spacing: 18) {
            ZStack {
                SifXKesik(kesim: 22).fill(accent.opacity(0.08)).frame(width: 110, height: 110)
                SifXKesik(kesim: 22).stroke(accent, lineWidth: 1.5).frame(width: 110, height: 110)
                Image(systemName: "lock.fill").font(.system(size: 42)).foregroundColor(accent)
            }
            .shadow(color: accent.opacity(0.6), radius: 18)
            Text("ŞİFRELER").font(sifXMono(22, .bold)).kerning(4).foregroundColor(sifXYazi)
                .shadow(color: accent.opacity(0.8), radius: 8)
            Text("Kilitli. Açmak için butona bas.").font(sifXMono(12)).foregroundColor(sifXSoluk)
            if !mesaj.isEmpty {
                Text(mesaj).font(sifXMono(12)).foregroundColor(Color(hex: "E5484D")).multilineTextAlignment(.center)
            }
            SifXDugme(t: "KİLİDİ AÇ", dolu: true) { ac() }.frame(width: 210)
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
        let accent = sifXNeon(accentHex)
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                ustBaslik(accent)
                if let h = store.hata {
                    Text(h).font(sifXMono(11)).foregroundColor(Color(hex: "E5484D"))
                }
                guclendirKart(accent)
                sekmeBar(accent)
                aramaAlani(accent)
                if sekme == 0 { hesapListesi(accent) } else { kartListesi(accent) }
                SifXDugme(t: sekme == 0 ? "+ HESAP EKLE" : "+ KART EKLE", dolu: true) {
                    if sekme == 0 { sayfa = SifXSayfa.hesap(SifXHesap()) }
                    else { sayfa = SifXSayfa.kart(SifXKart()) }
                }
            }
            .padding(16)
            .padding(.bottom, 20)
        }
        .sheet(item: $sayfa) { s in sayfaIcerik(s) }
        .sifXToastKatman()
    }

    private func ustBaslik(_ accent: Color) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text("ŞİFRELER").font(sifXMono(22, .bold)).kerning(4).foregroundColor(sifXYazi)
                    .shadow(color: accent.opacity(0.8), radius: 8)
                Text("\(store.hesaplar.count) HESAP · \(store.kartlar.count) KART")
                    .font(sifXMono(10, .bold)).kerning(1).foregroundColor(accent)
            }
            Spacer()
            Button { kilitle() } label: {
                ZStack {
                    SifXKesik(kesim: 8).fill(accent.opacity(0.08))
                    SifXKesik(kesim: 8).stroke(accent, lineWidth: 1)
                    Image(systemName: "lock.fill").foregroundColor(accent)
                }
                .frame(width: 42, height: 42)
                .shadow(color: accent.opacity(0.5), radius: 6)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }

    // Şifre güçlendir
    private func uret() {
        if girdi.isEmpty {
            secenekler = [SifXSecenek(baslik: "RASTGELE", aciklama: "Şifre yazmadığın için sadece rastgele üretildi.", deger: SifXUret.rastgele(uzunluk: 24))]
            SifXToast.shared.goster("Şifre yazmadın, rastgele üretildi")
        } else {
            secenekler = SifXUret.guclendir(girdi)
            SifXToast.shared.goster("3 seçenek hazır")
        }
        Haptics.light()
    }

    private func guclendirKart(_ accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("ŞİFRE GÜÇLENDİR").font(sifXMono(12, .bold)).kerning(2).foregroundColor(accent)
                .shadow(color: accent.opacity(0.7), radius: 5)
            SifXAlan(baslik: "Şifreni yaz", metin: $girdi, ipucu: "güçlendirilecek şifre", monoYazi: true, gizlenebilir: true)
            if !girdi.isEmpty { SifXGucBar(sifre: girdi) }
            SifXDugme(t: "3 SEÇENEK ÜRET", dolu: true) { uret() }
            ForEach(secenekler) { s in secenekSatiri(s, accent) }
        }
        .sifXKutu(accent)
    }

    private func secenekSatiri(_ s: SifXSecenek, _ accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(s.baslik).font(sifXMono(11, .bold)).kerning(1).foregroundColor(sifXYazi)
            Text(s.deger).font(sifXMono(14, .bold)).foregroundColor(accent)
                .shadow(color: accent.opacity(0.45), radius: 4)
                .fixedSize(horizontal: false, vertical: true)
            SifXGucBar(sifre: s.deger)
            Text(s.aciklama).font(sifXMono(10)).foregroundColor(sifXSoluk).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                SifXDugme(t: "KOPYALA") { SifXPano.kopyala(s.deger) }
                SifXDugme(t: "HESABA EKLE") { sayfa = SifXSayfa.hesap(SifXHesap(sifre: s.deger)) }
            }
        }
        .padding(12)
        .background(SifXKesik(kesim: 10).fill(sifXBg))
        .overlay(SifXKesik(kesim: 10).stroke(accent.opacity(0.35), lineWidth: 1))
    }

    private func sekmeBar(_ accent: Color) -> some View {
        HStack(spacing: 10) {
            sekmeDugme("HESAPLAR", store.hesaplar.count, 0, accent)
            sekmeDugme("KARTLAR", store.kartlar.count, 1, accent)
        }
    }

    private func sekmeDugme(_ t: String, _ n: Int, _ i: Int, _ accent: Color) -> some View {
        let sec = sekme == i
        return Button { sekme = i; Haptics.light() } label: {
            Text("\(t) · \(n)")
                .font(sifXMono(12, .bold)).kerning(1)
                .foregroundColor(sec ? Color(hex: "05070A") : accent)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 11)
                .background(SifXKesik(kesim: 8).fill(sec ? accent : accent.opacity(0.06)))
                .overlay(SifXKesik(kesim: 8).stroke(accent.opacity(sec ? 1 : 0.4), lineWidth: 1))
                .contentShape(SifXKesik(kesim: 8))
                .shadow(color: accent.opacity(sec ? 0.55 : 0), radius: 8)
        }
        .buttonStyle(.plain)
    }

    private func aramaAlani(_ accent: Color) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundColor(accent)
            TextField("ara", text: $ara)
                .font(sifXMono(14)).foregroundColor(sifXYazi)
                .disableAutocorrection(true).autocapitalization(.none)
        }
        .padding(12)
        .background(SifXKesik(kesim: 8).fill(sifXBg))
        .overlay(SifXKesik(kesim: 8).stroke(accent.opacity(0.35), lineWidth: 1))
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
        VStack(spacing: 10) {
            if filtreliHesaplar.isEmpty {
                Text("Kayıt yok.").font(sifXMono(12)).foregroundColor(sifXSoluk)
            }
            ForEach(filtreliHesaplar) { h in hesapSatiri(h, accent) }
        }
    }

    private func hesapSatiri(_ h: SifXHesap, _ accent: Color) -> some View {
        let harf = String(h.platform.prefix(1)).uppercased()
        return HStack(spacing: 12) {
            ZStack {
                SifXKesik(kesim: 8).fill(accent.opacity(0.12))
                SifXKesik(kesim: 8).stroke(accent.opacity(0.8), lineWidth: 1)
                Text(harf.isEmpty ? "?" : harf).font(sifXMono(18, .bold)).foregroundColor(accent)
            }
            .frame(width: 42, height: 42)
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
        .padding(12)
        .background(SifXKesik(kesim: 12).fill(sifXPanelRenk))
        .overlay(SifXKesik(kesim: 12).stroke(accent.opacity(0.4), lineWidth: 1))
        .shadow(color: accent.opacity(0.12), radius: 6)
        .contentShape(SifXKesik(kesim: 12))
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
        VStack(spacing: 14) {
            if filtreliKartlar.isEmpty {
                Text("Kayıt yok.").font(sifXMono(12)).foregroundColor(sifXSoluk)
            }
            ForEach(filtreliKartlar) { k in
                SifXKartGorsel(k: k, accent: accent, kopya: true)
                    .onTapGesture { sayfa = SifXSayfa.kart(k) }
            }
        }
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
    @AppStorage("accentHex") private var accentHex = Theme.defaultHex
    @State private var silOnay = false
    @State private var uzunluk = 20
    @State private var uretilen = ""

    init(h: SifXHesap, yeni: Bool, kaydet: @escaping (SifXHesap) -> Void, sil: @escaping () -> Void) {
        _h = State(initialValue: h)
        self.yeni = yeni
        self.kaydet = kaydet
        self.sil = sil
    }

    var body: some View {
        let accent = sifXNeon(accentHex)
        let gecerli = !h.platform.trimmingCharacters(in: .whitespaces).isEmpty
        ZStack {
            SifXArka()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    SifXUstBar(baslik: yeni ? "YENİ HESAP" : "HESAP", aktif: gecerli,
                               iptal: { pm.wrappedValue.dismiss() },
                               kaydet: {
                                   var x = h
                                   x.tarih = Date()
                                   kaydet(x)
                                   Haptics.success()
                                   pm.wrappedValue.dismiss()
                               })
                    SifXAlan(baslik: "Platform", metin: $h.platform, ipucu: "örn: Instagram")
                    SifXAlan(baslik: "Kullanıcı adı / e-posta", metin: $h.kullanici, ipucu: "kullanıcı adı", kopya: true)
                    SifXAlan(baslik: "Şifre", metin: $h.sifre, ipucu: "şifre", monoYazi: true, gizlenebilir: true, kopya: true)
                    SifXGucBar(sifre: h.sifre)
                    HStack(spacing: 12) {
                        SifXDugme(t: "ŞİFRE ÜRET", dolu: true) {
                            let p = SifXUret.rastgele(uzunluk: uzunluk)
                            h.sifre = p
                            uretilen = p
                            Haptics.light()
                            SifXToast.shared.goster("Şifre üretildi ve forma yazıldı")
                        }
                        Stepper(value: $uzunluk, in: 8...64) {
                            Text("UZUNLUK \(uzunluk)").font(sifXMono(11, .bold)).foregroundColor(sifXSoluk)
                        }
                    }
                    if !uretilen.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("ÜRETİLEN ŞİFRE").font(sifXMono(10, .bold)).kerning(1).foregroundColor(sifXSoluk)
                            Text(uretilen).font(sifXMono(16, .bold)).foregroundColor(accent)
                                .shadow(color: accent.opacity(0.5), radius: 4)
                                .fixedSize(horizontal: false, vertical: true)
                            SifXDugme(t: "KOPYALA") { SifXPano.kopyala(uretilen) }
                        }
                        .sifXKutu(accent)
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
    @AppStorage("accentHex") private var accentHex = Theme.defaultHex
    @State private var silOnay = false

    init(k: SifXKart, yeni: Bool, kaydet: @escaping (SifXKart) -> Void, sil: @escaping () -> Void) {
        _k = State(initialValue: k)
        self.yeni = yeni
        self.kaydet = kaydet
        self.sil = sil
    }

    var body: some View {
        let accent = sifXNeon(accentHex)
        let gecerli = !k.ad.trimmingCharacters(in: .whitespaces).isEmpty || !SifXFmt.rakamlar(k.numara).isEmpty
        let noBag = Binding<String>(get: { k.numara }, set: { k.numara = SifXFmt.grupla($0) })
        let sktBag = Binding<String>(get: { k.skt }, set: { k.skt = SifXFmt.sktBicim($0) })
        let cvvBag = Binding<String>(get: { k.cvv }, set: { k.cvv = SifXFmt.cvvBicim($0) })
        let hane = SifXFmt.rakamlar(k.numara).count
        ZStack {
            SifXArka()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    SifXUstBar(baslik: yeni ? "YENİ KART" : "KART", aktif: gecerli,
                               iptal: { pm.wrappedValue.dismiss() },
                               kaydet: {
                                   var x = k
                                   x.tarih = Date()
                                   kaydet(x)
                                   Haptics.success()
                                   pm.wrappedValue.dismiss()
                               })
                    SifXKartGorsel(k: k, accent: accent)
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
