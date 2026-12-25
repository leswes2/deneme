import SwiftUI
import UIKit

// MARK: - Hesap formu (alanları kullanıcı kurar)
struct SifXHesapForm: View {
    @State private var h: SifXHesap
    @State private var alanlar: [SifXOzelAlan]
    let yeni: Bool
    let kaydet: (SifXHesap) -> Void
    let sil: () -> Void
    @Environment(\.presentationMode) private var pm
    @AppStorage("accentHex") private var accentHex = Theme.defaultHex
    @State private var silOnay = false

    private let oneriler: [(String, SifXAlanTur)] = [
        ("Kullanıcı adı", .metin), ("Şifre", .gizli), ("Site adresi", .link),
        ("Token", .gizli), ("API Key", .gizli), ("Not", .uzunNot)
    ]

    init(h: SifXHesap, yeni: Bool, kaydet: @escaping (SifXHesap) -> Void, sil: @escaping () -> Void) {
        _h = State(initialValue: h)
        _alanlar = State(initialValue: h.tumAlanlar)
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
                    SifXUstBar(baslik: yeni ? "YENİ KAYIT" : "KAYIT", aktif: gecerli,
                               iptal: { pm.wrappedValue.dismiss() },
                               kaydet: { kaydetVeKapat() })
                    SifXAlan(baslik: "Kayıt adı", metin: $h.platform, ipucu: "örn: Instagram, sunucum, proje")
                    SifXAlan(baslik: "Etiket", metin: $h.etiket, ipucu: "örn: sosyal, oyun")

                    ForEach($alanlar) { $a in
                        SifXAlanKart(alan: $a,
                                     yukari: { tasi(a.id, -1) },
                                     asagi: { tasi(a.id, 1) },
                                     kaldir: { alanlar.removeAll { $0.id == a.id } })
                    }

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(oneriler, id: \.0) { o in
                                Button {
                                    alanlar.append(SifXOzelAlan(ad: o.0, tur: o.1))
                                    Haptics.light()
                                } label: {
                                    Text("+ " + o.0)
                                        .font(sifXMono(11, .bold))
                                        .foregroundColor(accent)
                                        .padding(.horizontal, 10).padding(.vertical, 8)
                                        .overlay(SifXKesik(kesim: 6).stroke(accent.opacity(0.6), lineWidth: 1))
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(1)
                    }
                    SifXDugme(t: "+ KENDİ ALANINI EKLE", dolu: true) {
                        alanlar.append(SifXOzelAlan())
                        Haptics.light()
                    }

                    Toggle(isOn: $h.favori) {
                        Text("FAVORİ").font(sifXMono(12, .bold)).foregroundColor(sifXYazi)
                    }
                    .toggleStyle(SwitchToggleStyle(tint: accent))
                    if !gecerli {
                        Text("Kaydetmek için kayıt adı gerekli.").font(sifXMono(11)).foregroundColor(Color(hex: "F5A524"))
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

    private func tasi(_ id: UUID, _ yon: Int) {
        guard let i = alanlar.firstIndex(where: { $0.id == id }) else { return }
        let j = i + yon
        guard alanlar.indices.contains(j) else { return }
        alanlar.swapAt(i, j)
        Haptics.light()
    }

    private func kaydetVeKapat() {
        var x = h
        x.alanlar = alanlar.filter { !$0.deger.isEmpty || !$0.ad.isEmpty }
        // Eski sabit bilgiler artık alanlarda, iki kopya tutulmaz
        x.kullanici = ""
        x.sifre = ""
        x.site = ""
        x.notlar = ""
        x.tarih = Date()
        kaydet(x)
        Haptics.success()
        pm.wrappedValue.dismiss()
    }
}

// MARK: - Tek alan kartı
struct SifXAlanKart: View {
    @Binding var alan: SifXOzelAlan
    let yukari: () -> Void
    let asagi: () -> Void
    let kaldir: () -> Void
    @AppStorage("accentHex") private var accentHex = Theme.defaultHex
    @State private var gizle = true
    @State private var uzunluk = 20
    @State private var uretOnay = false

    var body: some View {
        let accent = sifXNeon(accentHex)
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 4) {
                TextField("alan başlığı", text: $alan.ad)
                    .font(sifXMono(12, .bold))
                    .foregroundColor(accent)
                    .disableAutocorrection(true)
                ikon("chevron.up", sifXSoluk, yukari)
                ikon("chevron.down", sifXSoluk, asagi)
                ikon("trash", Color(hex: "E5484D"), kaldir)
            }
            Menu {
                Picker("Tür", selection: $alan.tur) {
                    ForEach(SifXAlanTur.allCases, id: \.self) { t in
                        Text(t.ad).tag(t)
                    }
                }
            } label: {
                Text("TÜR: \(alan.tur.ad) ▾")
                    .font(sifXMono(10, .bold))
                    .foregroundColor(sifXSoluk)
                    .padding(.vertical, 4)
            }
            HStack(spacing: 8) {
                degerGirisi
                    .disableAutocorrection(true)
                    .autocapitalization(.none)
                    .font(sifXMono(14))
                    .foregroundColor(sifXYazi)
                if alan.tur == .gizli {
                    ikon(gizle ? "eye" : "eye.slash", sifXSoluk) { gizle.toggle() }
                }
                if alan.tur == .link && !alan.deger.isEmpty {
                    ikon("safari", accent) { linkAc() }
                }
                if !alan.deger.isEmpty {
                    ikon("doc.on.doc", accent) { SifXPano.kopyala(alan.deger) }
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 8)
            .background(SifXKesik(kesim: 8).fill(sifXBg))
            .overlay(SifXKesik(kesim: 8).stroke(accent.opacity(0.35), lineWidth: 1))

            if alan.tur == .gizli {
                SifXGucBar(sifre: alan.deger)
                HStack(spacing: 10) {
                    SifXDugme(t: "ÜRET") {
                        if alan.deger.isEmpty { uret() } else { uretOnay = true }
                    }
                    Stepper(value: $uzunluk, in: 8...64) {
                        Text("UZUNLUK \(uzunluk)").font(sifXMono(10, .bold)).foregroundColor(sifXSoluk)
                    }
                }
            }
        }
        .sifXKutu(accent)
        .alert("Mevcut değer değişsin mi?", isPresented: $uretOnay) {
            Button("Değiştir", role: .destructive) { uret() }
            Button("Vazgeç", role: .cancel) {}
        }
    }

    @ViewBuilder private var degerGirisi: some View {
        switch alan.tur {
        case .gizli:
            if gizle {
                SecureField("değer", text: $alan.deger)
            } else {
                TextField("değer", text: $alan.deger)
            }
        case .link:
            TextField("https://", text: $alan.deger)
                .keyboardType(.URL)
        case .uzunNot:
            if #available(iOS 16.0, *) {
                TextField("not", text: $alan.deger, axis: .vertical)
                    .lineLimit(3...10)
            } else {
                TextField("not", text: $alan.deger)
            }
        case .metin:
            TextField("değer", text: $alan.deger)
        }
    }

    private func ikon(_ ad: String, _ renk: Color, _ eylem: @escaping () -> Void) -> some View {
        Button(action: eylem) {
            Image(systemName: ad)
                .foregroundColor(renk)
                .padding(6)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func uret() {
        alan.deger = SifXUret.rastgele(uzunluk: uzunluk)
        gizle = false
        Haptics.light()
    }

    private func linkAc() {
        var s = alan.deger.trimmingCharacters(in: .whitespaces)
        if !s.contains("://") { s = "https://" + s }
        if let u = URL(string: s) { UIApplication.shared.open(u) }
    }
}
