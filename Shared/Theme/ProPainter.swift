import UIKit
import CoreGraphics

// MARK: - java.util.Random

/// Exact port of `java.util.Random` (48-bit LCG), so seeded artwork (stars, circuits, flames,
/// lightning) looks the same as on Android.
public final class JavaRandom {
    private var seed: Int64
    private static let multiplier: Int64 = 0x5DEECE66D
    private static let addend: Int64 = 0xB
    private static let mask: Int64 = (1 << 48) - 1

    public init(_ seed: Int64) {
        self.seed = (seed ^ JavaRandom.multiplier) & JavaRandom.mask
    }

    private func next(_ bits: Int) -> Int32 {
        seed = (seed &* JavaRandom.multiplier &+ JavaRandom.addend) & JavaRandom.mask
        return Int32(truncatingIfNeeded: seed >> Int64(48 - bits))
    }

    public func nextInt() -> Int32 {
        return next(32)
    }

    public func nextInt(_ bound: Int32) -> Int32 {
        precondition(bound > 0, "bound must be positive")
        var r = next(31)
        let m = bound &- 1
        if (bound & m) == 0 {
            r = Int32(truncatingIfNeeded: (Int64(bound) &* Int64(r)) >> 31)
        } else {
            var u = r
            r = u % bound
            while u &- r &+ m < 0 {
                u = next(31)
                r = u % bound
            }
        }
        return r
    }

    public func nextFloat() -> Float {
        return Float(next(24)) / Float(1 << 24)
    }

    public func nextDouble() -> Double {
        let hi = Int64(next(26)) << 27
        let lo = Int64(next(27))
        return Double(hi + lo) * 0x1.0p-53
    }

    public func nextBoolean() -> Bool {
        return next(1) != 0
    }

    /// `String.hashCode()` of Java (UTF-16 code units, 32-bit overflow)
    public static func javaHash(_ s: String) -> Int32 {
        var h: Int32 = 0
        for u in s.utf16 { h = h &* 31 &+ Int32(u) }
        return h
    }
}

// MARK: - drawing helpers (Android Paint operations on a CGContext)

/// Small helpers mapping Android Canvas/Paint calls to Core Graphics. Every call saves and
/// restores what it changes, so no Paint state leaks between calls.
enum PK {
    static let space = CGColorSpaceCreateDeviceRGB()

    static func gradient(_ colors: [ARGB], _ locs: [CGFloat]?) -> CGGradient? {
        let n = colors.count
        guard n >= 2 else { return nil }
        var comps: [CGFloat] = []
        comps.reserveCapacity(n * 4)
        for c in colors {
            comps.append(CGFloat((c >> 16) & 0xFF) / 255.0)
            comps.append(CGFloat((c >> 8) & 0xFF) / 255.0)
            comps.append(CGFloat(c & 0xFF) / 255.0)
            comps.append(CGFloat((c >> 24) & 0xFF) / 255.0)
        }
        var l: [CGFloat]
        if let given = locs, given.count == n {
            l = given
        } else {
            l = []
            for i in 0..<n { l.append(CGFloat(i) / CGFloat(n - 1)) }
        }
        return CGGradient(colorSpace: space, colorComponents: comps, locations: l, count: n)
    }

    static func fill(_ c: CGContext, _ p: CGPath, _ color: ARGB) {
        c.setFillColor(argb: color)
        c.addPath(p)
        c.fillPath()
    }

    static func fillRect(_ c: CGContext, _ r: CGRect, _ color: ARGB) {
        c.setFillColor(argb: color)
        c.fill(r)
    }

    static func stroke(_ c: CGContext, _ p: CGPath, _ color: ARGB, _ width: CGFloat,
                       cap: CGLineCap = .butt, join: CGLineJoin = .miter) {
        c.setStrokeColor(argb: color)
        c.setLineWidth(width)
        c.setLineCap(cap)
        c.setLineJoin(join)
        c.setMiterLimit(4) // Android default
        c.addPath(p)
        c.strokePath()
    }

    static func line(_ c: CGContext, _ x0: CGFloat, _ y0: CGFloat, _ x1: CGFloat, _ y1: CGFloat,
                     _ color: ARGB, _ width: CGFloat, cap: CGLineCap = .butt) {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: x0, y: y0))
        p.addLine(to: CGPoint(x: x1, y: y1))
        stroke(c, p, color, width, cap: cap)
    }

    /// fills a path with a LinearGradient shader (TileMode.CLAMP)
    static func fillLinear(_ c: CGContext, _ p: CGPath, _ x0: CGFloat, _ y0: CGFloat, _ x1: CGFloat, _ y1: CGFloat,
                           _ colors: [ARGB], _ locs: [CGFloat]? = nil) {
        guard let g = gradient(colors, locs) else { return }
        c.saveGState()
        c.addPath(p)
        c.clip()
        if x0 == x1 && y0 == y1 {
            c.setFillColor(argb: colors[colors.count - 1])
            c.fill(p.boundingBoxOfPath)
        } else {
            c.drawLinearGradient(g, start: CGPoint(x: x0, y: y0), end: CGPoint(x: x1, y: y1),
                                 options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        }
        c.restoreGState()
    }

    /// fills a path with a RadialGradient shader (TileMode.CLAMP)
    static func fillRadial(_ c: CGContext, _ p: CGPath, _ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat,
                           _ colors: [ARGB], _ locs: [CGFloat]? = nil) {
        guard r > 0, let g = gradient(colors, locs) else { return }
        c.saveGState()
        c.addPath(p)
        c.clip()
        let ctr = CGPoint(x: cx, y: cy)
        c.drawRadialGradient(g, startCenter: ctr, startRadius: 0, endCenter: ctr, endRadius: r,
                             options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        c.restoreGState()
    }

    static func rect(_ l: CGFloat, _ t: CGFloat, _ r: CGFloat, _ b: CGFloat) -> CGRect {
        return CGRect(x: min(l, r), y: min(t, b), width: abs(r - l), height: abs(b - t))
    }

    static func rectPath(_ r: CGRect) -> CGPath {
        return CGPath(rect: r, transform: nil)
    }

    static func circle(_ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat) -> CGPath {
        let rr = max(0, r)
        return CGPath(ellipseIn: CGRect(x: cx - rr, y: cy - rr, width: 2 * rr, height: 2 * rr), transform: nil)
    }

    static func oval(_ r: CGRect) -> CGPath {
        return CGPath(ellipseIn: r.standardized, transform: nil)
    }

    /// Android `Path.addRoundRect` with radii per corner (top-left, top-right, bottom-right,
    /// bottom-left), clockwise; radii scaled down like Skia when they do not fit.
    static func roundRect(_ r0: CGRect, _ tl0: CGFloat, _ tr0: CGFloat, _ br0: CGFloat, _ bl0: CGFloat,
                          into out: CGMutablePath? = nil) -> CGMutablePath {
        let p = out ?? CGMutablePath()
        let r = r0.standardized
        let w = r.width, h = r.height
        if w <= 0 || h <= 0 {
            p.addRect(r)
            return p
        }
        var tl = max(0, tl0), tr = max(0, tr0), br = max(0, br0), bl = max(0, bl0)
        var scale: CGFloat = 1
        func check(_ a: CGFloat, _ b: CGFloat, _ len: CGFloat) {
            if a + b > len { scale = min(scale, len / (a + b)) }
        }
        check(tl, tr, w)
        check(bl, br, w)
        check(tl, bl, h)
        check(tr, br, h)
        if scale < 1 {
            tl *= scale; tr *= scale; br *= scale; bl *= scale
        }
        let L = r.minX, T = r.minY, R = r.maxX, B = r.maxY
        p.move(to: CGPoint(x: L + tl, y: T))
        p.addLine(to: CGPoint(x: R - tr, y: T))
        if tr > 0 { p.addArc(tangent1End: CGPoint(x: R, y: T), tangent2End: CGPoint(x: R, y: B), radius: tr) }
        p.addLine(to: CGPoint(x: R, y: B - br))
        if br > 0 { p.addArc(tangent1End: CGPoint(x: R, y: B), tangent2End: CGPoint(x: L, y: B), radius: br) }
        p.addLine(to: CGPoint(x: L + bl, y: B))
        if bl > 0 { p.addArc(tangent1End: CGPoint(x: L, y: B), tangent2End: CGPoint(x: L, y: T), radius: bl) }
        p.addLine(to: CGPoint(x: L, y: T + tl))
        if tl > 0 { p.addArc(tangent1End: CGPoint(x: L, y: T), tangent2End: CGPoint(x: R, y: T), radius: tl) }
        p.closeSubpath()
        return p
    }

    static func roundRect(_ r: CGRect, _ rad: CGFloat) -> CGMutablePath {
        return roundRect(r, rad, rad, rad, rad)
    }

    /// Android `Path.arcTo(oval of a circle, startAngle, sweepAngle, false)` (degrees, y down)
    static func arcTo(_ p: CGMutablePath, _ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat,
                      _ startDeg: CGFloat, _ sweepDeg: CGFloat) {
        let a0 = startDeg * .pi / 180, a1 = (startDeg + sweepDeg) * .pi / 180
        p.addArc(center: CGPoint(x: cx, y: cy), radius: r, startAngle: a0, endAngle: a1, clockwise: sweepDeg < 0)
    }

    /// Android setShadowLayer(radius, 0, 0, color) blur radius -> Core Graphics shadow blur.
    /// Skia: sigma = 0.57735 * radius + 0.5; Core Graphics blur ~ 2 * sigma.
    static func blur(_ radius: CGFloat) -> CGFloat {
        return radius <= 0 ? 0 : radius * 1.1547 + 1
    }

    /// Paint.setShadowLayer(radius, 0, 0, color) for the next drawing (call inside save/restoreGState).
    /// Android: an opaque shadow color takes the paint's alpha, a translucent one keeps its own alpha.
    /// Core Graphics multiplies the shadow color by the drawn alpha, so a translucent color is
    /// divided by the paint alpha to match.
    static func setShadow(_ c: CGContext, _ radius: CGFloat, _ color: ARGB, paintAlpha: Int) {
        var col = color
        let ca = ColorMath.alpha(color)
        if ca < 255 && paintAlpha > 0 && paintAlpha < 255 {
            col = ColorMath.setAlpha(color, min(255, ca * 255 / paintAlpha))
        }
        c.setShadow(offset: .zero, blur: blur(radius), color: ColorMath.cg(col))
    }

    /// Canvas.scale(sx, sy, px, py)
    static func scale(_ c: CGContext, _ sx: CGFloat, _ sy: CGFloat, _ px: CGFloat, _ py: CGFloat) {
        c.translateBy(x: px, y: py)
        c.scaleBy(x: sx, y: sy)
        c.translateBy(x: -px, y: -py)
    }

    /// text drawn centred on cx with its baseline at `baseline` (Paint.Align.CENTER)
    static func drawText(_ c: CGContext, _ text: String, _ cx: CGFloat, _ baseline: CGFloat, _ font: UIFont,
                         _ color: ARGB, glow: ARGB = 0, glowRadius: CGFloat = 0) {
        if text.isEmpty { return }
        var attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: UIColor(argb: color)]
        if glowRadius > 0 {
            let sh = NSShadow()
            sh.shadowOffset = .zero
            sh.shadowBlurRadius = blur(glowRadius)
            sh.shadowColor = UIColor(argb: glow)
            attrs[.shadow] = sh
        }
        let s = NSAttributedString(string: text, attributes: attrs)
        let w = s.size().width
        UIGraphicsPushContext(c)
        s.draw(at: CGPoint(x: cx - w / 2, y: baseline - font.ascender))
        UIGraphicsPopContext()
    }

    static func measure(_ text: String, _ font: UIFont) -> CGFloat {
        return (text as NSString).size(withAttributes: [.font: font]).width
    }
}

// MARK: - ProPainter

/// Draws the effects of the pro themes (see `KeyboardTheme.Pro`): gradient backgrounds with glows,
/// sparkles and artwork (heartbeat, circuits, perspective grid, flames, hexagons, waves, carbon),
/// and keys in many outlines (hexagon, cut corners, leaf, ticket, slanted, notched, drop ...)
/// drawn flat, as mechanical keycaps or as glass, with gradients, neon outlines, 3D edges, flames,
/// gloss and rainbow outlines. Port of ProPainter.java.
public enum ProPainter {

    // key outlines
    public static let SHAPE_ROUND = 0, SHAPE_CHAMFER = 2, SHAPE_BUBBLE = 3, SHAPE_HEX = 4, SHAPE_TECH = 5,
                      SHAPE_LEAF = 6, SHAPE_TICKET = 7, SHAPE_SLANT = 8, SHAPE_NOTCH = 9, SHAPE_DROP = 10
    // key effects
    public static let FX_NONE = 0, FX_FLAME = 1, FX_GLOSS = 2, FX_INNER_GLOW = 3
    // background artwork
    public static let ART_NONE = 0, ART_HEARTBEAT = 1, ART_CIRCUIT = 2, ART_GRID = 3, ART_FLAMES = 4,
                      ART_SPARKLE = 5, ART_HEX = 6, ART_WAVES = 7, ART_CARBON = 8

    public static let LETTER = 0, FUNCTION = 1, ENTER = 2

    // MARK: colors

    public static func over(_ base: ARGB, _ top: ARGB) -> ARGB { return ColorMath.over(base, top) }
    public static func mix(_ a: ARGB, _ b: ARGB, _ f: CGFloat) -> ARGB { return ColorMath.mix(a, b, f) }
    public static func withAlpha(_ c: ARGB, _ alpha255: Int) -> ARGB { return ColorMath.withAlpha(c, alpha255) }
    public static func darken(_ c: ARGB) -> ARGB { return ColorMath.darken(c) }
    public static func lighten(_ c: ARGB) -> ARGB { return ColorMath.lighten(c) }

    /// rainbow color for a spot across the keyboard (0..1 from the left edge)
    public static func rainbow(_ fx: CGFloat, _ fy: CGFloat, _ dark: Bool) -> ARGB {
        let hue = (Float(fx) * 300 + Float(fy) * 40).truncatingRemainder(dividingBy: 360)
        return ColorMath.hsvToColor(hue, dark ? 0.72 : 0.62, dark ? 1 : 0.78)
    }

    // MARK: background

    private static var bgCacheKey: String?
    private static var bgCacheImage: UIImage?

    /// The background, cached as an image for the given size (call on the main thread).
    public static func background(_ c: CGContext, _ t: KeyboardTheme, _ w: CGFloat, _ h: CGFloat, _ d: CGFloat) {
        guard w > 0, h > 0, t.pro != nil else { return }
        let tr = c.userSpaceToDeviceSpaceTransform
        let scale = max(1, min(4, (tr.a * tr.a + tr.b * tr.b).squareRoot()))
        let key = "\(t.id)\(Int(w))x\(Int(h))@\(scale)/\(d)"
        if bgCacheKey != key || bgCacheImage == nil {
            let format = UIGraphicsImageRendererFormat()
            format.scale = scale
            format.opaque = false
            let renderer = UIGraphicsImageRenderer(size: CGSize(width: w, height: h), format: format)
            bgCacheImage = renderer.image { ctx in
                paintBackground(ctx.cgContext, t, w, h, d)
            }
            bgCacheKey = key
        }
        if let img = bgCacheImage {
            UIGraphicsPushContext(c)
            img.draw(in: CGRect(x: 0, y: 0, width: w, height: h))
            UIGraphicsPopContext()
        }
    }

    /// drops the cached background (e.g. on memory warnings)
    public static func clearCache() {
        bgCacheKey = nil
        bgCacheImage = nil
    }

    /// Draws the background directly (no cache): the small previews in the theme list.
    public static func paintBackground(_ c: CGContext, _ t: KeyboardTheme, _ w: CGFloat, _ h: CGFloat, _ d: CGFloat) {
        guard let x = t.pro, w > 0, h > 0, d > 0 else { return }
        c.saveGState()
        defer { c.restoreGState() }
        let full = CGRect(x: 0, y: 0, width: w, height: h)
        if x.bg.count == 1 {
            PK.fillRect(c, full, x.bg[0])
        } else {
            var pos: [CGFloat] = []
            for i in 0..<x.bg.count { pos.append(CGFloat(i) / CGFloat(x.bg.count - 1)) }
            PK.fillLinear(c, PK.rectPath(full), 0, 0, x.diagonal ? w : 0, h, x.bg, pos)
        }
        let size = max(w, h)
        for i in 0..<x.blobColor.count {
            let cx = x.blobX[i] * w, cy = x.blobY[i] * h, r = max(1, x.blobR[i] * size)
            let col = x.blobColor[i]
            PK.fillRadial(c, PK.circle(cx, cy, r), cx, cy, r, [col, col & 0x00FFFFFF])
        }
        let rnd = JavaRandom(Int64(JavaRandom.javaHash(t.id)))
        switch x.art {
        case ART_HEARTBEAT: heartbeat(c, x, w, h, d)
        case ART_CIRCUIT: circuit(c, x, w, h, d, rnd)
        case ART_GRID: grid(c, x, w, h, d)
        case ART_FLAMES: edgeFlames(c, x, w, h, d, rnd)
        case ART_HEX: hexes(c, x, w, h, d)
        case ART_WAVES: waves(c, x, w, h, d)
        case ART_CARBON: carbon(c, x, w, h, d)
        default: break
        }
        // Android reuses one Paint: after the heartbeat / circuit artwork its stroke cap is round
        let cap: CGLineCap = (x.art == ART_HEARTBEAT || x.art == ART_CIRCUIT) ? .round : .butt
        if x.stars != 0 && d > 0 {
            let n = Int(min(140, w * h / (d * d * 700)))
            if n > 0 {
                for _ in 0..<n {
                    let sx = CGFloat(rnd.nextFloat()) * w
                    let sy = CGFloat(rnd.nextFloat()) * h
                    let f1 = rnd.nextFloat()
                    let f2 = rnd.nextFloat()
                    let sr = CGFloat(0.4 + f1 * f2 * 1.4) * d
                    let a = Int(Float(ColorMath.alpha(x.stars)) * (0.25 + 0.75 * rnd.nextFloat()))
                    let col = (x.stars & 0x00FFFFFF) | (UInt32(max(0, min(255, a))) << 24)
                    PK.fill(c, PK.circle(sx, sy, sr), col)
                    if sr > 1.3 * d { // a few bigger ones get a small cross of light
                        PK.line(c, sx - sr * 2.6, sy, sx + sr * 2.6, sy, col, 0.6 * d, cap: cap)
                        PK.line(c, sx, sy - sr * 2.6, sx, sy + sr * 2.6, col, 0.6 * d, cap: cap)
                    }
                }
            }
        }
        if x.art == ART_SPARKLE { sparkles(c, x, w, h, d, rnd) }
    }

    /// glowing line: soft wide strokes under a crisp one with a white core
    static func glowPath(_ c: CGContext, _ path: CGPath, _ color: ARGB, _ width: CGFloat, _ d: CGFloat) {
        PK.stroke(c, path, (color & 0x00FFFFFF) | 0x33000000, width * 5, cap: .round, join: .round)
        PK.stroke(c, path, (color & 0x00FFFFFF) | 0x66000000, width * 2.4, cap: .round, join: .round)
        PK.stroke(c, path, color, width, cap: .round, join: .round)
        PK.stroke(c, path, ColorMath.argb(200, 255, 255, 255), width * 0.35, cap: .round, join: .round)
    }

    private static func heartbeat(_ c: CGContext, _ x: KeyboardTheme.Pro, _ w: CGFloat, _ h: CGFloat, _ d: CGFloat) {
        let cx = w * 0.5, cy = h * 0.48, s = min(w * 0.5, h * 0.62)
        let heart = CGMutablePath()
        heart.move(to: CGPoint(x: cx, y: cy + s * 0.42))
        heart.addCurve(to: CGPoint(x: cx, y: cy - s * 0.28),
                       control1: CGPoint(x: cx - s * 0.95, y: cy - s * 0.15),
                       control2: CGPoint(x: cx - s * 0.45, y: cy - s * 0.75))
        heart.addCurve(to: CGPoint(x: cx, y: cy + s * 0.42),
                       control1: CGPoint(x: cx + s * 0.45, y: cy - s * 0.75),
                       control2: CGPoint(x: cx + s * 0.95, y: cy - s * 0.15))
        heart.closeSubpath()
        PK.fillRadial(c, heart, cx, cy, s, [(x.artColor & 0x00FFFFFF) | 0x26000000, x.artColor & 0x00FFFFFF])
        glowPath(c, heart, x.artColor, 2.2 * d, d)
        // the heartbeat line across the whole width
        let ecg = CGMutablePath()
        let y = cy + s * 0.05
        ecg.move(to: CGPoint(x: 0, y: y))
        let beat: [CGFloat] = [0.30, 0, 0.33, -0.05, 0.36, 0, 0.40, 0, 0.43, 0.12, 0.46, -0.42,
                               0.50, 0.30, 0.53, -0.12, 0.56, 0, 0.62, 0, 0.65, -0.06, 0.68, 0]
        var i = 0
        while i < beat.count {
            ecg.addLine(to: CGPoint(x: w * beat[i], y: y + beat[i + 1] * s))
            i += 2
        }
        ecg.addLine(to: CGPoint(x: w, y: y))
        glowPath(c, ecg, x.artColor2 != 0 ? x.artColor2 : x.artColor, 1.6 * d, d)
    }

    private static func circuit(_ c: CGContext, _ x: KeyboardTheme.Pro, _ w: CGFloat, _ h: CGFloat, _ d: CGFloat,
                                _ rnd: JavaRandom) {
        let n = Int(max(10, w / (d * 26)))
        for _ in 0..<n {
            let path = CGMutablePath()
            var px = CGFloat(rnd.nextFloat()) * w
            var py = CGFloat(rnd.nextFloat()) * h
            path.move(to: CGPoint(x: px, y: py))
            let segs = 2 + Int(rnd.nextInt(3))
            for _ in 0..<segs {
                let len = CGFloat(14 + rnd.nextFloat() * 40) * d
                let dir = rnd.nextInt(4)
                if dir == 0 { px += len } else if dir == 1 { px -= len }
                else if dir == 2 { px += len * 0.7; py += len * 0.7 } else { py -= len }
                path.addLine(to: CGPoint(x: px, y: py))
            }
            PK.stroke(c, path, x.artColor, 1.1 * d, cap: .round)
            PK.fill(c, PK.circle(px, py, 2.2 * d), x.artColor)
            PK.fill(c, PK.circle(px, py, 5 * d), (x.artColor & 0x00FFFFFF) | 0x33000000)
        }
    }

    private static func grid(_ c: CGContext, _ x: KeyboardTheme.Pro, _ w: CGFloat, _ h: CGFloat, _ d: CGFloat) {
        let horizon = h * 0.30, vx = w * 0.5
        // a striped sun on the horizon
        if x.artColor2 != 0 {
            let sr = min(w, h) * 0.28
            c.saveGState()
            c.clip(to: CGRect(x: 0, y: 0, width: w, height: horizon))
            PK.fillLinear(c, PK.circle(vx, horizon, sr), 0, horizon - sr, 0, horizon, [x.artColor2, x.artColor])
            let stripe = x.bg[x.bg.count - 1]
            for i in 1...5 {
                let fi = CGFloat(i)
                let sy = horizon - sr * (0.08 + fi * 0.13)
                PK.fillRect(c, PK.rect(vx - sr, sy, vx + sr, sy + fi * 0.9 * d), stripe)
            }
            c.restoreGState()
        }
        for i in -12...12 {
            let fi = CGFloat(i)
            let bx = vx + fi * w * 0.11
            let col: ARGB = i == 0 ? x.artColor : (x.artColor & 0x00FFFFFF) | 0xAA000000
            PK.line(c, vx + fi * w * 0.012, horizon, bx, h, col, 1.2 * d)
        }
        for i in 0..<12 {
            let f = CGFloat(i) / 12
            let y = horizon + (h - horizon) * f * f
            let a = UInt32(Int(Float(60) + Float(195) * Float(f)))
            PK.line(c, 0, y, w, y, (x.artColor & 0x00FFFFFF) | (a << 24), 1.2 * d)
        }
        PK.fillLinear(c, PK.rectPath(PK.rect(0, horizon - 4 * d, w, horizon + 18 * d)), 0, horizon - 4 * d, 0,
                      horizon + 18 * d, [(x.artColor & 0x00FFFFFF) | 0x88000000, x.artColor & 0x00FFFFFF])
    }

    /// one flame tongue standing on (x, base), pointing up
    static func flame(_ c: CGContext, _ fx: CGFloat, _ base: CGFloat, _ fw: CGFloat, _ fh: CGFloat,
                      _ color: ARGB, _ lean: CGFloat) {
        let f = CGMutablePath()
        f.move(to: CGPoint(x: fx - fw / 2, y: base))
        f.addCurve(to: CGPoint(x: fx + lean, y: base - fh),
                   control1: CGPoint(x: fx - fw * 0.55, y: base - fh * 0.45),
                   control2: CGPoint(x: fx + lean - fw * 0.15, y: base - fh * 0.6))
        f.addCurve(to: CGPoint(x: fx + fw / 2, y: base),
                   control1: CGPoint(x: fx + lean + fw * 0.05, y: base - fh * 0.55),
                   control2: CGPoint(x: fx + fw * 0.6, y: base - fh * 0.4))
        f.closeSubpath()
        PK.fillLinear(c, f, 0, base, 0, base - fh,
                      [color, (color & 0x00FFFFFF) | 0x99000000, color & 0x00FFFFFF], [0, 0.5, 1])
    }

    private static func edgeFlames(_ c: CGContext, _ x: KeyboardTheme.Pro, _ w: CGFloat, _ h: CGFloat, _ d: CGFloat,
                                   _ rnd: JavaRandom) {
        let n = Int(w / (d * 7))
        if n > 0 {
            for i in 0..<n { // along the bottom
                let fx = CGFloat(rnd.nextFloat()) * w
                let a1 = rnd.nextFloat(), a2 = rnd.nextFloat()
                let fh = CGFloat(14 + a1 * a2 * 70) * d
                let fw = CGFloat(8 + rnd.nextFloat() * 14) * d
                let lean = CGFloat(rnd.nextFloat() - 0.5) * 14 * d
                flame(c, fx, h, fw, fh, i % 3 == 0 ? x.artColor2 : x.artColor, lean)
            }
        }
        c.saveGState() // and hanging from the top
        PK.scale(c, 1, -1, w / 2, h / 2)
        let half = n / 2
        if half > 0 {
            for _ in 0..<half {
                let fx = CGFloat(rnd.nextFloat()) * w
                let a1 = rnd.nextFloat(), a2 = rnd.nextFloat()
                let fh = CGFloat(8 + a1 * a2 * 40) * d
                let fw = CGFloat(8 + rnd.nextFloat() * 12) * d
                let lean = CGFloat(rnd.nextFloat() - 0.5) * 10 * d
                flame(c, fx, h, fw, fh, x.artColor, lean)
            }
        }
        c.restoreGState()
    }

    private static func sparkles(_ c: CGContext, _ x: KeyboardTheme.Pro, _ w: CGFloat, _ h: CGFloat, _ d: CGFloat,
                                 _ rnd: JavaRandom) {
        let n = Int(max(8, w * h / (d * d * 9000)))
        for _ in 0..<n {
            let sx = CGFloat(rnd.nextFloat()) * w
            let sy = CGFloat(rnd.nextFloat()) * h
            let a1 = rnd.nextFloat(), a2 = rnd.nextFloat()
            let s = CGFloat(4 + a1 * a2 * 16) * d
            PK.fillRadial(c, PK.circle(sx, sy, s * 1.4), sx, sy, s * 1.4,
                          [(x.artColor & 0x00FFFFFF) | 0x88000000, x.artColor & 0x00FFFFFF])
            PK.fill(c, glintPath(sx, sy, s), 0xFFFFFFFF) // a four-pointed glint
        }
    }

    /// a four-pointed glint (quadratic curves through the centre)
    static func glintPath(_ x: CGFloat, _ y: CGFloat, _ s: CGFloat) -> CGPath {
        let star = CGMutablePath()
        let ctr = CGPoint(x: x, y: y)
        star.move(to: CGPoint(x: x, y: y - s))
        star.addQuadCurve(to: CGPoint(x: x + s, y: y), control: ctr)
        star.addQuadCurve(to: CGPoint(x: x, y: y + s), control: ctr)
        star.addQuadCurve(to: CGPoint(x: x - s, y: y), control: ctr)
        star.addQuadCurve(to: CGPoint(x: x, y: y - s), control: ctr)
        return star
    }

    private static func hexes(_ c: CGContext, _ x: KeyboardTheme.Pro, _ w: CGFloat, _ h: CGFloat, _ d: CGFloat) {
        let r = 16 * d, hw = CGFloat(3.0.squareRoot()) * r
        guard r > 0 else { return }
        var row = 0
        var y: CGFloat = 0
        while y < h + r {
            var cx = CGFloat(row % 2) * hw / 2
            while cx < w + hw {
                let fade = 0.35 + 0.65 * (1 - abs(cx / w - 0.5) * 2)
                let a = Int(Float(ColorMath.alpha(x.artColor)) * Float(fade))
                let col = (x.artColor & 0x00FFFFFF) | (UInt32(max(0, min(255, a))) << 24)
                let hex = CGMutablePath()
                for k in 0..<6 {
                    let ang = Double.pi / 3 * Double(k) + Double.pi / 6
                    let p = CGPoint(x: cx + CGFloat(cos(ang)) * r, y: y + CGFloat(sin(ang)) * r)
                    if k == 0 { hex.move(to: p) } else { hex.addLine(to: p) }
                }
                hex.closeSubpath()
                PK.stroke(c, hex, col, 0.9 * d)
                cx += hw
            }
            y += r * 1.5
            row += 1
        }
    }

    private static func waves(_ c: CGContext, _ x: KeyboardTheme.Pro, _ w: CGFloat, _ h: CGFloat, _ d: CGFloat) {
        let step = max(0.5, 6 * d)
        for k in 0..<4 {
            let fk = CGFloat(k)
            let wave = CGMutablePath()
            let base = h * (0.35 + fk * 0.17), amp = h * (0.06 + 0.02 * fk)
            wave.move(to: CGPoint(x: 0, y: base))
            var px: CGFloat = 0
            while px <= w {
                let v = sin(Double(px / w) * Double.pi * (2 + Double(k) * 0.5) + Double(k))
                wave.addLine(to: CGPoint(x: px, y: base + CGFloat(v) * amp))
                px += step
            }
            wave.addLine(to: CGPoint(x: w, y: h))
            wave.addLine(to: CGPoint(x: 0, y: h))
            wave.closeSubpath()
            let col: ARGB = k % 2 == 0 ? x.artColor : (x.artColor2 != 0 ? x.artColor2 : x.artColor)
            PK.fillLinear(c, wave, 0, base - amp, 0, h, [(col & 0x00FFFFFF) | 0x40000000, col & 0x00FFFFFF])
        }
    }

    /// carbon fibre: a fine woven pattern of short diagonal strokes
    private static func carbon(_ c: CGContext, _ x: KeyboardTheme.Pro, _ w: CGFloat, _ h: CGFloat, _ d: CGFloat) {
        let s = 4 * d
        guard s > 0 else { return }
        // strokes of one color are collected into one path (Android draws them one by one)
        let strong = CGMutablePath(), weak = CGMutablePath()
        var row = 0
        var y: CGFloat = 0
        while y < h + s {
            var px = CGFloat(row % 2) * s
            while px < w + s {
                strong.move(to: CGPoint(x: px, y: y))
                strong.addLine(to: CGPoint(x: px + s, y: y + s))
                weak.move(to: CGPoint(x: px + s, y: y))
                weak.addLine(to: CGPoint(x: px + 2 * s, y: y - s))
                px += 2 * s
            }
            y += s
            row += 1
        }
        PK.stroke(c, strong, x.artColor, 1.4 * d)
        let half = (x.artColor & 0x00FFFFFF) | (UInt32(ColorMath.alpha(x.artColor) / 2) << 24)
        PK.stroke(c, weak, half, 1.4 * d)
    }

    // MARK: key outlines

    private static func poly(_ out: CGMutablePath, _ xy: [CGFloat]) {
        out.move(to: CGPoint(x: xy[0], y: xy[1]))
        var i = 2
        while i + 1 < xy.count {
            out.addLine(to: CGPoint(x: xy[i], y: xy[i + 1]))
            i += 2
        }
        out.closeSubpath()
    }

    /// The outline of a key (or a popup bubble) in the theme's shape: hexagon, cut corners, leaf,
    /// ticket, slanted, notched or drop. `x` nil or SHAPE_ROUND: a rounded rectangle.
    public static func shapePath(_ x: KeyboardTheme.Pro?, _ r: CGRect, _ rad: CGFloat, _ d: CGFloat) -> CGPath {
        let out = CGMutablePath()
        let w = r.width, h = r.height, m = min(w, h)
        let shape = x?.shape ?? SHAPE_ROUND
        let cut: CGFloat = x?.cut ?? 0
        let L = r.minX, T = r.minY, R = r.maxX, B = r.maxY
        switch shape {
        case SHAPE_CHAMFER:
            let k = m * (cut > 0 ? cut : 0.24)
            poly(out, [L + k, T, R - k, T, R, T + k, R, B - k, R - k, B, L + k, B, L, B - k, L, T + k])
        case SHAPE_HEX:
            let k = m * (cut > 0 ? cut : 0.3), cy = r.midY
            poly(out, [L + k, T, R - k, T, R, cy, R - k, B, L + k, B, L, cy])
        case SHAPE_TECH: // top-left and bottom-right corners cut, the others slightly round
            let k = m * (cut > 0 ? cut : 0.32), s = min(2.5 * d, m * 0.1)
            out.move(to: CGPoint(x: L + k, y: T))
            out.addLine(to: CGPoint(x: R - s, y: T))
            out.addQuadCurve(to: CGPoint(x: R, y: T + s), control: CGPoint(x: R, y: T))
            out.addLine(to: CGPoint(x: R, y: B - k))
            out.addLine(to: CGPoint(x: R - k, y: B))
            out.addLine(to: CGPoint(x: L + s, y: B))
            out.addQuadCurve(to: CGPoint(x: L, y: B - s), control: CGPoint(x: L, y: B))
            out.addLine(to: CGPoint(x: L, y: T + k))
            out.closeSubpath()
        case SHAPE_LEAF: // two opposite corners round, the other two sharp
            let big = m * (cut > 0 ? cut : 0.5), s = min(2.5 * d, m * 0.1)
            _ = PK.roundRect(r, big, s, big, s, into: out)
        case SHAPE_TICKET: // corners cut inwards in a quarter circle
            let q = m * (cut > 0 ? cut : 0.2)
            out.move(to: CGPoint(x: L + q, y: T))
            out.addLine(to: CGPoint(x: R - q, y: T))
            PK.arcTo(out, R, T, q, 180, -90)
            out.addLine(to: CGPoint(x: R, y: B - q))
            PK.arcTo(out, R, B, q, 270, -90)
            out.addLine(to: CGPoint(x: L + q, y: B))
            PK.arcTo(out, L, B, q, 0, -90)
            out.addLine(to: CGPoint(x: L, y: T + q))
            PK.arcTo(out, L, T, q, 90, -90)
            out.closeSubpath()
        case SHAPE_SLANT: // a parallelogram, leaning forward
            let s = min(h * 0.16, w * 0.2)
            poly(out, [L + s, T, R, T, R - s, B, L, B])
        case SHAPE_NOTCH: // a chip: small round corners and a notch in the middle of the top edge
            let rr = min(3 * d, m * 0.12), nw = min(w * 0.36, 16 * d), nd = min(h * 0.09, 3.2 * d), cx = r.midX
            out.move(to: CGPoint(x: L + rr, y: T))
            out.addLine(to: CGPoint(x: cx - nw / 2 - nd, y: T))
            out.addLine(to: CGPoint(x: cx - nw / 2, y: T + nd))
            out.addLine(to: CGPoint(x: cx + nw / 2, y: T + nd))
            out.addLine(to: CGPoint(x: cx + nw / 2 + nd, y: T))
            out.addLine(to: CGPoint(x: R - rr, y: T))
            out.addQuadCurve(to: CGPoint(x: R, y: T + rr), control: CGPoint(x: R, y: T))
            out.addLine(to: CGPoint(x: R, y: B - rr))
            out.addQuadCurve(to: CGPoint(x: R - rr, y: B), control: CGPoint(x: R, y: B))
            out.addLine(to: CGPoint(x: L + rr, y: B))
            out.addQuadCurve(to: CGPoint(x: L, y: B - rr), control: CGPoint(x: L, y: B))
            out.addLine(to: CGPoint(x: L, y: T + rr))
            out.addQuadCurve(to: CGPoint(x: L + rr, y: T), control: CGPoint(x: L, y: T))
            out.closeSubpath()
        case SHAPE_DROP: // a water drop, pointed at the top
            let cx = r.midX
            let sw = min(w, h * 1.15) // curvature of a drop of normal width; wide keys stay flat
            let sh = T + h * 0.6
            out.move(to: CGPoint(x: cx, y: T))
            out.addCurve(to: CGPoint(x: R, y: sh), control1: CGPoint(x: cx + sw * 0.10, y: T + h * 0.10),
                         control2: CGPoint(x: R, y: T + h * 0.26))
            out.addCurve(to: CGPoint(x: R - sw * 0.5, y: B), control1: CGPoint(x: R, y: T + h * 0.88),
                         control2: CGPoint(x: R - sw * 0.20, y: B))
            out.addLine(to: CGPoint(x: L + sw * 0.5, y: B))
            out.addCurve(to: CGPoint(x: L, y: sh), control1: CGPoint(x: L + sw * 0.20, y: B),
                         control2: CGPoint(x: L, y: T + h * 0.88))
            out.addCurve(to: CGPoint(x: cx, y: T), control1: CGPoint(x: L, y: T + h * 0.26),
                         control2: CGPoint(x: cx - sw * 0.10, y: T + h * 0.10))
            out.closeSubpath()
        case SHAPE_BUBBLE:
            let rr = m * 0.42
            _ = PK.roundRect(r, rr, rr, rr, rr, into: out)
        default:
            _ = PK.roundRect(r, rad, rad, rad, rad, into: out)
        }
        return out
    }

    // MARK: keys

    /// Draws one key. `r` is the key's rectangle.
    /// - Parameters:
    ///   - kind: LETTER, FUNCTION or ENTER
    ///   - tint: rainbow color of this key (used when the theme is a rainbow theme)
    ///   - alpha: key opacity 0...255 (photo background)
    public static func key(_ c: CGContext, _ r: CGRect, _ rad: CGFloat, _ t: KeyboardTheme, _ kind: Int,
                           _ pressed: Bool, _ tint: ARGB, _ d: CGFloat, _ alpha: Int) {
        guard let x = t.pro else { return }
        if x.keycap {
            keycap(c, r, rad, t, kind, pressed, tint, d, alpha)
            return
        }
        c.saveGState()
        defer { c.restoreGState() }
        let line: ARGB = x.rainbow ? tint : (kind == ENTER && x.line != 0 ? enterLine(t) : x.line)
        let glow: ARGB = x.rainbow && x.glow != 0 ? tint : x.glow
        let lift: CGFloat = x.edge != 0 ? 3 * d : 0
        let sink: CGFloat = pressed ? lift * 0.7 : 0 // a pressed 3D key goes down

        // 3D edge under the key
        if x.edge != 0 {
            let edge = x.rainbow ? darken(tint) : x.edge
            let col = withAlpha(edge, alpha)
            c.saveGState()
            if glow != 0 { PK.setShadow(c, x.glowDp * d, glow, paintAlpha: ColorMath.alpha(col)) }
            PK.fill(c, shapePath(x, r.offsetBy(dx: 0, dy: lift), rad, d), col)
            c.restoreGState()
        }
        let rr = r.offsetBy(dx: 0, dy: sink)
        let s = shapePath(x, rr, rad, d)

        // glow behind the key (a neon key without a 3D edge)
        if glow != 0 && x.edge == 0 && line != 0 {
            let col = withAlpha(glow, min(alpha, 170))
            c.saveGState()
            PK.setShadow(c, x.glowDp * d, glow, paintAlpha: ColorMath.alpha(col))
            PK.stroke(c, s, col, max(1, x.lineDp) * d)
            c.restoreGState()
        }

        // backing plate: the artwork stays behind see-through keys
        if x.plate != 0 {
            PK.fill(c, s, withAlpha(x.plate, alpha))
        }

        // the key face
        let top = faceTop(t, kind), bottom = faceBottom(t, kind)
        if top != bottom {
            PK.fillLinear(c, s, 0, rr.minY, 0, rr.maxY, [withAlpha(top, alpha), withAlpha(bottom, alpha)])
        } else {
            PK.fill(c, s, withAlpha(top, alpha))
        }

        effects(c, rr, s, x, line != 0 ? line : x.fxColor, d)

        // light reflection on the upper half
        if x.sheen != 0 {
            PK.fillLinear(c, s, 0, rr.minY, 0, rr.midY, [x.sheen, x.sheen & 0x00FFFFFF])
        }

        if pressed {
            PK.fill(c, s, x.dark ? 0x33FFFFFF : 0x1A000000)
        }

        // crisp outline on top
        if line != 0 {
            PK.stroke(c, s, withAlpha(line, alpha), max(0.8, x.lineDp) * d)
            if x.shape == SHAPE_CHAMFER { hudTicks(c, rr, line, d) }
        }
    }

    /// face colors: letters as set; function keys and Enter only a little different (2.6)
    public static func faceTop(_ t: KeyboardTheme, _ kind: Int) -> ARGB {
        guard let x = t.pro else { return t.key }
        return kind == ENTER ? over(x.keyTop, enterTint(t)) : kind == FUNCTION ? x.fnTop : x.keyTop
    }

    public static func faceBottom(_ t: KeyboardTheme, _ kind: Int) -> ARGB {
        guard let x = t.pro else { return t.key }
        return kind == ENTER ? over(x.keyBottom, enterTint(t)) : kind == FUNCTION ? x.fnBottom : x.keyBottom
    }

    private static func enterTint(_ t: KeyboardTheme) -> ARGB {
        let dark = t.pro?.dark ?? t.isDark
        let a: ARGB = dark ? 0x30 : 0x26
        return (t.accent & 0x00FFFFFF) | (a << 24)
    }

    private static func enterLine(_ t: KeyboardTheme) -> ARGB {
        return mix(t.pro?.line ?? 0, t.accent | 0xFF000000, 0.6)
    }

    /// key effects inside the key face: flames, gloss, inner glow, glass
    private static func effects(_ c: CGContext, _ r: CGRect, _ s: CGPath, _ x: KeyboardTheme.Pro,
                                _ color: ARGB, _ d: CGFloat) {
        if x.fx == FX_NONE && !x.glass { return }
        c.saveGState()
        c.addPath(s)
        c.clip()
        switch x.fx {
        case FX_FLAME:
            let seedF = Float(r.minX) * 31 + Float(r.minY) * 17
            let rnd = JavaRandom(seedF.isFinite ? Int64(seedF) : 0)
            let n = max(3, Int(r.width / (6 * d)))
            PK.fillLinear(c, PK.rectPath(r), 0, r.maxY, 0, r.minY,
                          [(x.fxColor & 0x00FFFFFF) | 0x66000000, x.fxColor & 0x00FFFFFF])
            for i in 0..<n {
                let fx = r.minX + r.width * (CGFloat(i) + 0.5) / CGFloat(n) + CGFloat(rnd.nextFloat() - 0.5) * 4 * d
                let fh = r.height * CGFloat(0.25 + rnd.nextFloat() * 0.35)
                let fw = CGFloat(5 + rnd.nextFloat() * 5) * d
                let col = i % 2 == 0 ? x.fxColor : lighten(x.fxColor)
                let lean = CGFloat(rnd.nextFloat() - 0.5) * 5 * d
                flame(c, fx, r.maxY + d, fw, fh, col, lean)
            }
        case FX_GLOSS:
            let band = r.height * 0.24
            PK.fillLinear(c, PK.rectPath(PK.rect(r.minX, r.maxY - band, r.maxX, r.maxY)), 0, r.maxY - band, 0, r.maxY,
                          [darken(x.fxColor), x.fxColor])
            PK.fillRect(c, PK.rect(r.minX, r.maxY - band, r.maxX, r.maxY - band + 1.2 * d),
                        withAlpha(lighten(x.fxColor), 200))
            let sr = PK.rect(r.minX + 3 * d, r.minY + 2 * d, r.maxX - 3 * d, r.minY + r.height * 0.42)
            PK.fillLinear(c, PK.roundRect(sr, 6 * d), 0, sr.minY, 0, sr.maxY, [0x55FFFFFF, 0x00FFFFFF])
        case FX_INNER_GLOW:
            PK.fillLinear(c, PK.rectPath(r), 0, r.minY, 0, r.maxY,
                          [color & 0x00FFFFFF, (color & 0x00FFFFFF) | 0x59000000])
        default:
            break
        }
        if x.glass {
            // glass: darker towards the rim, a bright highlight at the top, a small reflection
            PK.fillRadial(c, PK.rectPath(r), r.midX, r.minY + r.height * 0.15, r.width * 0.9,
                          [0x00000000, x.dark ? 0x40000000 : 0x26000000])
            // a soft band of light across the top, above the letter (never over it)
            let sr = PK.rect(r.minX + r.width * 0.16, r.minY + r.height * 0.06, r.maxX - r.width * 0.16,
                             r.minY + r.height * 0.30)
            PK.fillLinear(c, PK.oval(sr), 0, sr.minY, 0, sr.maxY, [x.dark ? 0x4DFFFFFF : 0x99FFFFFF, 0x00FFFFFF])
            PK.fill(c, PK.circle(r.maxX - r.width * 0.26, r.maxY - r.height * 0.2, min(r.width, r.height) * 0.04),
                    x.dark ? 0x55FFFFFF : 0x88FFFFFF)
        }
        c.restoreGState()
    }

    /// sci-fi corner marks next to a chamfered key
    private static func hudTicks(_ c: CGContext, _ r: CGRect, _ color: ARGB, _ d: CGFloat) {
        let k = min(r.width, r.height) * 0.24, o = 2.4 * d * 0.707
        // short strokes parallel to the top-left and bottom-right cut corners, just outside them
        PK.line(c, r.minX - o + k * 0.2, r.minY + k * 0.8 - o, r.minX + k * 0.8 - o, r.minY + k * 0.2 - o,
                color, 1.6 * d, cap: .round)
        PK.line(c, r.maxX + o - k * 0.2, r.maxY - k * 0.8 + o, r.maxX - k * 0.8 + o, r.maxY - k * 0.2 + o,
                color, 1.6 * d, cap: .round)
        PK.fillRect(c, PK.rect(r.minX + k * 1.3, r.maxY - 1.6 * d, r.minX + k * 2.3, r.maxY), withAlpha(color, 230))
    }

    /// a mechanical keycap in the theme's outline: a darker body with a lighter top face
    private static func keycap(_ c: CGContext, _ r: CGRect, _ rad: CGFloat, _ t: KeyboardTheme, _ kind: Int,
                               _ pressed: Bool, _ tint: ARGB, _ d: CGFloat, _ alpha: Int) {
        guard let x = t.pro else { return }
        c.saveGState()
        defer { c.restoreGState() }
        let top = faceTop(t, kind), bottom = faceBottom(t, kind)
        let press: CGFloat = pressed ? 1.5 * d : 0
        // shadow under the cap
        let shadowR = CGRect(x: r.minX, y: r.minY + 2 * d, width: r.width, height: r.height)
        PK.fill(c, shapePath(x, shadowR, rad, d), x.dark ? 0x99000000 : 0x33000000)
        // body (the sides)
        var side = x.edge != 0 ? x.edge : darken(bottom)
        if kind == ENTER { side = over(side, enterTint(t)) }
        let body = shapePath(x, r, rad, d)
        PK.fillLinear(c, body, r.minX, 0, r.maxX, 0, [darken(side), side, darken(side)])
        if x.glow != 0 || x.line != 0 {
            let rim: ARGB = x.rainbow ? tint : (x.line != 0 ? x.line : x.glow)
            let col = withAlpha(rim, alpha)
            c.saveGState()
            if x.glow != 0 {
                PK.setShadow(c, x.glowDp * d, x.rainbow ? tint : x.glow, paintAlpha: ColorMath.alpha(col))
            }
            PK.stroke(c, body, col, max(0.8, x.lineDp) * d)
            c.restoreGState()
        }
        // top face, set in from the sides: more of the front side shows
        let inX = min(r.width * 0.09, 4.5 * d)
        let faceR = PK.rect(r.minX + inX, r.minY + 1.5 * d + press, r.maxX - inX, r.maxY - 6 * d + press)
        let face = shapePath(x, faceR, max(2 * d, rad * 0.75), d)
        PK.fillLinear(c, face, 0, faceR.minY, 0, faceR.maxY, [withAlpha(top, alpha), withAlpha(bottom, alpha)])
        // a thin light edge around the face
        PK.stroke(c, face, x.dark ? 0x40FFFFFF : 0x99FFFFFF, 0.8 * d)
        if pressed {
            PK.fill(c, face, x.dark ? 0x26FFFFFF : 0x14000000)
        }
    }

    /// How far a key's label moves down: pressed 3D keys sink, keycap labels sit on the top face,
    /// drop keys have their middle lower. `keyH` = the key's full (not inset) height.
    public static func labelShift(_ t: KeyboardTheme, _ pressed: Bool, _ d: CGFloat, _ keyH: CGFloat) -> CGFloat {
        guard let x = t.pro else { return 0 }
        var s: CGFloat = 0
        if x.keycap { s += (pressed ? 1.5 * d : 0) - 2.25 * d }
        else if pressed && x.edge != 0 { s += 3 * d * 0.7 }
        if x.shape == SHAPE_DROP { s += keyH * 0.07 }
        return s
    }
}
