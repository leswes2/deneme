"use strict";
const http = require("http");
const fs = require("fs");
const path = require("path");
const crypto = require("crypto");
const { spawn } = require("child_process");

const PORT = 3001;
const KLASOR = path.join(__dirname, "logs");
const HEPSI = path.join(KLASOR, "hepsi.json");
const OZET = path.join(KLASOR, "ozet.json");
const AYAR = path.join(KLASOR, "ayar.json");

fs.mkdirSync(KLASOR, { recursive: true });

// Anahtardaki boşluk/satır sonu/görünmez karakterler atılır, sadece harf ve rakam kalır
function temizle(s) { return String(s || "").replace(/[^0-9a-zA-Z]/g, ""); }

const ANAHTAR = temizle(process.env.ANAHTAR);
if (ANAHTAR.length < 24) {
  console.error("HATA: ANAHTAR yok veya çok kısa (en az 24 karakter). Codespaces secret'ını kontrol et.");
  process.exit(1);
}
const ANAHTAR_HASH = crypto.createHash("sha256").update(ANAHTAR).digest();

function anahtarDogru(req) {
  const g = temizle(req.headers["x-key"]);
  const h = crypto.createHash("sha256").update(g).digest();
  return crypto.timingSafeEqual(h, ANAHTAR_HASH);
}

// ---------- dosya yardımcıları ----------
function dosyaAdi(ip) { return ip.replace(/[^0-9a-zA-Z._-]/g, "_"); }

function jsonOku(yol, varsayilan) {
  try { return JSON.parse(fs.readFileSync(yol, "utf8")); }
  catch (e) { return varsayilan; }
}

function jsonYaz(yol, veri) {
  const gecici = yol + ".tmp";
  fs.writeFileSync(gecici, JSON.stringify(veri, null, 2));
  fs.renameSync(gecici, yol);
}

function modOku() {
  const a = jsonOku(AYAR, {});
  return a.mod === "tek" ? "tek" : "ayri";
}

function hostAl(adres) {
  try { return new URL(adres).hostname; } catch (e) { return ""; }
}

const OZEL = ["hepsi.json", "ozet.json", "ayar.json"];

function kayitDosyalari() {
  return fs.readdirSync(KLASOR).filter((ad) => ad.endsWith(".json") && !OZEL.includes(ad));
}

function hepsiOku() {
  if (modOku() === "tek") return Object.values(jsonOku(HEPSI, {}));
  const liste = [];
  for (const ad of kayitDosyalari()) {
    const r = jsonOku(path.join(KLASOR, ad), null);
    if (r && r.ip) liste.push(r);
  }
  return liste;
}

function ozetYenile() {
  const o = { toplam: 0, benzersiz_ip: 0, engellenen: 0, kaynaklar: {}, ulkeler: {} };
  for (const r of hepsiOku()) {
    o.benzersiz_ip++;
    o.toplam += r.sayi || 0;
    o.engellenen += r.engelli_sayi || 0;
    for (const z of r.ziyaretler || []) {
      const k = z.utm_source || hostAl(z.referer || "") || "doğrudan/bilinmiyor";
      o.kaynaklar[k] = (o.kaynaklar[k] || 0) + 1;
      const u = z.ulke || "?";
      o.ulkeler[u] = (o.ulkeler[u] || 0) + 1;
    }
  }
  o.guncelleme = new Date().toISOString();
  jsonYaz(OZET, o);
  return o;
}

function sil(ipler, hepsi) {
  if (modOku() === "tek") {
    if (hepsi) jsonYaz(HEPSI, {});
    else {
      const h = jsonOku(HEPSI, {});
      for (const ip of ipler) delete h[ip];
      jsonYaz(HEPSI, h);
    }
  } else {
    const adlar = hepsi ? kayitDosyalari() : ipler.map((ip) => dosyaAdi(ip) + ".json");
    for (const ad of adlar) {
      try { fs.unlinkSync(path.join(KLASOR, ad)); } catch (e) {}
    }
  }
  return ozetYenile();
}

function modDegistir(yeni) {
  if (modOku() === yeni) return;
  const kayitlar = hepsiOku();
  if (yeni === "tek") {
    const h = {};
    kayitlar.forEach((r) => { h[r.ip] = r; });
    jsonYaz(HEPSI, h);
    for (const ad of kayitDosyalari()) {
      try { fs.unlinkSync(path.join(KLASOR, ad)); } catch (e) {}
    }
  } else {
    kayitlar.forEach((r) => jsonYaz(path.join(KLASOR, dosyaAdi(r.ip) + ".json"), r));
    try { fs.unlinkSync(HEPSI); } catch (e) {}
  }
  jsonYaz(AYAR, { mod: yeni });
}

// ---------- Cloudflare tüneli (sadece 3000 portuna) ----------
const tunel = { surec: null, link: "", bekle: null };

function tunelAc() {
  if (tunel.link) return Promise.resolve(tunel.link);
  if (tunel.bekle) return tunel.bekle;

  tunel.bekle = new Promise((coz, red) => {
    const yerel = path.join(__dirname, "cloudflared");
    const bin = fs.existsSync(yerel) ? yerel : "cloudflared";
    let bitti = false;
    let tampon = "";

    const sp = spawn(bin, ["tunnel", "--url", "http://127.0.0.1:3000", "--no-autoupdate"],
      { stdio: ["ignore", "pipe", "pipe"] });
    tunel.surec = sp;

    const zamanAsimi = setTimeout(() => {
      bitir(new Error("Tünel 40 saniyede açılamadı"));
      try { sp.kill(); } catch (e) {}
    }, 40000);

    function bitir(hata, link) {
      if (bitti) return;
      bitti = true;
      clearTimeout(zamanAsimi);
      tunel.bekle = null;
      if (hata) {
        tunel.surec = null;
        tunel.link = "";
        red(hata);
      } else {
        tunel.link = link;
        coz(link);
      }
    }

    function oku(d) {
      tampon += d.toString();
      if (tampon.length > 20000) tampon = tampon.slice(-10000);
      const m = tampon.match(/https:\/\/(?!api\.)[a-z0-9-]+\.trycloudflare\.com/);
      if (m) bitir(null, m[0]);
    }
    sp.stdout.on("data", oku);
    sp.stderr.on("data", oku);
    sp.on("error", (e) => bitir(new Error(e.code === "ENOENT" ? "cloudflared bulunamadı" : e.message)));
    sp.on("exit", () => {
      if (tunel.surec === sp) { tunel.surec = null; tunel.link = ""; }
      bitir(new Error("Tünel kapandı"));
    });
  });
  return tunel.bekle;
}

function tunelKapat() {
  const sp = tunel.surec;
  tunel.surec = null;
  tunel.link = "";
  tunel.bekle = null;
  if (sp) { try { sp.kill(); } catch (e) {} }
}

// ---------- sunucu ----------
function yanitla(res, kod, veri, ek) {
  const g = Buffer.from(JSON.stringify(veri));
  res.writeHead(kod, Object.assign({
    "Content-Type": "application/json; charset=utf-8",
    "Cache-Control": "no-store",
    "Content-Length": g.length
  }, ek || {}));
  res.end(g);
}

function govdeOku(req) {
  return new Promise((coz, red) => {
    let s = "";
    req.on("data", (d) => {
      s += d;
      if (s.length > 65536) { req.destroy(); red(new Error("Çok büyük istek")); }
    });
    req.on("end", () => {
      if (!s) return coz({});
      try { coz(JSON.parse(s)); } catch (e) { red(new Error("Geçersiz JSON")); }
    });
    req.on("error", red);
  });
}

const sunucu = http.createServer(async (req, res) => {
  // Anahtarsız / yanlış anahtarlı istek: 401, hiçbir şey yapılmaz, log yok
  if (!anahtarDogru(req)) {
    res.writeHead(401);
    return res.end();
  }

  try {
    const url = new URL(req.url, "http://yerel");
    const yol = url.pathname;
    const q = url.searchParams;

    if (req.method === "GET" && yol === "/durum") {
      return yanitla(res, 200, {
        tunel: { acik: !!tunel.link, link: tunel.link, aciliyor: !!tunel.bekle },
        mod: modOku(),
        zaman: new Date().toISOString()
      });
    }

    if (req.method === "POST" && yol === "/tunel/ac") {
      try {
        const link = await tunelAc();
        return yanitla(res, 200, { link });
      } catch (e) {
        return yanitla(res, 500, { hata: e.message });
      }
    }

    if (req.method === "POST" && yol === "/tunel/kapat") {
      tunelKapat();
      return yanitla(res, 200, { tamam: true });
    }

    if (req.method === "GET" && yol === "/loglar") {
      let n = 30;
      if (q.has("ziyaret")) {
        n = parseInt(q.get("ziyaret"), 10);
        if (isNaN(n)) n = 30;
      }
      n = Math.max(0, Math.min(500, n));
      const kayitlar = hepsiOku().map((r) =>
        Object.assign({}, r, { ziyaretler: n === 0 ? [] : (r.ziyaretler || []).slice(-n) }));
      return yanitla(res, 200, { kayitlar, ozet: jsonOku(OZET, {}), mod: modOku() });
    }

    if (req.method === "GET" && yol === "/ozet") {
      return yanitla(res, 200, jsonOku(OZET, {}));
    }

    if (req.method === "GET" && yol === "/indir") {
      let kayitlar = hepsiOku();
      const secili = (q.get("ipler") || "").split(",").map((s) => s.trim()).filter(Boolean);
      if (secili.length) kayitlar = kayitlar.filter((r) => secili.includes(r.ip));
      return yanitla(res, 200, { olusturma: new Date().toISOString(), kayitlar }, {
        "Content-Disposition": 'attachment; filename="loglar.json"'
      });
    }

    if (req.method === "POST" && yol === "/sil") {
      const b = await govdeOku(req);
      const hepsi = b.hepsi === true;
      const ipler = Array.isArray(b.ipler) ? b.ipler.map((x) => String(x).slice(0, 64)) : [];
      if (!hepsi && !ipler.length) return yanitla(res, 400, { hata: "Silinecek IP yok" });
      const ozet = sil(ipler, hepsi);
      return yanitla(res, 200, { tamam: true, ozet });
    }

    if (req.method === "POST" && yol === "/mod") {
      const b = await govdeOku(req);
      if (b.mod !== "tek" && b.mod !== "ayri") return yanitla(res, 400, { hata: "Mod tek veya ayri olmalı" });
      modDegistir(b.mod);
      return yanitla(res, 200, { tamam: true, mod: modOku() });
    }

    return yanitla(res, 404, { hata: "Yok" });
  } catch (e) {
    return yanitla(res, 500, { hata: e.message });
  }
});

process.on("uncaughtException", (e) => console.error("Hata:", e.message));
process.on("SIGTERM", () => { tunelKapat(); process.exit(0); });
process.on("SIGINT", () => { tunelKapat(); process.exit(0); });

sunucu.listen(PORT, "0.0.0.0", () => {
  console.log("Yönetim sunucusu hazır: port " + PORT);
});
