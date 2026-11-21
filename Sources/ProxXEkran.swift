import SwiftUI
import UniformTypeIdentifiers

// MARK: - Renkler

enum ProxXRenk {
    static let zemin = Color(red: 0.043, green: 0.051, blue: 0.047)
    static let panel = Color(red: 0.075, green: 0.086, blue: 0.082)
    static let cizgi = Color(red: 0.145, green: 0.165, blue: 0.157)
    static let vurgu = Color(red: 0.72, green: 1.0, blue: 0.17)
    static let yazi = Color(white: 0.92)
    static let soluk = Color(white: 0.52)
    static let uyari = Color(red: 1.0, green: 0.55, blue: 0.2)

    static func gecikme(_ ms: Int) -> Color {
        if ms < 700 { return vurgu }
        if ms < 2000 { return Color(red: 1.0, green: 0.82, blue: 0.25) }
        return uyari
    }
}

private func proxXMono(_ boyut: CGFloat, _ agirlik: Font.Weight = .regular) -> Font {
    .system(size: boyut, weight: agirlik, design: .monospaced)
}

// MARK: - Buton stili

struct ProxXDugme: ButtonStyle {
    let dolu: Bool
    @Environment(\.isEnabled) private var aktif

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(proxXMono(13, .bold))
            .foregroundColor(dolu ? Color.black : ProxXRenk.vurgu)
            .padding(.vertical, 11)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity)
            .background(dolu ? ProxXRenk.vurgu : Color.clear)
            .overlay(
                RoundedRectangle(cornerRadius: 6)
                    .stroke(ProxXRenk.vurgu.opacity(dolu ? 0 : 0.55), lineWidth: 1)
            )
            .cornerRadius(6)
            .opacity(aktif ? (configuration.isPressed ? 0.7 : 1) : 0.35)
    }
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

// MARK: - Ana ekran

struct ProxXEkran: View {
    @StateObject private var socks5 = ProxXSekme(.socks5)
    @StateObject private var http = ProxXSekme(.http)
    @StateObject private var https = ProxXSekme(.https)
    @State private var secili: ProxXTur = .socks5

    private func sekme(_ t: ProxXTur) -> ProxXSekme {
        switch t {
        case .socks5: return socks5
        case .http: return http
        case .https: return https
        }
    }

    var body: some View {
        ZStack {
            ProxXRenk.zemin.ignoresSafeArea()
            VStack(spacing: 0) {
                baslik
                sekmeCubugu
                Rectangle().fill(ProxXRenk.cizgi).frame(height: 1)
                ProxXSekmeGorunum(sekme: sekme(secili))
                    .id(secili)
            }
        }
        .preferredColorScheme(.dark)
    }

    private var baslik: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Rectangle().fill(ProxXRenk.vurgu).frame(width: 5, height: 22)
                Text("PROXY")
                    .font(proxXMono(22, .heavy))
                    .foregroundColor(ProxXRenk.yazi)
            }
            Text("herkese açık listeler · gerçek istekle test")
                .font(proxXMono(11))
                .foregroundColor(ProxXRenk.soluk)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 10)
    }

    private var sekmeCubugu: some View {
        HStack(spacing: 0) {
            ForEach(ProxXTur.allCases) { t in
                let secildi = (t == secili)
                Button {
                    secili = t
                } label: {
                    VStack(spacing: 6) {
                        HStack(spacing: 5) {
                            Text(t.rawValue)
                                .font(proxXMono(14, .bold))
                            let n = sekme(t).sonuclar.count
                            if n > 0 {
                                Text("\(n)")
                                    .font(proxXMono(10, .bold))
                                    .foregroundColor(Color.black)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1)
                                    .background(secildi ? ProxXRenk.vurgu : ProxXRenk.soluk)
                                    .cornerRadius(3)
                            }
                        }
                        .foregroundColor(secildi ? ProxXRenk.vurgu : ProxXRenk.soluk)
                        Rectangle()
                            .fill(secildi ? ProxXRenk.vurgu : Color.clear)
                            .frame(height: 2)
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 8)
    }
}

// MARK: - Sekme içeriği

struct ProxXSekmeGorunum: View {
    @ObservedObject var sekme: ProxXSekme
    @AppStorage("proxx_hedef") private var hedef: Int = 40
    @State private var dosyaAc = false
    @State private var yapistirAc = false
    @State private var yapistirMetin = ""
    @State private var paylasim: ProxXPaylasim? = nil
    @State private var toast: String? = nil

    private let adetler = [10, 20, 30, 40, 50]

    private func ana(_ islem: @escaping @MainActor () -> Void) {
        Task { @MainActor in islem() }
    }

    private func bildir(_ m: String) {
        toast = m
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) {
            if toast == m { toast = nil }
        }
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    not
                    adetSecici
                    anaButonlar
                    ikinciButonlar
                    durumPaneli
                    liste
                }
                .padding(16)
            }
            if let t = toast {
                Text(t)
                    .font(proxXMono(12, .bold))
                    .foregroundColor(Color.black)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(ProxXRenk.vurgu)
                    .cornerRadius(6)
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
                    let metin = String(decoding: d, as: UTF8.self)
                    ana { sekme.listeyiTestEt(metin: metin) }
                } else {
                    bildir("Dosya okunamadı")
                }
            }
        }
        .sheet(item: $paylasim) { p in
            ProxXPaylasimSayfasi(ogeler: [p.url])
        }
        .sheet(isPresented: $yapistirAc) {
            yapistirSayfasi
        }
    }

    // MARK: Parçalar

    private var not: some View {
        HStack(alignment: .top, spacing: 10) {
            Rectangle().fill(ProxXRenk.uyari).frame(width: 3)
            Text("Ücretsiz proxy'ler çabuk ölür. Kullanmadan hemen önce yeniden test et. Gizli bilgi geçirme.")
                .font(proxXMono(11))
                .foregroundColor(ProxXRenk.soluk)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(10)
        .background(ProxXRenk.panel)
        .cornerRadius(6)
    }

    private var adetSecici: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("KAÇ PROXY?")
                .font(proxXMono(11, .bold))
                .foregroundColor(ProxXRenk.soluk)
            HStack(spacing: 8) {
                ForEach(adetler, id: \.self) { n in
                    let secildi = (n == hedef)
                    Button {
                        hedef = n
                    } label: {
                        Text("\(n)")
                            .font(proxXMono(14, .bold))
                            .foregroundColor(secildi ? Color.black : ProxXRenk.yazi)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .background(secildi ? ProxXRenk.vurgu : ProxXRenk.panel)
                            .overlay(
                                RoundedRectangle(cornerRadius: 6)
                                    .stroke(ProxXRenk.cizgi, lineWidth: secildi ? 0 : 1)
                            )
                            .cornerRadius(6)
                    }
                    .buttonStyle(.plain)
                    .disabled(sekme.calisiyor)
                }
            }
        }
    }

    private var anaButonlar: some View {
        HStack(spacing: 10) {
            if sekme.calisiyor {
                Button("Durdur") { ana { sekme.durdur() } }
                    .buttonStyle(ProxXDugme(dolu: true))
            } else {
                Button("Çek ve test et") { ana { sekme.cekVeTest(hedef: hedef) } }
                    .buttonStyle(ProxXDugme(dolu: true))
                Button("Yenile") { ana { sekme.yenile(hedef: hedef) } }
                    .buttonStyle(ProxXDugme(dolu: false))
            }
        }
    }

    private var ikinciButonlar: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Button("Yeniden test et") { ana { sekme.yenidenTest() } }
                    .buttonStyle(ProxXDugme(dolu: false))
                    .disabled(sekme.calisiyor || sekme.sonuclar.isEmpty)
                Menu {
                    Button("Dosyadan test et") { dosyaAc = true }
                    Button("Yapıştırarak test et") { yapistirAc = true }
                } label: {
                    Text("Kendi listem")
                        .font(proxXMono(13, .bold))
                        .foregroundColor(ProxXRenk.vurgu)
                        .padding(.vertical, 11)
                        .padding(.horizontal, 12)
                        .frame(maxWidth: .infinity)
                        .overlay(
                            RoundedRectangle(cornerRadius: 6)
                                .stroke(ProxXRenk.vurgu.opacity(0.55), lineWidth: 1)
                        )
                }
                .disabled(sekme.calisiyor)
                .opacity(sekme.calisiyor ? 0.35 : 1)
            }
            HStack(spacing: 10) {
                Button("Kopyala") {
                    UIPasteboard.general.string = sekme.kopyaMetni()
                    bildir("\(sekme.sonuclar.count) proxy kopyalandı")
                }
                .buttonStyle(ProxXDugme(dolu: false))
                .disabled(sekme.sonuclar.isEmpty)
                Button("Dosya / Paylaş") {
                    if let u = sekme.disaAktarDosyasi() {
                        paylasim = ProxXPaylasim(url: u)
                    } else {
                        bildir("Paylaşılacak liste yok")
                    }
                }
                .buttonStyle(ProxXDugme(dolu: false))
                .disabled(sekme.sonuclar.isEmpty)
            }
        }
    }

    private var durumPaneli: some View {
        VStack(alignment: .leading, spacing: 8) {
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Rectangle().fill(ProxXRenk.cizgi)
                    Rectangle()
                        .fill(ProxXRenk.vurgu)
                        .frame(width: g.size.width * CGFloat(min(max(sekme.ilerleme, 0), 1)))
                }
            }
            .frame(height: 3)
            Text(sekme.durumMesaji)
                .font(proxXMono(12))
                .foregroundColor(ProxXRenk.yazi)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 12) {
                if sekme.kaynakToplam > 0 {
                    Text("kaynak \(sekme.kaynakOk)/\(sekme.kaynakToplam)")
                }
                if let t = sekme.sonGuncelleme {
                    HStack(spacing: 4) {
                        Text(t, style: .relative)
                        Text("önce")
                    }
                }
            }
            .font(proxXMono(10))
            .foregroundColor(ProxXRenk.soluk)
        }
    }

    private var liste: some View {
        VStack(spacing: 6) {
            if sekme.sonuclar.isEmpty && !sekme.calisiyor {
                Text("Henüz liste yok. «Çek ve test et»e bas.")
                    .font(proxXMono(12))
                    .foregroundColor(ProxXRenk.soluk)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 6)
            }
            ForEach(Array(sekme.sonuclar.enumerated()), id: \.element.id) { i, s in
                ProxXSatir(sira: i + 1, s: s) { adres in
                    UIPasteboard.general.string = adres
                    bildir("Kopyalandı: \(adres)")
                }
            }
        }
    }

    private var yapistirSayfasi: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("LİSTENİ YAPIŞTIR")
                .font(proxXMono(14, .bold))
                .foregroundColor(ProxXRenk.yazi)
            Text("Her satıra bir proxy: ip:port")
                .font(proxXMono(11))
                .foregroundColor(ProxXRenk.soluk)
            TextEditor(text: $yapistirMetin)
                .font(proxXMono(13))
                .frame(minHeight: 220)
                .cornerRadius(6)
            HStack(spacing: 10) {
                Button("Panodan al") { yapistirMetin = UIPasteboard.general.string ?? "" }
                    .buttonStyle(ProxXDugme(dolu: false))
                Button("Test et") {
                    let m = yapistirMetin
                    yapistirAc = false
                    ana { sekme.listeyiTestEt(metin: m) }
                }
                .buttonStyle(ProxXDugme(dolu: true))
                .disabled(yapistirMetin.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            Button("Kapat") { yapistirAc = false }
                .buttonStyle(ProxXDugme(dolu: false))
            Spacer()
        }
        .padding(16)
        .background(ProxXRenk.zemin.ignoresSafeArea())
        .environment(\.colorScheme, .dark)
    }
}

// MARK: - Satır

struct ProxXSatir: View {
    let sira: Int
    let s: ProxXSonuc
    let kopyala: (String) -> Void

    var body: some View {
        HStack(spacing: 10) {
            Text(String(format: "%02d", sira))
                .font(proxXMono(11))
                .foregroundColor(ProxXRenk.soluk)
                .frame(width: 24, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                Text(s.adres)
                    .font(proxXMono(14, .semibold))
                    .foregroundColor(ProxXRenk.yazi)
                Text("çıkış " + s.cikisIP)
                    .font(proxXMono(10))
                    .foregroundColor(ProxXRenk.soluk)
            }
            Spacer()
            Text("\(s.gecikmeMs) ms")
                .font(proxXMono(13, .bold))
                .foregroundColor(ProxXRenk.gecikme(s.gecikmeMs))
        }
        .padding(.vertical, 9)
        .padding(.horizontal, 10)
        .background(ProxXRenk.panel)
        .overlay(
            RoundedRectangle(cornerRadius: 6)
                .stroke(ProxXRenk.cizgi, lineWidth: 1)
        )
        .cornerRadius(6)
        .contentShape(Rectangle())
        .onTapGesture { kopyala(s.adres) }
    }
}
