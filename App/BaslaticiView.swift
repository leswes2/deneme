// App/BaslaticiView.swift
import SwiftUI

struct BslKisayol: Identifiable, Codable {
    var id = UUID()
    var ad: String
    var adres: String
    var renk: Int
    var boyut: Int
}

enum BslRenkler {
    static let liste: [(String, Color)] = [
        ("Kırmızı", Color(red: 1.0, green: 0.1, blue: 0.15)),
        ("Mavi", Color(red: 0.1, green: 0.6, blue: 1.0)),
        ("Yeşil", Color(red: 0.1, green: 1.0, blue: 0.4)),
        ("Mor", Color(red: 0.7, green: 0.3, blue: 1.0)),
        ("Pembe", Color(red: 1.0, green: 0.2, blue: 0.7)),
        ("Sarı", Color(red: 1.0, green: 0.9, blue: 0.1))
    ]

    static func renk(_ i: Int) -> Color {
        liste[min(max(i, 0), liste.count - 1)].1
    }
}

enum BslHazir {
    static let liste: [(String, String)] = [
        ("Telefon", "tel://"),
        ("Mesajlar", "sms://"),
        ("Müzik", "music://"),
        ("Notlar", "mobilenotes://"),
        ("Hava Durumu", "weather://"),
        ("Borsa", "stocks://"),
        ("Bul", "findmy://"),
        ("Ev", "x-hm://"),
        ("Podcast'ler", "podcasts://"),
        ("Kitaplar", "ibooks://"),
        ("Fitness", "fitness://"),
        ("Dosyalar", "shareddocuments://"),
        ("Freeform", "freeform://"),
        ("iTunes Store", "itms://"),
        ("İpuçları", "tips://"),
        ("Geri Bildirim", "applefeedback://"),
        ("Haritalar", "maps://"),
        ("Google Maps", "comgooglemaps://"),
        ("ChatGPT", "chatgpt://"),
        ("Instagram", "instagram://"),
        ("Roblox", "roblox://"),
        ("WhatsApp", "whatsapp://"),
        ("YouTube", "youtube://"),
        ("TikTok", "tiktok://"),
        ("Telegram", "tg://"),
        ("Snapchat", "snapchat://"),
        ("X (Twitter)", "twitter://"),
        ("Spotify", "spotify://"),
        ("Ayarlar", "app-settings:"),
        ("LiveContainer", "livecontainer://"),
        ("SideStore", "sidestore://")
    ]
}

func bslAdresCoz(_ ham: String) -> URL? {
    let s = ham.trimmingCharacters(in: .whitespacesAndNewlines)
    if s.isEmpty { return nil }
    var tam = s
    if !s.contains(":") {
        tam = s.contains(".") ? "https://" + s : s + "://"
    }
    if let u = URL(string: tam) { return u }
    if let kodlu = tam.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) {
        return URL(string: kodlu)
    }
    return nil
}

final class BslDepo: ObservableObject {
    @Published var liste: [BslKisayol] = [] {
        didSet { kaydet() }
    }
    private let anahtar = "bslKisayollar"

    init() {
        if let veri = UserDefaults.standard.data(forKey: anahtar),
           let l = try? JSONDecoder().decode([BslKisayol].self, from: veri) {
            liste = l
        }
    }

    private func kaydet() {
        if let veri = try? JSONEncoder().encode(liste) {
            UserDefaults.standard.set(veri, forKey: anahtar)
        }
    }
}

struct BaslaticiView: View {
    @StateObject private var depo = BslDepo()
    @State private var duzenlenen: BslKisayol?
    @State private var parla = false
    @Environment(\.openURL) private var openURL

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            ScrollView {
                if depo.liste.isEmpty {
                    Text("Buton yok. Sağ üstteki + ile ekle.")
                        .foregroundColor(.gray)
                        .padding(.top, 80)
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 12)], spacing: 12) {
                    ForEach(depo.liste) { k in
                        kutu(k)
                    }
                }
                .padding()
            }
        }
        .navigationTitle("Başlatıcı")
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    duzenlenen = BslKisayol(ad: "", adres: "", renk: 0, boyut: 0)
                } label: {
                    Image(systemName: "plus")
                }
            }
        }
        .sheet(item: $duzenlenen) { k in
            BslDuzenleView(kisayol: k) { sonuc in
                kaydet(sonuc)
            }
        }
        .onAppear {
            withAnimation(.easeInOut(duration: 1.4).repeatForever(autoreverses: true)) {
                parla = true
            }
        }
    }

    func kaydet(_ k: BslKisayol) {
        if let i = depo.liste.firstIndex(where: { $0.id == k.id }) {
            depo.liste[i] = k
        } else {
            depo.liste.append(k)
        }
    }

    func ac(_ k: BslKisayol) {
        if let u = bslAdresCoz(k.adres) {
            openURL(u)
        }
    }

    func kutu(_ k: BslKisayol) -> some View {
        let renk = BslRenkler.renk(k.renk)
        let yukseklik: CGFloat = k.boyut == 0 ? 70 : (k.boyut == 1 ? 110 : 160)
        let yaziBoyu: CGFloat = k.boyut == 2 ? 22 : 16
        return Button {
            ac(k)
        } label: {
            ZStack {
                RoundedRectangle(cornerRadius: 16)
                    .fill(Color.black)
                RoundedRectangle(cornerRadius: 16)
                    .stroke(renk, lineWidth: 2)
                    .shadow(color: renk, radius: parla ? 12 : 4)
                Text(k.ad)
                    .font(.system(size: yaziBoyu, weight: .bold))
                    .foregroundColor(renk)
                    .shadow(color: renk, radius: parla ? 8 : 2)
                    .multilineTextAlignment(.center)
                    .padding(6)
            }
            .frame(height: yukseklik)
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button {
                duzenlenen = k
            } label: {
                Label("Düzenle", systemImage: "pencil")
            }
            Button(role: .destructive) {
                depo.liste.removeAll { $0.id == k.id }
            } label: {
                Label("Sil", systemImage: "trash")
            }
        }
    }
}

struct BslDuzenleView: View {
    @State var kisayol: BslKisayol
    let bitti: (BslKisayol) -> Void
    @Environment(\.dismiss) private var kapat

    var body: some View {
        NavigationView {
            Form {
                Section("Hazır uygulama") {
                    Menu("Listeden seç") {
                        ForEach(0..<BslHazir.liste.count, id: \.self) { i in
                            Button(BslHazir.liste[i].0) {
                                kisayol.ad = BslHazir.liste[i].0
                                kisayol.adres = BslHazir.liste[i].1
                            }
                        }
                    }
                }
                Section("Ad") {
                    TextField("Ad", text: $kisayol.ad)
                }
                Section("Adres") {
                    TextField("https://... veya instagram://", text: $kisayol.adres)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Text("Listede olmayan uygulama için onun adres şemasını yaz.")
                        .font(.footnote)
                        .foregroundColor(.gray)
                }
                Section("Renk") {
                    Picker("Renk", selection: $kisayol.renk) {
                        ForEach(0..<BslRenkler.liste.count, id: \.self) { i in
                            Text(BslRenkler.liste[i].0).tag(i)
                        }
                    }
                }
                Section("Boyut") {
                    Picker("Boyut", selection: $kisayol.boyut) {
                        Text("Küçük").tag(0)
                        Text("Orta").tag(1)
                        Text("Büyük").tag(2)
                    }
                    .pickerStyle(.segmented)
                }
            }
            .navigationTitle("Buton")
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button("İptal") { kapat() }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Kaydet") {
                        bitti(kisayol)
                        kapat()
                    }
                    .disabled(kisayol.ad.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}
