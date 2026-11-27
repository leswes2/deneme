// Sources/Saber/SBView.swift
import SwiftUI

struct SBBalon: Identifiable {
    let id = UUID()
    let benim: Bool
    let metin: String
    var konu: String = ""
    var kaynaklar: [SBOzet.Kaynak] = []
    var oy: Int = 0   // 0 yok, 1 beğendi, -1 beğenmedi
}

enum SBHedef: String, Hashable, Identifiable {
    case durum, hafiza, dersler, ogrendiklerim, ayarlar, ogret
    var id: String { rawValue }
}

struct SBView: View {
    @ObservedObject private var zeka = SBZeka.shared
    @ObservedObject private var tarayici = SBTarayici.shared
    @AppStorage("accentHex") private var accentHex = Theme.defaultHex
    @AppStorage(SBAyar.K.ad) private var adAyar = ""

    @State private var balonlar: [SBBalon] = []
    @State private var girdi = ""
    @State private var rapor: String? = nil
    @State private var basladi = false
    @State private var anahtarVar = false
    @State private var hedef: SBHedef? = nil
    @State private var klavye = false
    @State private var oncekiAranan = ""
    @State private var kaynakBalon: SBBalon? = nil

    private var ad: String {
        adAyar.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? SBAyar.varsayilanAd : SBAyar.ad
    }

    private var arananMetin: String {
        let a = "\(zeka.aranan)".trimmingCharacters(in: .whitespacesAndNewlines)
        if a.isEmpty || a == oncekiAranan { return "" }
        return a
    }

    var body: some View {
        let accent = Color(hex: accentHex)
        NavigationStack {
            VStack(spacing: 0) {
                ustSerit(accent)
                Divider()
                ScrollViewReader { sp in
                    ScrollView {
                        VStack(alignment: .leading, spacing: 10) {
                            if let r = rapor {
                                raporKarti(r, accent)
                            }
                            if !anahtarVar {
                                Button { hedef = .ayarlar } label: {
                                    Text("Dil modeli bağlı değil. Akıcı sohbet için Ayarlar'dan API anahtarı gir.")
                                        .font(.footnote)
                                        .foregroundColor(.orange)
                                        .padding(10)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .background(Color.orange.opacity(0.12))
                                        .cornerRadius(10)
                                }.buttonStyle(.plain)
                            }
                            ForEach(balonlar) { b in
                                balon(b, accent).id(b.id)
                            }
                            if zeka.dusunuyor {
                                Text(arananMetin.isEmpty ? "düşünüyor…" : "\(arananMetin) aranıyor…")
                                    .font(.footnote)
                                    .foregroundColor(.gray)
                                    .id("dusunuyor")
                            }
                            Color.clear.frame(height: 1).id("son")
                        }
                        .padding(12)
                    }
                    .onChange(of: balonlar.count) { _ in
                        withAnimation { sp.scrollTo("son", anchor: .bottom) }
                    }
                    .onChange(of: zeka.dusunuyor) { _ in
                        withAnimation { sp.scrollTo("son", anchor: .bottom) }
                    }
                }
                Divider()
                girisSatiri(accent)
                    .padding(.bottom, klavye ? 0 : 64)
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(item: $hedef) { h in
                switch h {
                case .durum: SBDurumEkrani()
                case .hafiza: SBHafizaEkrani()
                case .dersler: SBDerslerEkrani()
                case .ogrendiklerim: SBOgrendiklerimEkrani()
                case .ayarlar: SBAyarEkrani()
                case .ogret: SBOgretEkrani()
                }
            }
        }
        .sheet(item: $kaynakBalon) { b in
            kaynakListesi(b, Color(hex: accentHex))
        }
        .task {
            if basladi { return }
            basladi = true
            zeka.baglaTarayici()
            tarayici.yenile()
            gecmisiYukle()
            rapor = raporUret()
        }
        .onChange(of: hedef) { _ in
            anahtarVar = SBAnahtar.var_
        }
        .onAppear {
            anahtarVar = SBAnahtar.var_
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            klavye = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            klavye = false
        }
    }

    // MARK: Üst şerit

    private func ustSerit(_ accent: Color) -> some View {
        VStack(spacing: 6) {
            HStack(spacing: 10) {
                Text(ad)
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(accent)
                Spacer()
                Button {
                    Haptics.light()
                    if tarayici.calisiyor {
                        tarayici.durdur()
                    } else {
                        zeka.baglaTarayici()
                        tarayici.baslat()
                    }
                    tarayici.yenile()
                } label: {
                    Text(tarayici.calisiyor ? "Taramayı durdur" : "Taramayı başlat")
                        .font(.system(size: 12, weight: .semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(tarayici.calisiyor ? Color.red.opacity(0.2) : accent.opacity(0.2))
                        .foregroundColor(tarayici.calisiyor ? .red : accent)
                        .cornerRadius(8)
                }
                Menu {
                    Button("Durum / Rapor") { hedef = .durum }
                    Button("Hafıza") { hedef = .hafiza }
                    Button("Dersler") { hedef = .dersler }
                    Button("Öğrendiklerim") { hedef = .ogrendiklerim }
                    Button("Öğret") { hedef = .ogret }
                    Button("Ayarlar") { hedef = .ayarlar }
                    Button("Sohbeti temizle", role: .destructive) { sohbetiTemizle() }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.system(size: 22))
                        .foregroundColor(accent)
                }
            }
            HStack {
                Text(tarayici.durum)
                    .font(.system(size: 11))
                    .foregroundColor(.gray)
                    .lineLimit(1)
                Spacer()
                Text("bugün \(tarayici.bugunSayisi) · olgu \(tarayici.olguSayisi)")
                    .font(.system(size: 11))
                    .foregroundColor(.gray)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    // MARK: Rapor kartı

    private func raporKarti(_ r: String, _ accent: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Siz yokken ne öğrendim")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(accent)
                Spacer()
                Button {
                    rapor = nil
                } label: {
                    Image(systemName: "xmark.circle.fill").foregroundColor(.gray)
                }
            }
            Text(r)
                .font(.system(size: 13))
        }
        .padding(10)
        .background(accent.opacity(0.1))
        .cornerRadius(12)
    }

    // MARK: Balon

    private func balon(_ b: SBBalon, _ accent: Color) -> some View {
        VStack(alignment: b.benim ? .trailing : .leading, spacing: 4) {
            HStack {
                if b.benim { Spacer(minLength: 40) }
                Text(b.metin)
                    .font(.system(size: 15))
                    .padding(10)
                    .background(b.benim ? accent.opacity(0.25) : Color.gray.opacity(0.18))
                    .cornerRadius(14)
                    .textSelection(.enabled)
                if !b.benim { Spacer(minLength: 40) }
            }
            if !b.benim && !b.kaynaklar.isEmpty {
                HStack(spacing: 8) {
                    Button {
                        Haptics.light()
                        kaynakBalon = b
                    } label: {
                        Text("\(b.konu.isEmpty ? "Konu" : b.konu) araştırıldı · \(b.kaynaklar.count) site")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(accent)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(accent.opacity(0.12))
                            .cornerRadius(8)
                    }
                    .buttonStyle(.plain)

                    Button {
                        oyVer(b, 1)
                    } label: {
                        Image(systemName: b.oy == 1 ? "hand.thumbsup.fill" : "hand.thumbsup")
                            .font(.system(size: 15))
                            .foregroundColor(b.oy == 1 ? .green : .gray)
                            .padding(6)
                    }
                    .buttonStyle(.plain)
                    .disabled(b.oy != 0)

                    Button {
                        oyVer(b, -1)
                    } label: {
                        Image(systemName: b.oy == -1 ? "hand.thumbsdown.fill" : "hand.thumbsdown")
                            .font(.system(size: 15))
                            .foregroundColor(b.oy == -1 ? .red : .gray)
                            .padding(6)
                    }
                    .buttonStyle(.plain)
                    .disabled(b.oy != 0)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: b.benim ? .trailing : .leading)
    }

    // MARK: Kaynak listesi

    private func kaynakListesi(_ b: SBBalon, _ accent: Color) -> some View {
        NavigationStack {
            List {
                ForEach(Array(b.kaynaklar.enumerated()), id: \.offset) { _, k in
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(k.host)")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundColor(accent)
                        Text("\(k.url)")
                            .font(.system(size: 12))
                            .foregroundColor(.gray)
                            .textSelection(.enabled)
                        Text("güven: \(k.guven)")
                            .font(.system(size: 12))
                    }
                    .padding(.vertical, 2)
                }
            }
            .navigationTitle(b.konu.isEmpty ? "Kaynaklar" : b.konu)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Kapat") { kaynakBalon = nil }
                }
            }
        }
    }

    // MARK: Giriş

    private func girisSatiri(_ accent: Color) -> some View {
        HStack(spacing: 8) {
            TextField("Mesaj yaz", text: $girdi, axis: .vertical)
                .lineLimit(1...4)
                .padding(8)
                .background(Color.gray.opacity(0.15))
                .cornerRadius(10)
            Button {
                gonder()
            } label: {
                Image(systemName: "arrow.up.circle.fill")
                    .font(.system(size: 30))
                    .foregroundColor(girdi.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || zeka.dusunuyor ? .gray : accent)
            }
            .disabled(girdi.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || zeka.dusunuyor)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }

    // MARK: Eylemler

    /// 👍/👎: cevapta kullanılan sitelerin puanını günceller. Her cevaba bir kez.
    private func oyVer(_ b: SBBalon, _ yon: Int) {
        guard let i = balonlar.firstIndex(where: { $0.id == b.id }) else { return }
        if balonlar[i].oy != 0 { return }
        Haptics.light()
        let delta = yon > 0 ? 0.05 : -0.1
        var hostlar: [String] = []
        for k in balonlar[i].kaynaklar where k.kullanildi {
            if !k.host.isEmpty && !hostlar.contains(k.host) { hostlar.append(k.host) }
        }
        for h in hostlar {
            SBBilgi.hostPuaniGuncelle(h, delta)
        }
        balonlar[i].oy = yon
    }

    private func gonder() {
        let t = girdi.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { return }
        Haptics.light()
        girdi = ""
        balonlar.append(SBBalon(benim: true, metin: t))
        oncekiAranan = "\(zeka.aranan)".trimmingCharacters(in: .whitespacesAndNewlines)
        Task {
            let c = await zeka.sohbet(t)
            let yeniAranan = "\(zeka.aranan)".trimmingCharacters(in: .whitespacesAndNewlines)
            var balon = SBBalon(benim: false, metin: c)
            if !yeniAranan.isEmpty && yeniAranan != oncekiAranan && !zeka.sonKaynaklar.isEmpty {
                balon.konu = yeniAranan
                balon.kaynaklar = zeka.sonKaynaklar
            }
            balonlar.append(balon)
            anahtarVar = SBAnahtar.var_
        }
    }

    private func sohbetiTemizle() {
        SBVeri.shared.calistir("DELETE FROM konusma")
        balonlar = []
    }

    private func gecmisiYukle() {
        let satirlar = SBVeri.shared.sor("SELECT rol, icerik FROM konusma ORDER BY id DESC LIMIT 30")
        balonlar = satirlar.reversed().map {
            SBBalon(benim: $0.s("rol") == "kullanici", metin: $0.s("icerik"))
        }
    }

    private func raporUret() -> String? {
        let v = SBVeri.shared
        let simdi = SBBilgi.simdi()
        let son = Double(v.metaOku("sb_son_acilis") ?? "") ?? 0
        v.metaYaz("sb_son_acilis", String(simdi))
        if son == 0 {
            return "İlk açılış. Karşılaştırılacak geçmiş yok."
        }
        let olguN = v.sor("SELECT COUNT(*) AS n FROM olgu WHERE zaman > ?", [son]).first?.i("n") ?? 0
        let sayfaN = v.sor("SELECT COUNT(*) AS n FROM sayfa WHERE zaman > ?", [son]).first?.i("n") ?? 0
        if olguN == 0 && sayfaN == 0 {
            return "veri yok (yeni bilgi gelmedi; uygulama kapalıyken tarama olmaz)"
        }
        var s = "\(sayfaN) yeni sayfa, \(olguN) yeni olgu."
        let ornek = v.sor("SELECT metin FROM olgu WHERE zaman > ? ORDER BY onem DESC LIMIT 3", [son])
        for o in ornek {
            s += "\n• " + String(o.s("metin").prefix(140))
        }
        return s
    }
}
