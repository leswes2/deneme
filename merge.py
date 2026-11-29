#!/usr/bin/env python3
"""Orijinal 3 Swift dosyasini (DarkIP / DarkPort / DarkExif) olduklari gibi okuyup birlestirir.
Cikti: Sources/DarkIP.swift, Sources/DarkPort.swift, Sources/DarkExif.swift
Orijinaller repo kokune veya Originals/ klasorune yuklenebilir; dosya adi onemli degil (icerikten taninir).
Surum numaralari (DARK_IP v27.x, dark_port v5.x.x) artik sabit degil: her surumle calisir."""
import re, sys, pathlib

ROOT = pathlib.Path(__file__).resolve().parent
OUT = ROOT / "Sources"
errors, warns = [], []

def rep(t, old, new, name, count=1, critical=True):
    if old not in t:
        (errors if critical else warns).append(f"[{name}] bulunamadi: {old[:80]!r}")
        return t
    return t.replace(old, new, count)

def rrep(t, pat, new, name, flags=0, critical=True):
    t2, n = re.subn(pat, new, t, count=1, flags=flags)
    if n == 0:
        (errors if critical else warns).append(f"[{name}] regex bulunamadi: {pat[:80]!r}")
    return t2

def strip_main(t, name):
    i = t.find("@main")
    if i < 0:
        errors.append(f"[{name}] @main bulunamadi"); return t
    tail = t[i:]
    if not re.match(r"@main\s*struct\s+\w+\s*:\s*App\b", tail) or tail.count("\n") > 8:
        errors.append(f"[{name}] @main blogu beklenen bicimde degil"); return t
    return t[:i] + "// @main kaldirildi: uygulama girisi App.swift icinde.\n"

def rename(t, mapping):
    for old, new in mapping.items():
        t = re.sub(r"\b" + re.escape(old) + r"\b", new, t)
    return t

def remove_block(t, marker, replacement, name):
    i = t.find(marker)
    if i < 0:
        errors.append(f"[{name}] blok bulunamadi: {marker!r}"); return t
    k = t.find("{", i); depth = 0
    while k < len(t):
        if t[k] == "{": depth += 1
        elif t[k] == "}":
            depth -= 1
            if depth == 0: break
        k += 1
    return t[:i] + replacement + t[k + 1:]

CONFLICT = ["rxTest", "DErr", "derRead", "derKids", "derOID", "derStr", "derName", "derTime", "CertInfo", "estimateOS", "ContentView"]
def mapping(prefix_t, prefix_f):
    m = {}
    for n in CONFLICT:
        m[n] = (prefix_t if n[0].isupper() else prefix_f) + (n if n[0].isupper() else n[0].upper() + n[1:])
    return m

# ---------- dosyalari bul ----------
found = {}
cands = list((ROOT / "Originals").glob("*.swift")) + list(ROOT.glob("*.swift"))
for p in cands:
    t = p.read_text(encoding="utf-8-sig").replace("\r\n", "\n")
    if re.search(r"DARK_IP v\d", t) and "struct IPAddr" in t: found["DI"] = t
    elif re.search(r"dark_port v\d", t) and "PortScannerEngine" in t: found["PS"] = t
    elif "dark_exif" in t and "func exAnalyze" in t: found["EX"] = t
missing = [k for k in ("DI", "PS", "EX") if k not in found]
if missing:
    print("HATA: orijinal dosya bulunamadi:", missing, "- DarkIP/DarkPort/DarkExif .swift dosyalarini repo kokune veya Originals/ icine yukle.")
    sys.exit(1)

# ---------- DarkIP ----------
t = strip_main(found["DI"], "DI")
t = rename(t, mapping("DI", "di"))
t = rep(t, "@ObservedObject var con = Console.shared", '@ObservedObject var con = Console.shared\n    @AppStorage("accentHex") var accentHex = Theme.defaultHex', "DI accent prop")
t = rep(t, ".tint(.red)", ".tint(Color(hex: accentHex))", "DI tint")
t = rrep(t, r'Text\("(DARK_IP v[\d.]+)"\)\.font\(\.headline\)\.foregroundColor\(\.boldRed\)',
         lambda m: 'Text("' + m.group(1) + '").font(.headline).foregroundColor(Color(hex: accentHex))', "DI title")
t = rep(t, "running = true; con.clear()",
        'running = true; con.clear(); DSSitePreviewStore.shared.reset()\n        if !t.trimmingCharacters(in: .whitespaces).isEmpty { ScanHistory.shared.add(tool: "IP/Domain", target: t) }\n        emit("[*] Tarama zamani: \\(Stamp.now())", .yellow)', "DI history")
t = rep(t, "DispatchQueue.main.async { Console.shared.flush(); running = false }",
        "DispatchQueue.main.async { Console.shared.flush(); running = false; Haptics.success() }", "DI haptic")
t = rep(t, ".font(.system(size: 11, design: .monospaced))", ".font(.system(size: 11, design: .monospaced))\n        .modifier(RowFade())", "DI rowfade", critical=False)
t = rep(t, "ScrollViewReader { proxy in", "DSSitePreviewCard()\n            ScrollViewReader { proxy in", "DI site card")
t = rep(t, "vt = fVT.get(VT()), rev = fRev.get(RevIP())",
        "vt = fVT.get(VT()), rev = fRev.get(RevIP())\n    DSSitePreview.start(ip: ipAddr, web: web)", "DI site start")
# Adim 2: CVE / CPE / EOL bolumu (Reverse IP bolumunden once)
t = rrep(t, r'(printSection\("AYNI IP [^"]{1,60}\(REVERSE IP\)"\))',
         r'DSVuln.run(scan: scan, web: web, idb: idb)\n\n    \1', "DI vuln section")
di = t

# ---------- DarkPort ----------
t = strip_main(found["PS"], "PS")
t = rename(t, mapping("PS", "ps"))
t = t.replace("ShareLink(", "ShareButton(")
t = rep(t, ".scrollContentBackground(.hidden)", ".modifier(HideTextBackground())", "PS scrollContentBackground")
t = rep(t, "@StateObject private var m = ScanModel()", '@StateObject private var m = ScanModel()\n    @AppStorage("accentHex") private var accentHex = Theme.defaultHex', "PS accent prop")
# Surumden bagimsiz: v5.0.1, v5.0.3, v5.1.0 ... hepsi eslesir
t = rrep(t, r'Text\("(dark_port v[\d.]+)"\)\.font\(\.headline\)\.foregroundColor\(\.purple\)',
         lambda m: 'Text("' + m.group(1) + '").font(.headline).foregroundColor(Color(hex: accentHex))', "PS title")
t = rep(t, ".fixedSize(horizontal: false, vertical: true).id(l.id)", ".fixedSize(horizontal: false, vertical: true).modifier(RowFade()).id(l.id)", "PS rowfade", critical=False)
t = rep(t, "lines = []; stats = Stats(); stop = false; running = true; counter = 0",
        'lines = []; stats = Stats(); stop = false; running = true; counter = 0\n        ScanHistory.shared.add(tool: cfg.udp ? "Port UDP" : "Port TCP", target: cfg.target)', "PS history")
t = rep(t, "task = Task { await self.session(cfg); self.running = false }", "task = Task { await self.session(cfg); self.running = false; Haptics.success() }", "PS haptic")
t = rrep(t, r'(add\("dark_port v[\d.]+ \| Yap[^"]{1,8}: leswes2", \.header\))',
         lambda m: m.group(1) + '\n        add("Tarama zamani: \\(Stamp.now())", .dim)', "PS timestamp")
ps = t

# ---------- DarkExif ----------
t = found["EX"]
t = t.replace("ShareLink(", "ShareButton(")
t = rep(t, "NavigationStack {", "NavigationView {", "EX NavigationStack")
t = rrep(t, r"\n[ \t]*@State private var item: PhotosPickerItem\?", "", "EX item state")
t = rrep(t, r"PhotosPicker\(selection: \$item, matching: \.images, photoLibrary: \.shared\(\)\)",
         "PhotoPickerButton(onPicked: { d, id in Task { await m.load(d, url: nil, assetID: id) } })", "EX PhotosPicker")
t = remove_block(t, ".onChange(of: item) { new in", ".navigationViewStyle(.stack)", "EX onChange item")
t = rrep(t, r"(?m)^([ \t]*)report = r[ \t]*$",
         r'\1report = r\n\1if !(report?.sections.isEmpty ?? true) { report?.sections[0].rows.append(("Analiz zamani", Stamp.now())) }\n\1ScanHistory.shared.add(tool: "EXIF", target: url?.lastPathComponent ?? "Galeri fotografi")', "EX history")
t = rep(t, 'busy = false; status = ""', 'busy = false; status = ""; Haptics.success()', "EX haptic")
t = rrep(t, r"(Text\(f\.text\)\.font\(\.footnote\)\s*\})", r"\1.modifier(RowFade())", "EX rowfade", critical=False)
ex = t

if errors:
    print("HATA: birlestirme basarisiz:"); [print(" -", e) for e in errors]; sys.exit(1)
for w in warns: print("UYARI:", w)
OUT.mkdir(exist_ok=True)
(OUT / "DarkIP.swift").write_text(di, encoding="utf-8")
(OUT / "DarkPort.swift").write_text(ps, encoding="utf-8")
(OUT / "DarkExif.swift").write_text(ex, encoding="utf-8")
print("Birlestirme tamam: DarkIP / DarkPort / DarkExif ->", OUT)
