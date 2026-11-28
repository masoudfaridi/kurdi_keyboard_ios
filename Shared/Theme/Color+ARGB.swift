import UIKit
import CoreGraphics

/// Android color int, `0xAARRGGBB`.
public typealias ARGB = UInt32

extension UIColor {
    /// A color from an Android ARGB int (`0xAARRGGBB`).
    public convenience init(argb: ARGB) {
        self.init(red: CGFloat((argb >> 16) & 0xFF) / 255.0,
                  green: CGFloat((argb >> 8) & 0xFF) / 255.0,
                  blue: CGFloat(argb & 0xFF) / 255.0,
                  alpha: CGFloat((argb >> 24) & 0xFF) / 255.0)
    }
}

extension CGContext {
    /// fill color from an Android ARGB int
    public func setFillColor(argb c: ARGB) {
        setFillColor(red: CGFloat((c >> 16) & 0xFF) / 255.0,
                     green: CGFloat((c >> 8) & 0xFF) / 255.0,
                     blue: CGFloat(c & 0xFF) / 255.0,
                     alpha: CGFloat((c >> 24) & 0xFF) / 255.0)
    }

    /// stroke color from an Android ARGB int
    public func setStrokeColor(argb c: ARGB) {
        setStrokeColor(red: CGFloat((c >> 16) & 0xFF) / 255.0,
                       green: CGFloat((c >> 8) & 0xFF) / 255.0,
                       blue: CGFloat(c & 0xFF) / 255.0,
                       alpha: CGFloat((c >> 24) & 0xFF) / 255.0)
    }
}

/// Ports of the Android color helpers (`android.graphics.Color`, `ProPainter.over/mix/withAlpha/
/// darken/lighten`, `PressEffect.a`, `KKeyboardView.darker`). Arithmetic is done in `Float` and
/// truncated like the Java `(int)` casts so results are bit-identical.
public enum ColorMath {

    @inline(__always) public static func alpha(_ c: ARGB) -> Int { Int((c >> 24) & 0xFF) }
    @inline(__always) public static func red(_ c: ARGB) -> Int { Int((c >> 16) & 0xFF) }
    @inline(__always) public static func green(_ c: ARGB) -> Int { Int((c >> 8) & 0xFF) }
    @inline(__always) public static func blue(_ c: ARGB) -> Int { Int(c & 0xFF) }

    /// `Color.argb(a, r, g, b)` (components clamped to 0...255)
    public static func argb(_ a: Int, _ r: Int, _ g: Int, _ b: Int) -> ARGB {
        let ca = UInt32(max(0, min(255, a))), cr = UInt32(max(0, min(255, r)))
        let cg = UInt32(max(0, min(255, g))), cb = UInt32(max(0, min(255, b)))
        return (ca << 24) | (cr << 16) | (cg << 8) | cb
    }

    /// the color without its alpha (`c & 0x00FFFFFF`)
    @inline(__always) public static func rgb(_ c: ARGB) -> ARGB { c & 0x00FFFFFF }

    /// a color laid over another (alpha blending), used for pressed keys and tints
    public static func over(_ base: ARGB, _ top: ARGB) -> ARGB {
        let a = Float(alpha(top)) / 255.0
        let r = Int(Float(red(base)) * (1 - a) + Float(red(top)) * a)
        let g = Int(Float(green(base)) * (1 - a) + Float(green(top)) * a)
        let b = Int(Float(blue(base)) * (1 - a) + Float(blue(top)) * a)
        return argb(max(alpha(base), alpha(top)), r, g, b)
    }

    /// two colors mixed: f = 0 gives a, f = 1 gives b
    public static func mix(_ a: ARGB, _ b: ARGB, _ f0: CGFloat) -> ARGB {
        let f = max(0, min(1, Float(f0)))
        func ch(_ x: Int, _ y: Int) -> Int { Int(Float(x) + Float(y - x) * f) }
        return argb(ch(alpha(a), alpha(b)), ch(red(a), red(b)), ch(green(a), green(b)), ch(blue(a), blue(b)))
    }

    /// ProPainter.withAlpha: the color's own alpha scaled by alpha255 (0...255)
    public static func withAlpha(_ c: ARGB, _ alpha255: Int) -> ARGB {
        if alpha255 >= 255 { return c }
        let a = alpha(c) * max(0, alpha255) / 255
        return rgb(c) | (UInt32(a) << 24)
    }

    /// PressEffect.a: the color with the given alpha (0...255, clamped)
    public static func setAlpha(_ c: ARGB, _ alpha: Int) -> ARGB {
        return rgb(c) | (UInt32(max(0, min(255, alpha))) << 24)
    }

    /// ProPainter.darken: rgb * 0.6
    public static func darken(_ c: ARGB) -> ARGB {
        return argb(alpha(c), Int(Float(red(c)) * 0.6), Int(Float(green(c)) * 0.6), Int(Float(blue(c)) * 0.6))
    }

    /// ProPainter.lighten: a quarter of the way to white
    public static func lighten(_ c: ARGB) -> ARGB {
        return argb(alpha(c), red(c) + (255 - red(c)) / 4, green(c) + (255 - green(c)) / 4,
                    blue(c) + (255 - blue(c)) / 4)
    }

    /// KKeyboardView.darker: HSV value * 0.82 (pressed Enter key of plain themes)
    public static func darker(_ c: ARGB) -> ARGB {
        let hsv = colorToHSV(c)
        return hsvToColor(hsv.h, hsv.s, hsv.v * 0.82, alpha: alpha(c))
    }

    /// KeyboardTheme.luminance
    public static func luminance(_ c: ARGB) -> Double {
        return (0.299 * Double(red(c)) + 0.587 * Double(green(c)) + 0.114 * Double(blue(c))) / 255.0
    }

    /// `Color.HSVToColor` (Skia SkHSVToColor)
    public static func hsvToColor(_ h: Float, _ s0: Float, _ v0: Float, alpha a: Int = 255) -> ARGB {
        let v = Int((max(0, min(1, v0)) * 255).rounded())
        let s = max(0, min(1, s0))
        if abs(s) <= 1.0 / 4096.0 { return argb(a, v, v, v) }
        let hx: Float = (h < 0 || h >= 360) ? 0 : h / 60
        let w = hx.rounded(.down)
        let f = hx - w
        let vf = Float(v)
        let p = Int(((1 - s) * vf).rounded())
        let q = Int(((1 - (s * f)) * vf).rounded())
        let t = Int(((1 - (s * (1 - f))) * vf).rounded())
        let r: Int, g: Int, b: Int
        switch Int(w) {
        case 0: r = v; g = t; b = p
        case 1: r = q; g = v; b = p
        case 2: r = p; g = v; b = t
        case 3: r = p; g = q; b = v
        case 4: r = t; g = p; b = v
        default: r = v; g = p; b = q
        }
        return argb(a, r, g, b)
    }

    /// `Color.colorToHSV` (Skia SkRGBToHSV)
    public static func colorToHSV(_ c: ARGB) -> (h: Float, s: Float, v: Float) {
        let r = red(c), g = green(c), b = blue(c)
        let mn = min(r, min(g, b)), mx = max(r, max(g, b))
        let delta = mx - mn
        let v = Float(mx) / 255
        if delta == 0 { return (0, 0, v) }
        let s = Float(delta) / Float(mx)
        var h: Float
        if r == mx { h = Float(g - b) / Float(delta) }
        else if g == mx { h = 2 + Float(b - r) / Float(delta) }
        else { h = 4 + Float(r - g) / Float(delta) }
        h *= 60
        if h < 0 { h += 360 }
        return (h, s, v)
    }

    /// CGColor of an ARGB int
    public static func cg(_ c: ARGB) -> CGColor {
        return UIColor(argb: c).cgColor
    }
}
