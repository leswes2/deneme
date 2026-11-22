"use strict";
const http = require("http");
const fs = require("fs");
const path = require("path");

const PORT = 3000;
const KLASOR = path.join(__dirname, "logs");
const HEPSI = path.join(KLASOR, "hepsi.json");
const OZET = path.join(KLASOR, "ozet.json");
const AYAR = path.join(KLASOR, "ayar.json");
const MAX_ZIYARET = 500;

fs.mkdirSync(KLASOR, { recursive: true });
const SAYFA = fs.readFileSync(path.join(__dirname, "index.html"));

const UYARI = Buffer.from(`<!DOCTYPE html>
<html lang="tr"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta name="robots" content="noindex, nofollow"><title></title>
<style>
html,body{margin:0;height:100%;background:#fff}
.k{display:flex;height:100%;align-items:center;justify-content:center;text-align:center;padding:24px;box-sizing:border-box;
font-family:-apple-system,"Helvetica Neue",Arial,sans-serif;color:#444;line-height:1.7}
.k b{display:block;font-size:17px;margin-bottom:8px;color:#222}
.k span{font-size:14px;color:#777}
</style></head><body>
<div class="k"><div>
<b>Leswes2 tarafından şüpheli durumuna düştünüz.</b>
<span>Sebep: Yapay zeka veya VPN kullanmanız.<br>Lütfen kapatıp deneyin.</span>
</div></div></body></html>`);

// ---------- yardımcılar ----------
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

// Kayıt moduna göre ilgili IP kaydını okuyup fn ile değiştirir ve yazar.
// fn(eskiKayit veya null) -> yeniKayit
function guncelle(ip, fn) {
  if (modOku() === "tek") {
    const hepsi = jsonOku(HEPSI, {});
    hepsi[ip] = fn(hepsi[ip] || null);
    jsonYaz(HEPSI, hepsi);
  } else {
    const yol = path.join(KLASOR, dosyaAdi(ip) + ".json");
    jsonYaz(yol, fn(jsonOku(yol, null)));
  }
}

// Yazmalar sırayla yapılır, dosyalar bozulmasın
let kuyruk = Promise.resolve();
function sirala(is) {
  kuyruk = kuyruk.then(() => {
    try { is(); } catch (e) { console.error("Yazma hatası:", e.message); }
  });
}

function hostAl(adres) {
  try { return new URL(adres).hostname; } catch (e) { return ""; }
}

function uaCoz(ua) {
  let cihaz = "bilgisayar";
  if (/iPad|Tablet/i.test(ua)) cihaz = "tablet";
  else if (/Mobi|Android|iPhone|iPod/i.test(ua)) cihaz = "telefon";

  let os = "bilinmiyor";
  if (/Windows/i.test(ua)) os = "Windows";
  else if (/Android/i.test(ua)) os = "Android";
  else if (/iPhone|iPad|iPod/i.test(ua)) os = "iOS";
  else if (/Mac OS X|Macintosh/i.test(ua)) os = "macOS";
  else if (/CrOS/i.test(ua)) os = "ChromeOS";
  else if (/Linux/i.test(ua)) os = "Linux";

  let tarayici = "bilinmiyor";
  if (/Edg\//i.test(ua)) tarayici = "Edge";
  else if (/OPR\/|Opera/i.test(ua)) tarayici = "Opera";
  else if (/SamsungBrowser/i.test(ua)) tarayici = "Samsung Internet";
  else if (/Firefox\/|FxiOS/i.test(ua)) tarayici = "Firefox";
  else if (/Chrome\/|CriOS/i.test(ua)) tarayici = "Chrome";
  else if (/Safari\//i.test(ua)) tarayici = "Safari";

  return { cihaz, os, tarayici };
}

function ipAl(req) {
  const cf = req.headers["cf-connecting-ip"];
  if (cf) return String(cf).trim().slice(0, 64);
  return String(req.socket.remoteAddress || "bilinmiyor").slice(0, 64);
}

// ---------- IP -> şehir / ISP (ip-api.com, anahtarsız, yaklaşık bilgi) ----------
const geoOnbellek = new Map();
function geoSorgu(ip) {
  if (geoOnbellek.has(ip)) return Promise.resolve(geoOnbellek.get(ip));
  return new Promise((coz) => {
    const bos = { sehir: "", isp: "" };
    const istek = http.get({
      host: "ip-api.com",
      path: "/json/" + encodeURIComponent(ip) + "?fields=status,city,regionName,isp&lang=tr",
      timeout: 3000
    }, (yanit) => {
      let s = "";
      yanit.on("data", (d) => { s += d; });
      yanit.on("end", () => {
        try {
          const j = JSON.parse(s);
          if (j.status === "success") {
            const g = { sehir: j.city || j.regionName || "", isp: j.isp || "" };
            geoOnbellek.set(ip, g);
            coz(g);
          } else coz(bos);
        } catch (e) { coz(bos); }
      });
    });
    istek.on("timeout", () => { istek.destroy(); coz(bos); });
    istek.on("error", () => coz(bos));
  });
}

// ---------- özet ----------
function ozetGuncelle(ziyaret, yeniIp) {
  const o = jsonOku(OZET, { toplam: 0, benzersiz_ip: 0, engellenen: 0, kaynaklar: {}, ulkeler: {} });
  o.toplam++;
  if (yeniIp) o.benzersiz_ip++;
  if (ziyaret.engellendi) o.engellenen++;
  const k = ziyaret.utm_source || hostAl(ziyaret.referer) || "doğrudan/bilinmiyor";
  o.kaynaklar[k] = (o.kaynaklar[k] || 0) + 1;
  o.ulkeler[ziyaret.ulke] = (o.ulkeler[ziyaret.ulke] || 0) + 1;
  o.guncelleme = new Date().toISOString();
  jsonYaz(OZET, o);
}

// ---------- ziyaret kaydı ----------
function ziyaretKaydet(ip, ziyaret, geo) {
  let yeniIp = false;
  guncelle(ip, (rec) => {
    if (!rec) {
      yeniIp = true;
      rec = { ip, ilk: ziyaret.zaman, son: ziyaret.zaman, sayi: 0, engelli_sayi: 0,
              ulke: ziyaret.ulke, sehir: "", isp: "", ziyaretler: [] };
    }
    rec.son = ziyaret.zaman;
    rec.sayi++;
    if (ziyaret.engellendi) rec.engelli_sayi = (rec.engelli_sayi || 0) + 1;
    rec.ulke = ziyaret.ulke;
    if (geo.sehir) rec.sehir = geo.sehir;
    if (geo.isp) rec.isp = geo.isp;
    rec.ziyaretler.push(ziyaret);
    if (rec.ziyaretler.length > MAX_ZIYARET) rec.ziyaretler = rec.ziyaretler.slice(-MAX_ZIYARET);
    return rec;
  });
  ozetGuncelle(ziyaret, yeniIp);
}

function sureKaydet(ip, sayfa, ms) {
  guncelle(ip, (rec) => {
    if (!rec) return rec;
    for (let i = rec.ziyaretler.length - 1; i >= 0; i--) {
      const z = rec.ziyaretler[i];
      if (!z.engellendi && z.sure_ms === undefined) {
        z.sure_ms = ms;
        if (sayfa) z.sayfa = sayfa;
        break;
      }
    }
    return rec;
  });
}

// ---------- sunucu ----------
const sunucu = http.createServer((req, res) => {
  let url;
  try { url = new URL(req.url, "http://yerel"); }
  catch (e) { res.writeHead(400); return res.end(); }
  const yol = url.pathname;
  const ip = ipAl(req);
  const ulke = String(req.headers["cf-ipcountry"] || "").toUpperCase();
  const engelli = ulke !== "TR";

  // sayfada kalma süresi
  if (req.method === "POST" && yol === "/_b") {
    let govde = "";
    req.on("data", (d) => {
      govde += d;
      if (govde.length > 2048) req.destroy();
    });
    req.on("end", () => {
      res.writeHead(204);
      res.end();
      if (engelli) return;
      try {
        const j = JSON.parse(govde);
        const ms = Number(j.t);
        if (!isFinite(ms) || ms < 0) return;
        const sayfa = String(j.p || "").slice(0, 100);
        sirala(() => sureKaydet(ip, sayfa, Math.min(Math.round(ms), 86400000)));
      } catch (e) {}
    });
    return;
  }

  // ana sayfa
  if (req.method === "GET" && (yol === "/" || yol === "/index.html")) {
    const baslik = {
      "Content-Type": "text/html; charset=utf-8",
      "Cache-Control": "no-store",
      "X-Content-Type-Options": "nosniff"
    };
    if (engelli) {
      res.writeHead(403, baslik);
      res.end(UYARI);
    } else {
      res.writeHead(200, baslik);
      res.end(SAYFA);
    }

    const ua = String(req.headers["user-agent"] || "").slice(0, 300);
    const sp = url.searchParams;
    const ziyaret = {
      zaman: new Date().toISOString(),
      ulke: ulke || "?",
      ...uaCoz(ua),
      dil: String(req.headers["accept-language"] || "").split(",")[0].trim().slice(0, 20),
      referer: String(req.headers["referer"] || "").slice(0, 300) || "doğrudan/bilinmiyor",
      utm_source: (sp.get("utm_source") || "").slice(0, 100),
      utm_medium: (sp.get("utm_medium") || "").slice(0, 100),
      utm_campaign: (sp.get("utm_campaign") || "").slice(0, 100),
      sayfa: yol,
      engellendi: engelli
    };
    geoSorgu(ip).then((geo) => sirala(() => ziyaretKaydet(ip, ziyaret, geo)));
    return;
  }

  if (yol === "/favicon.ico") { res.writeHead(204); return res.end(); }

  res.writeHead(404, { "Content-Type": "text/plain; charset=utf-8" });
  res.end("");
});

process.on("uncaughtException", (e) => console.error("Hata:", e.message));

sunucu.listen(PORT, "127.0.0.1", () => {
  console.log("Site sunucusu hazır: http://127.0.0.1:" + PORT);
});
