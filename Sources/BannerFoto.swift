// Sources/BannerFoto.swift
import SwiftUI
import UIKit
import CoreImage

enum BNFilter: Int, CaseIterable {
    case none, bw, vintage, cinema, hdr, blur, glitch, vhs, neon, grain

    var name: String {
        switch self {
        case .none: return "Yok"
        case .bw: return "Siyah-beyaz"
        case .vintage: return "Vintage"
        case .cinema: return "Sinematik"
        case .hdr: return "HDR"
        case .blur: return "Blur"
        case .glitch: return "Glitch"
        case .vhs: return "VHS"
        case .neon: return "Neon"
        case .grain: return "Grain"
        }
    }
}

struct BNPhotoAdj {
    var brightness: Double = 0
    var contrast: Double = 1
    var saturation: Double = 1
    var sharpness: Double = 0
    var exposure: Double = 0
    var warmth: Double = 0
    var shadows: Double = 0
    var highlights: Double = 0
    var filter: BNFilter = .none
    var filterAmount: Double = 1
    var cropL: Double = 0
    var cropR: Double = 0
    var cropT: Double = 0
    var cropB: Double = 0
    var rot90: Int = 0
    var flipH = false
    var flipV = false
    var corner: Double = 0
    var frameW: Double = 0
    var frameColor: Color = .white

    var needsProcess: Bool {
        if brightness != 0 { return true }
        if contrast != 1 { return true }
        if saturation != 1 { return true }
        if sharpness != 0 { return true }
        if exposure != 0 { return true }
        if warmth != 0 { return true }
        if shadows != 0 { return true }
        if highlights != 0 { return true }
        if filter != .none { return true }
        if cropL > 0 || cropR > 0 { return true }
        if cropT > 0 || cropB > 0 { return true }
        if rot90 % 4 != 0 { return true }
        if flipH || flipV { return true }
        return false
    }

    var key: String {
        let a: [Double] = [brightness, contrast, saturation, sharpness, exposure, warmth,
                           shadows, highlights, filterAmount, cropL, cropR, cropT, cropB]
        let nums = a.map { String(format: "%.3f", $0) }.joined(separator: ",")
        return nums + "|\(filter.rawValue)|\(rot90)|\(flipH)|\(flipV)"
    }
}

enum BNPhotoFX {
    private static let ctx = CIContext()
    private static var cache: [String: UIImage] = [:]
    private static var order: [String] = []

    static func render(_ src: UIImage, _ a: BNPhotoAdj) -> UIImage {
        if !a.needsProcess { return src }
        let key = "\(ObjectIdentifier(src).hashValue)-\(Int(src.size.width))x\(Int(src.size.height))|" + a.key
        if let c = cache[key] { return c }
        let out = process(src, a) ?? src
        cache[key] = out
        order.append(key)
        if order.count > 12 {
            let k = order.removeFirst()
            cache.removeValue(forKey: k)
        }
        return out
    }

    private static func vec(_ x: Double, _ y: Double, _ z: Double, _ w: Double) -> CIVector {
        return CIVector(x: CGFloat(x), y: CGFloat(y), z: CGFloat(z), w: CGFloat(w))
    }

    private static func norm(_ i: CIImage) -> CIImage {
        return i.transformed(by: CGAffineTransform(translationX: -i.extent.minX, y: -i.extent.minY))
    }

    private static func cropFrac(_ v: Double) -> CGFloat {
        return CGFloat(min(0.45, max(0, v)))
    }

    private static func process(_ src: UIImage, _ a: BNPhotoAdj) -> UIImage? {
        guard var ci = CIImage(image: src) else { return nil }
        ci = norm(ci)

        // Kırpma
        let e = ci.extent
        let cl = cropFrac(a.cropL)
        let cr = cropFrac(a.cropR)
        let ct = cropFrac(a.cropT)
        let cb = cropFrac(a.cropB)
        if cl > 0 || cr > 0 || ct > 0 || cb > 0 {
            let rect = CGRect(x: e.minX + e.width * cl,
                              y: e.minY + e.height * cb,
                              width: e.width * (1 - cl - cr),
                              height: e.height * (1 - ct - cb))
            ci = norm(ci.cropped(to: rect))
        }

        // Döndürme ve çevirme
        let n = ((a.rot90 % 4) + 4) % 4
        if n > 0 {
            for _ in 0..<n {
                ci = norm(ci.transformed(by: CGAffineTransform(rotationAngle: -CGFloat.pi / 2)))
            }
        }
        if a.flipH {
            ci = norm(ci.transformed(by: CGAffineTransform(scaleX: -1, y: 1)))
        }
        if a.flipV {
            ci = norm(ci.transformed(by: CGAffineTransform(scaleX: 1, y: -1)))
        }

        // Pozlama
        if a.exposure != 0 {
            ci = ci.applyingFilter("CIExposureAdjust", parameters: ["inputEV": a.exposure])
        }

        // Sıcaklık (kırmızı/mavi kazanç)
        if a.warmth != 0 {
            let w = a.warmth
            ci = ci.applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": vec(1 + 0.3 * w, 0, 0, 0),
                "inputGVector": vec(0, 1, 0, 0),
                "inputBVector": vec(0, 0, 1 - 0.3 * w, 0),
                "inputAVector": vec(0, 0, 0, 1),
                "inputBiasVector": vec(0, 0, 0, 0)
            ])
        }

        // Gölge ve ışık
        if a.shadows != 0 || a.highlights != 0 {
            ci = ci.applyingFilter("CIHighlightShadowAdjust", parameters: [
                "inputShadowAmount": a.shadows,
                "inputHighlightAmount": 1 - a.highlights
            ])
        }

        // Parlaklık, kontrast, doygunluk
        if a.brightness != 0 || a.contrast != 1 || a.saturation != 1 {
            ci = ci.applyingFilter("CIColorControls", parameters: [
                "inputBrightness": a.brightness,
                "inputContrast": a.contrast,
                "inputSaturation": a.saturation
            ])
        }

        // Keskinlik
        if a.sharpness > 0 {
            ci = ci.applyingFilter("CISharpenLuminance", parameters: ["inputSharpness": a.sharpness])
        }

        // Filtre
        if a.filter != .none {
            ci = filtered(ci, a.filter, a.filterAmount)
        }

        let outExt = ci.extent.integral
        if outExt.isInfinite || outExt.isNull || outExt.width < 2 || outExt.height < 2 { return nil }
        guard let cg = ctx.createCGImage(ci, from: outExt) else { return nil }
        return UIImage(cgImage: cg, scale: 1, orientation: .up)
    }

    private static func filtered(_ base: CIImage, _ kind: BNFilter, _ amtIn: Double) -> CIImage {
        let ext = base.extent
        let amt = min(1, max(0, amtIn))
        var f = base
        switch kind {
        case .none:
            return base
        case .bw:
            f = base.applyingFilter("CIPhotoEffectMono", parameters: [:])
        case .vintage:
            var o = base.applyingFilter("CISepiaTone", parameters: ["inputIntensity": 0.65])
            o = o.applyingFilter("CIColorControls", parameters: [
                "inputContrast": 0.92, "inputBrightness": 0.03, "inputSaturation": 0.9
            ])
            o = o.applyingFilter("CIVignette", parameters: ["inputIntensity": 1.0, "inputRadius": 1.8])
            f = grainOver(o, ext, 0.5)
        case .cinema:
            var o = base.applyingFilter("CIColorControls", parameters: [
                "inputContrast": 1.18, "inputSaturation": 0.85, "inputBrightness": -0.02
            ])
            o = o.applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": vec(1.1, 0, 0, 0),
                "inputGVector": vec(0, 1, 0, 0),
                "inputBVector": vec(0, 0, 0.9, 0),
                "inputAVector": vec(0, 0, 0, 1),
                "inputBiasVector": vec(0, 0.015, 0.04, 0)
            ])
            f = o.applyingFilter("CIVignette", parameters: ["inputIntensity": 0.7, "inputRadius": 2.0])
        case .hdr:
            var o = base.applyingFilter("CIHighlightShadowAdjust", parameters: [
                "inputShadowAmount": 0.8, "inputHighlightAmount": 0.6
            ])
            o = o.applyingFilter("CIUnsharpMask", parameters: [
                "inputRadius": Double(max(8, ext.width / 120)), "inputIntensity": 0.9
            ])
            f = o.applyingFilter("CIColorControls", parameters: [
                "inputSaturation": 1.25, "inputContrast": 1.1
            ])
        case .blur:
            let sigma = Double(ext.width) / 50 * amt
            if sigma < 0.1 { return base }
            return base.clampedToExtent().applyingGaussianBlur(sigma: sigma).cropped(to: ext)
        case .glitch:
            f = glitch(base, ext)
        case .vhs:
            f = vhs(base, ext)
        case .neon:
            f = neon(base, ext)
        case .grain:
            f = grainOver(base, ext, 1.6)
        }
        if amt >= 0.999 { return f.cropped(to: ext) }
        return base.applyingFilter("CIDissolveTransition", parameters: [
            "inputTargetImage": f, "inputTime": amt
        ]).cropped(to: ext)
    }

    private static func channel(_ i: CIImage, _ r: Double, _ g: Double, _ b: Double) -> CIImage {
        return i.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": vec(r, 0, 0, 0),
            "inputGVector": vec(0, g, 0, 0),
            "inputBVector": vec(0, 0, b, 0),
            "inputAVector": vec(0, 0, 0, 1),
            "inputBiasVector": vec(0, 0, 0, 0)
        ])
    }

    // Kırmızı sola, mavi sağa kayar
    private static func split(_ i: CIImage, _ d: CGFloat) -> CIImage {
        let ext = i.extent
        let c = i.clampedToExtent()
        let r = channel(c, 1, 0, 0).transformed(by: CGAffineTransform(translationX: -d, y: 0))
        let g = channel(c, 0, 1, 0)
        let b = channel(c, 0, 0, 1).transformed(by: CGAffineTransform(translationX: d, y: 0))
        let rg = r.applyingFilter("CIAdditionCompositing", parameters: ["inputBackgroundImage": g])
        let rgb = b.applyingFilter("CIAdditionCompositing", parameters: ["inputBackgroundImage": rg])
        return rgb.cropped(to: ext)
    }

    private static func glitch(_ base: CIImage, _ ext: CGRect) -> CIImage {
        let w = ext.width
        let h = ext.height
        var out = split(base, w * 0.012)
        let ys: [CGFloat] = [0.12, 0.38, 0.60, 0.82]
        let hs: [CGFloat] = [0.05, 0.03, 0.07, 0.04]
        let xs: [CGFloat] = [0.04, -0.05, 0.03, -0.035]
        for i in 0..<4 {
            let r = CGRect(x: ext.minX, y: ext.minY + h * ys[i], width: w, height: h * hs[i])
            let strip = out.cropped(to: r).transformed(by: CGAffineTransform(translationX: w * xs[i], y: 0))
            out = strip.composited(over: out)
        }
        return out.cropped(to: ext)
    }

    private static func vhs(_ base: CIImage, _ ext: CGRect) -> CIImage {
        var o = base.clampedToExtent().applyingGaussianBlur(sigma: 1.0).cropped(to: ext)
        o = split(o, ext.width * 0.006)
        o = o.applyingFilter("CIColorControls", parameters: [
            "inputSaturation": 0.8, "inputContrast": 1.08, "inputBrightness": 0.02
        ])
        o = grainOver(o, ext, 0.8)
        return scanlines(o, ext)
    }

    private static func scanlines(_ img: CIImage, _ ext: CGRect) -> CIImage {
        let wd = Double(max(2, ext.height / 220))
        guard let st = CIFilter(name: "CIStripesGenerator", parameters: [
            "inputCenter": CIVector(x: 0, y: 0),
            "inputColor0": CIColor(red: 0, green: 0, blue: 0, alpha: 0.35),
            "inputColor1": CIColor(red: 0, green: 0, blue: 0, alpha: 0),
            "inputWidth": wd,
            "inputSharpness": 1.0
        ])?.outputImage else { return img }
        let rot = st.transformed(by: CGAffineTransform(rotationAngle: CGFloat.pi / 2)).cropped(to: ext)
        return rot.composited(over: img).cropped(to: ext)
    }

    private static func neon(_ base: CIImage, _ ext: CGRect) -> CIImage {
        let dark = base.applyingFilter("CIColorControls", parameters: [
            "inputBrightness": -0.35, "inputSaturation": 1.3, "inputContrast": 1.1
        ])
        var edges = base.applyingFilter("CIEdges", parameters: ["inputIntensity": 8.0])
        edges = edges.applyingFilter("CIColorControls", parameters: [
            "inputSaturation": 2.5, "inputBrightness": 0.1, "inputContrast": 1.2
        ])
        let glow = edges.applyingFilter("CIBloom", parameters: [
            "inputRadius": Double(max(6, ext.width / 150)), "inputIntensity": 1.6
        ])
        return glow.applyingFilter("CIAdditionCompositing", parameters: [
            "inputBackgroundImage": dark
        ]).cropped(to: ext)
    }

    // Film dokusu: gri gürültüyü soft-light ile bindirir
    private static func grainOver(_ img: CIImage, _ ext: CGRect, _ k: Double) -> CIImage {
        guard let nz = CIFilter(name: "CIRandomGenerator")?.outputImage else { return img }
        let b = 0.5 - k / 2
        let gray = nz.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": vec(0, k, 0, 0),
            "inputGVector": vec(0, k, 0, 0),
            "inputBVector": vec(0, k, 0, 0),
            "inputAVector": vec(0, 0, 0, 0),
            "inputBiasVector": vec(b, b, b, 1)
        ]).cropped(to: ext)
        return gray.applyingFilter("CISoftLightBlendMode", parameters: [
            "inputBackgroundImage": img
        ]).cropped(to: ext)
    }
}
