import UIKit
import CoreGraphics

/// Every popup of the keyboard, drawn in one style (setting "popup theme"): the letter shown above
/// a pressed key, and the popups with several options (long-press menu of a key, language list).
/// Port of PressEffect.java (driven on Android by PressEffectView).
///
/// SIMPLE is the plain look. The others are animated light effects, all drawn in code:
/// BEAM       a triangular beam of light from the finger up to a glowing frame
/// LIGHTNING  lightning strikes from the finger into the frame, sparks fly, electricity crackles
/// RADIANCE   rays of light turn behind the frame, shock rings spread from the key
/// PLASMA     energy orbs full of electric arcs, tied to the finger by a thin arc
/// HOLOGRAM   a projector on the key casts a flickering hologram with scan lines
/// AUTO picks BEAM for dark pro themes and SIMPLE for the others.
///
/// Animations are a pure function of `time` (seconds since the key went down / the popup opened):
/// redraw on every display frame (CADisplayLink) while `isAnimated(style)`; on release fade the
/// view out over `fadeDuration` (Android: a layer alpha over 140 ms).
public enum PressEffect {

    public static let AUTO = "auto", SIMPLE = "simple", BEAM = "beam", LIGHTNING = "lightning",
                      RADIANCE = "radiance", PLASMA = "plasma", HOLOGRAM = "hologram"
    /// in the order of the settings screen
    public static let ALL: [String] = [AUTO, SIMPLE, BEAM, LIGHTNING, RADIANCE, PLASMA, HOLOGRAM]

    /// fade-out after release (PressEffectView.FADE)
    public static let fadeDuration: TimeInterval = 0.14

    public struct Style {
        public let id: String
        public let name: String      // Persian (strings.xml popup_style_names)
        public let summary: String   // Persian (strings.xml popup_style_descs)
        public init(id: String, name: String, summary: String) {
            self.id = id
            self.name = name
            self.summary = summary
        }
    }

    /// title of the setting (strings.xml popup_style_title)
    public static let settingTitle = "تم پاپ‌آپ"

    public static var styles: [Style] {
        return [
            Style(id: AUTO, name: "خودکار", summary: "هماهنگ با تم: پرتو نور در تم‌های حرفه‌ای تیره، ساده در بقیه"),
            Style(id: SIMPLE, name: "ساده", summary: "یک مستطیل ساده، مثل قبل"),
            Style(id: BEAM, name: "پرتو نور", summary: "پرتوی مثلثی نور از کلید تا حرف"),
            Style(id: LIGHTNING, name: "رعد و برق", summary: "صاعقه و جرقه از کلید تا حرف"),
            Style(id: RADIANCE, name: "تابش نور", summary: "پرتوهای چرخان نور و موج ضربه"),
            Style(id: PLASMA, name: "گوی پلاسما", summary: "گوی انرژی پر از رشته‌های برق"),
            Style(id: HOLOGRAM, name: "هولوگرام", summary: "تصویر سه‌بعدی با خطوط اسکن"),
        ]
    }

    /// the style to draw for a setting and a theme
    public static func resolve(_ style: String, theme: KeyboardTheme) -> String {
        if style.isEmpty || style == AUTO { return theme.isPro && theme.isDark ? BEAM : SIMPLE }
        if ALL.contains(style) { return style }
        return SIMPLE
    }

    /// PressEffect.fancy: every style but SIMPLE is animated
    public static func fancy(_ style: String?) -> Bool {
        guard let s = style else { return false }
        return s != SIMPLE
    }

    public static func isAnimated(_ style: String) -> Bool {
        return fancy(style)
    }

    /// animated once resolved for this theme ("auto" may resolve to SIMPLE)
    public static func isAnimated(_ style: String, theme: KeyboardTheme) -> Bool {
        return fancy(resolve(style, theme: theme))
    }

    /// distance between key and frame the effect needs to be seen (dp)
    public static func minGapDp(_ style: String) -> CGFloat {
        switch style {
        case BEAM, HOLOGRAM, LIGHTNING: return 38
        case PLASMA: return 30
        case RADIANCE: return 26
        default: return 0
        }
    }

    /// room around the frame the effect draws into (PressEffect.margin)
    public static func bubbleMargin(_ style: String, bubbleWidth bw: CGFloat, bubbleHeight bh: CGFloat,
                                    d: CGFloat) -> CGFloat {
        switch style {
        case RADIANCE: return max(bw, bh) * 0.85
        case PLASMA: return max(bw, bh) * 0.58
        case LIGHTNING: return max(bw, bh) * 0.5 + 8 * d
        default: return max(bw, bh) * 0.25 + 8 * d // the frame's halo fades out inside it
        }
    }

    /// main color of the effect: the theme's glow, outline or accent color.
    /// fx, fy: the key's centre as fractions of the keyboard (rainbow themes).
    public static func color(_ t: KeyboardTheme, _ fx: CGFloat, _ fy: CGFloat) -> ARGB {
        if let x = t.pro {
            if x.rainbow { return ProPainter.rainbow(fx, fy, t.isDark) }
            if x.glow != 0 && !grayish(x.glow) { return x.glow | 0xFF000000 }
            if x.line != 0 && !grayish(x.line) { return x.line | 0xFF000000 }
        }
        return t.accent | 0xFF000000
    }

    private static func grayish(_ c: ARGB) -> Bool {
        let r = ColorMath.red(c), g = ColorMath.green(c), b = ColorMath.blue(c)
        return max(r, max(g, b)) - min(r, min(g, b)) < 40
    }

    /// a new random seed for a press (PressEffectView.begin)
    public static func newSeed() -> Int32 {
        let ms = UInt64(max(0, Date().timeIntervalSince1970 * 1000))
        return Int32(truncatingIfNeeded: (ms &* 2654435761) >> 8)
    }

    /// one option of a popup with several options
    public struct MenuItem {
        public let label: String
        public let code: Int
        /// drawn instead of the label when set (tinted like the text)
        public let icon: UIImage?
        public init(label: String, code: Int, icon: UIImage? = nil) {
            self.label = label
            self.code = code
            self.icon = icon
        }
    }

    // MARK: - contract entry points

    /// The popup of a pressed key (`time` = seconds since the key went down). The light starts at
    /// the key (as in the Android previews); use the full overload to follow the finger.
    public static func drawBubble(_ c: CGContext, style: String, theme: KeyboardTheme, bubble: CGRect, key: CGRect,
                                  text: String, time: TimeInterval, d: CGFloat) {
        drawBubble(c, style: style, theme: theme, bubble: bubble, key: key, text: text, time: time, d: d,
                   tip: CGPoint(x: key.midX, y: key.minY + key.height * 0.38), seed: defaultSeed(key), alt: false,
                   color: nil)
    }

    /// A popup with several options. `time` = seconds since the popup opened (and since the
    /// selection changed: use the full overload to pass a separate selection time).
    public static func drawMenu(_ c: CGContext, style: String, theme: KeyboardTheme, panel: CGRect, items: [MenuItem],
                                itemRects: [CGRect], selected: Int, key: CGRect, time: TimeInterval, d: CGFloat) {
        let tip = CGPoint(x: selected >= 0 && selected < itemRects.count ? itemRects[selected].midX : key.midX,
                          y: key.minY + key.height * 0.45)
        drawMenu(c, style: style, theme: theme, panel: panel, items: items, itemRects: itemRects, selected: selected,
                 key: key, time: time, d: d, selectionTime: time, tip: tip, seed: defaultSeed(key), color: nil)
    }

    // MARK: - full entry points

    /// The popup of a pressed key (PressEffect.draw).
    /// - Parameters:
    ///   - tip: where the light leaves the key (under the finger)
    ///   - seed: different for every press (shapes of lightning and arcs), see `newSeed()`
    ///   - alt: the letter is an alternative (drawn in the accent color)
    ///   - color: effect color; nil = `color(theme, 0.5, 0.8)`
    public static func drawBubble(_ c: CGContext, style: String, theme: KeyboardTheme, bubble: CGRect, key: CGRect,
                                  text: String, time: TimeInterval, d: CGFloat, tip: CGPoint, seed: Int32,
                                  alt: Bool, color col: ARGB?) {
        let style = resolve(style, theme: theme)
        let color = col ?? PressEffect.color(theme, 0.5, 0.8)
        let t = ms(time)
        let tipX = tip.x, tipY = tip.y
        let label = text
        c.saveGState()
        defer { c.restoreGState() }
        let dark = theme.isDark
        switch style {
        case BEAM:
            beamTo(c, bubble.midX, bubble.maxY - 2 * d, bubble.width * 0.4, tipX, tipY, t, seed, color, d, dark)
            frame(c, theme, bubble, color, d, label, alt, pop(t), 0)
        case LIGHTNING:
            if t < 440 { strike(c, tipX, tipY, bubble.midX, bubble.maxY - d, bubble.width, t, seed, color, d) }
            sparks(c, tipX, tipY, t, seed, color, d)
            frame(c, theme, bubble, color, d, label, alt, pop(t), t < 170 ? 1 - CGFloat(t) / 170 : 0)
            c.saveGState()
            PK.scale(c, pop(t), pop(t), bubble.midX, bubble.maxY)
            crackle(c, bubble, t, seed, color, d)
            c.restoreGState()
        case RADIANCE:
            rays(c, bubble.midX, bubble.midY,
                 max(bubble.width, bubble.height) * 1.05 * max(0, easeOutBack(CGFloat(t) / 220)), t, color, d, dark)
            rings(c, tipX, tipY, t, color, d)
            frame(c, theme, bubble, color, d, label, alt, pop(t), 0)
        case PLASMA:
            let pp = 0.6 + 0.4 * easeOutBack(CGFloat(t) / 170)
            let ro = min(bubble.width, bubble.height) * 0.55 * pp
            tether(c, tipX, tipY, bubble.midX, bubble.midY + ro * 0.9, t, seed, color, d)
            orb(c, dark, bubble.midX, bubble.midY, ro, true, t, seed, color, d)
            let r1 = CGRect(x: bubble.midX - ro, y: bubble.midY - ro, width: 2 * ro, height: 2 * ro)
            let fill: ARGB = dark || alt ? 0xFFFFFFFF : ColorMath.mix(color, 0xFF000000, 0.4)
            letter(c, r1, label, fill, color, d, true, 0)
        case HOLOGRAM:
            hologram(c, theme, bubble, key, tipX, tipY, t, color, d, label, alt)
        default:
            simple(c, theme, bubble, label, alt, d)
        }
    }

    /// A popup with several options (PressEffect.menu): the panel takes the theme's colors and key
    /// shape, the chosen option lights up in a frame of its own, and the effect follows the choice.
    /// - Parameters:
    ///   - selected: the chosen option, -1 none yet
    ///   - selectionTime: seconds since the choice changed (or since the popup opened)
    ///   - time: seconds since the popup opened
    ///   - tip: the finger
    public static func drawMenu(_ c: CGContext, style: String, theme: KeyboardTheme, panel: CGRect, items: [MenuItem],
                                itemRects: [CGRect], selected sel: Int, key: CGRect, time: TimeInterval, d: CGFloat,
                                selectionTime: TimeInterval, tip: CGPoint, seed: Int32, color col: ARGB?) {
        let style = resolve(style, theme: theme)
        let color = col ?? PressEffect.color(theme, 0.5, 0.8)
        let t = ms(time), tSel = ms(selectionTime)
        let tipX = tip.x, tipY = tip.y
        c.saveGState()
        defer { c.restoreGState() }
        let dark = theme.isDark
        let count = min(items.count, itemRects.count)
        let chosen: CGRect? = sel >= 0 && sel < count ? itemRects[sel] : nil
        let open = 0.86 + 0.14 * easeOutBack(CGFloat(t) / 150)
        let since = min(t, tSel) // the light answers the opening and every new choice
        PK.scale(c, open, open, panel.midX, panel.maxY)
        let targetX = chosen?.midX ?? panel.midX
        let targetW = chosen?.width ?? min(panel.width, panel.height * 2)
        let sel32 = Int32(truncatingIfNeeded: sel)

        // the light reaching up from the finger, behind the panel
        switch style {
        case BEAM:
            beamTo(c, targetX, panel.maxY - 2 * d, targetW * 0.4, tipX, tipY, t, seed, color, d, dark)
        case LIGHTNING:
            if since < 440 {
                strike(c, tipX, tipY, targetX, panel.maxY - d, targetW, since, seed &+ (sel32 &* 131), color, d)
            }
            sparks(c, tipX, tipY, t, seed, color, d)
        case RADIANCE:
            rings(c, tipX, tipY, t, color, d)
        case PLASMA:
            if chosen != nil { tether(c, tipX, tipY, targetX, panel.maxY - d, t, seed, color, d) }
        case HOLOGRAM:
            projector(c, panel.minX + 6 * d, panel.maxX - 6 * d, panel.maxY, tipX, tipY, 16 * d, t, color, d, dark)
        default:
            break
        }

        // the panel
        let s = panelPath(theme, panel, d)
        if style == SIMPLE {
            simplePanel(c, theme, s, d)
        } else if style == HOLOGRAM {
            holoPanel(c, s, panel, t, color, d, dark)
        } else {
            frameBody(c, s, panel, color, d, dark, 0, 0)
        }

        // rays bursting from the chosen option
        if style == RADIANCE, let ch = chosen {
            rays(c, ch.midX, ch.midY, max(ch.width, ch.height) * max(0, easeOutBack(CGFloat(since) / 200)),
                 t, color, d, dark)
        }
        // the options
        for i in 0..<count {
            item(c, style, theme, items[i], itemRects[i], i == sel, tSel, t, seed, color, d, dark)
        }
        // electricity running around the chosen option
        if style == LIGHTNING, let ch = chosen {
            crackle(c, ch.insetBy(dx: 2.5 * d, dy: 2.5 * d), t, seed &+ sel32, color, d)
        }
    }

    // MARK: - the letter popup

    private static func ms(_ time: TimeInterval) -> Int64 {
        guard time.isFinite, time > 0 else { return 0 }
        return Int64(time * 1000)
    }

    private static func defaultSeed(_ key: CGRect) -> Int32 {
        let v = key.minX * 31 + key.minY * 17
        guard v.isFinite else { return 0 }
        return Int32(truncatingIfNeeded: Int64(v) &* 7919)
    }

    private static func regularFont(_ size: CGFloat) -> UIFont { return UIFont.systemFont(ofSize: max(1, size)) }
    private static func boldFont(_ size: CGFloat) -> UIFont { return UIFont.boldSystemFont(ofSize: max(1, size)) }

    /// the plain bubble: the theme's key color, the letter in the label color
    static func simple(_ c: CGContext, _ theme: KeyboardTheme, _ b: CGRect, _ text: String, _ alt: Bool, _ d: CGFloat) {
        let r1 = PK.rect(b.minX, b.minY, b.maxX, b.maxY - 2 * d)
        PK.fill(c, PK.roundRect(r1.offsetBy(dx: 0, dy: 2 * d), 12 * d), 0x40000000)
        PK.fill(c, PK.roundRect(r1, 12 * d), simpleFill(theme))
        if theme.stroke != 0 {
            PK.stroke(c, PK.roundRect(r1, 12 * d), theme.stroke, d)
        }
        let col: ARGB = alt ? theme.accent | 0xFF000000 : theme.text
        var size = r1.height * 0.5
        var font = regularFont(size)
        let stepSize = max(0.5, d)
        while PK.measure(text, font) > r1.width - 8 * d && size > 10 * d {
            size -= stepSize
            font = regularFont(size)
        }
        PK.drawText(c, text, r1.midX, r1.midY + size / 3, font, col)
    }

    private static func simpleFill(_ theme: KeyboardTheme) -> ARGB {
        let bg: ARGB = theme.isDark ? theme.keyPressed : 0xFFFFFFFF
        return theme.pro != nil ? ColorMath.over(theme.bg | 0xFF000000, bg) : bg // see-through pro keys
    }

    private static func pop(_ t: Int64) -> CGFloat {
        return 0.72 + 0.28 * easeOutBack(CGFloat(t) / 130)
    }

    /// a frame in the theme's key shape with the letter inside
    private static func frame(_ c: CGContext, _ theme: KeyboardTheme, _ b: CGRect, _ color: ARGB, _ d: CGFloat,
                              _ label: String, _ alt: Bool, _ pop: CGFloat, _ flash: CGFloat) {
        let dark = theme.isDark
        c.saveGState()
        PK.scale(c, pop, pop, b.midX, b.maxY)
        let s = ProPainter.shapePath(theme.pro, b, min(b.width, b.height) * 0.24, d)
        frameBody(c, s, b, color, d, dark, 0.75, flash)
        let fill = dark ? ColorMath.mix(color, 0xFFFFFFFF, alt ? 0.8 : 0.55)
            : ColorMath.mix(color, 0xFF000000, alt ? 0.15 : 0.35)
        letter(c, b, label, fill, color, d, dark || alt, 0)
        c.restoreGState()
    }

    /// The glowing frame: a halo (halo = its size against the frame, 0 = none), dark glass
    /// (light themes: white), light inside the edge, and the edge itself with a white-hot core.
    private static func frameBody(_ c: CGContext, _ s: CGPath, _ b: CGRect, _ color: ARGB, _ d: CGFloat,
                                  _ dark: Bool, _ halo: CGFloat, _ flash: CGFloat) {
        if halo > 0 {
            let hr = max(b.width, b.height) * (halo + 0.25 * flash)
            let base: CGFloat = dark ? 110 : 80
            PK.fillRadial(c, PK.circle(b.midX, b.midY, hr), b.midX, b.midY, hr,
                          [a(color, Int(base + 120 * flash)), a(color, 0)])
        }
        let top: ARGB = dark ? ColorMath.mix(0xFF000000, color, 0.18) : 0xFFFFFFFF
        let bottom: ARGB = dark ? 0xFF030305 : ColorMath.mix(0xFFFFFFFF, color, 0.12)
        PK.fillLinear(c, s, 0, b.minY, 0, b.maxY, [top, bottom])
        c.saveGState()
        c.addPath(s)
        c.clip()
        PK.stroke(c, s, a(color, dark ? 80 : 50), 8 * d, cap: .round, join: .round)
        c.restoreGState()
        PK.stroke(c, s, a(color, dark ? 70 : 45), 5 * d, cap: .round, join: .round)
        PK.stroke(c, s, color, 2.2 * d, cap: .round, join: .round)
        PK.stroke(c, s, dark ? 0xAAFFFFFF : 0xE6FFFFFF, 0.8 * d, cap: .round, join: .round)
    }

    private static func letter(_ c: CGContext, _ b: CGRect, _ text: String, _ fill: ARGB, _ glow: ARGB,
                               _ d: CGFloat, _ glowOn: Bool, _ dx: CGFloat) {
        var size = b.height * 0.5
        var font = boldFont(size)
        let stepSize = max(0.5, d)
        while PK.measure(text, font) > b.width - 10 * d && size > 10 * d {
            size -= stepSize
            font = boldFont(size)
        }
        PK.drawText(c, text, b.midX + dx, b.midY + size / 3, font, fill, glow: glow, glowRadius: glowOn ? 6 * d : 0)
    }

    // MARK: - popups with several options

    /// the outline of a whole panel: the theme's key shape with corner cuts of a fixed size
    private static func panelPath(_ theme: KeyboardTheme, _ r: CGRect, _ d: CGFloat) -> CGPath {
        let shape = theme.pro?.shape ?? ProPainter.SHAPE_ROUND
        let m = max(1, min(r.width, r.height))
        let want: CGFloat
        switch shape {
        case ProPainter.SHAPE_CHAMFER: want = 9 * d
        case ProPainter.SHAPE_HEX: want = 11 * d
        case ProPainter.SHAPE_TECH: want = 12 * d
        case ProPainter.SHAPE_LEAF: want = 18 * d
        case ProPainter.SHAPE_TICKET: want = 9 * d
        case ProPainter.SHAPE_SLANT, ProPainter.SHAPE_NOTCH: want = 0
        default:
            return PK.roundRect(r, 14 * d)
        }
        let panel = KeyboardTheme.Pro()
        panel.shape = shape
        panel.cut = want > 0 ? want / m : 0
        return ProPainter.shapePath(panel, r, 14 * d, d)
    }

    /// the outline of one option: the theme's key shape
    private static func cellPath(_ theme: KeyboardTheme, _ r: CGRect, _ d: CGFloat) -> CGPath {
        guard let x = theme.pro, x.shape != ProPainter.SHAPE_ROUND, x.shape != ProPainter.SHAPE_BUBBLE else {
            return PK.roundRect(r, 9 * d)
        }
        return ProPainter.shapePath(x, r, 9 * d, d)
    }

    private static func simplePanel(_ c: CGContext, _ theme: KeyboardTheme, _ s: CGPath, _ d: CGFloat) {
        c.saveGState()
        c.translateBy(x: 0, y: 2 * d)
        PK.fill(c, s, 0x33000000)
        c.restoreGState()
        PK.fill(c, s, simpleFill(theme))
        if theme.stroke != 0 {
            PK.stroke(c, s, theme.stroke, d)
        }
    }

    /// a hologram panel: dim, tinted, with moving scan lines and corner brackets
    private static func holoPanel(_ c: CGContext, _ s: CGPath, _ b: CGRect, _ t: Int64, _ color: ARGB,
                                  _ d: CGFloat, _ dark: Bool) {
        PK.fill(c, s, dark ? a(ColorMath.mix(0xFF000000, color, 0.12), 228) : a(0xFFFFFF, 232))
        PK.fill(c, s, a(color, dark ? 46 : 30))
        let step = 3.2 * d
        if step > 0 {
            c.saveGState()
            c.addPath(s)
            c.clip()
            let off = (CGFloat(t) * 0.03 * d).truncatingRemainder(dividingBy: step)
            let col = a(color, dark ? 55 : 40)
            var y = b.maxY - off
            while y > b.minY {
                PK.fillRect(c, PK.rect(b.minX, y, b.maxX, y + 0.9 * d), col)
                y -= step
            }
            c.restoreGState()
        }
        brackets(c, b, color, d)
    }

    private static func item(_ c: CGContext, _ style: String, _ theme: KeyboardTheme, _ it: MenuItem, _ r: CGRect,
                             _ chosen: Bool, _ tSel: Int64, _ t: Int64, _ seed: Int32, _ color: ARGB, _ d: CGFloat,
                             _ dark: Bool) {
        var idle: ARGB = theme.text | 0xFF000000
        if dark && fancy(style) { idle = ColorMath.mix(idle, color, 0.25) }
        if style == SIMPLE {
            var fg = idle
            if chosen {
                let r1 = r.insetBy(dx: 2 * d, dy: 2 * d)
                let accent: ARGB = theme.accent | 0xFF000000
                PK.fill(c, cellPath(theme, r1, d), accent)
                fg = ColorMath.luminance(accent) > 0.62 ? 0xFF111111 : 0xFFFFFFFF
            }
            label(c, it, r, fg, 0, false, 0, d, 1)
            return
        }
        if style == PLASMA && r.width > r.height * 1.6 {
            // a wide option (a language name): its frame fills with electric arcs instead of an orb
            if !chosen {
                label(c, it, r, idle, 0, false, 0, d, 1)
                return
            }
            let r1 = r.insetBy(dx: 2.5 * d, dy: 2.5 * d)
            let s = cellPath(theme, r1, d)
            frameBody(c, s, r1, color, d, dark, 0.5, 0)
            c.saveGState()
            c.addPath(s)
            c.clip()
            let rnd = JavaRandom(Int64(seed) &* 31 &+ t / 55)
            let cx = r1.midX, cy = r1.midY
            for _ in 0..<6 {
                let ex = r1.minX + CGFloat(rnd.nextFloat()) * r1.width
                let ey = rnd.nextBoolean() ? r1.minY : r1.maxY
                glow(c, line(bolt(cx, cy, ex, ey, r1.height * 0.3, 4, rnd)), color, 0.9 * d, 0.6)
            }
            c.restoreGState()
            label(c, it, r, dark ? 0xFFFFFFFF : ColorMath.mix(color, 0xFF000000, 0.35), color, true, 0, d, 1.05)
            return
        }
        if style == PLASMA {
            let rr = min(r.width, r.height) * (chosen ? 0.48 : 0.36)
            orb(c, dark, r.midX, r.midY, rr, chosen, t, seed, color, d)
            let fg: ARGB = chosen ? (dark ? 0xFFFFFFFF : ColorMath.mix(color, 0xFF000000, 0.4)) : idle
            label(c, it, r, fg, color, chosen, 0, d, chosen ? 1.05 : 0.85)
            return
        }
        if !chosen {
            label(c, it, r, idle, 0, false, 0, d, 1)
            return
        }
        let bump = 1 + 0.12 * (1 - easeOut(CGFloat(tSel) / 140))
        c.saveGState()
        PK.scale(c, bump, bump, r.midX, r.midY)
        let r1 = r.insetBy(dx: 2.5 * d, dy: 2.5 * d)
        let s = cellPath(theme, r1, d)
        if style == HOLOGRAM {
            PK.fill(c, s, a(color, dark ? 60 : 40))
            brackets(c, r1, color, d)
            let fl = 0.85 + 0.15 * CGFloat(sin(Double(t) * 0.07))
            label(c, it, r, a(0x00FFFF, Int(150 * fl)), 0, false, -1.4 * d, d, 1.1)
            label(c, it, r, a(0xFF00FF, Int(150 * fl)), 0, false, 1.4 * d, d, 1.1)
            label(c, it, r, dark ? ColorMath.mix(color, 0xFFFFFFFF, 0.75) : ColorMath.mix(color, 0xFF000000, 0.35),
                  color, true, 0, d, 1.1)
        } else {
            frameBody(c, s, r1, color, d, dark, 0.55, 0)
            let fg = dark ? ColorMath.mix(color, 0xFFFFFFFF, 0.65) : ColorMath.mix(color, 0xFF000000, 0.3)
            label(c, it, r, fg, color, dark, 0, d, 1.1)
        }
        c.restoreGState()
    }

    /// an option's text or icon
    private static func label(_ c: CGContext, _ it: MenuItem, _ r: CGRect, _ fill: ARGB, _ glow: ARGB,
                              _ glowOn: Bool, _ dx: CGFloat, _ d: CGFloat, _ scale: CGFloat) {
        let cx = r.midX + dx, cy = r.midY
        if let icon = it.icon {
            let s = (min(r.width, r.height) * 0.48 * scale).rounded(.towardZero)
            if s <= 0 { return }
            let rect = CGRect(x: (cx - s / 2).rounded(.towardZero), y: (cy - s / 2).rounded(.towardZero),
                              width: s, height: s)
            UIGraphicsPushContext(c)
            icon.withTintColor(UIColor(argb: fill), renderingMode: .alwaysOriginal).draw(in: rect)
            UIGraphicsPopContext()
            return
        }
        if it.label.isEmpty { return }
        var size = r.height * 0.42 * scale
        var font = regularFont(size)
        let stepSize = max(0.5, d)
        while PK.measure(it.label, font) > r.width - 6 * d && size > 8 * d {
            size -= stepSize
            font = regularFont(size)
        }
        PK.drawText(c, it.label, cx, cy + size / 3, font, fill, glow: glow, glowRadius: glowOn ? 5 * d : 0)
    }

    // MARK: - light beam

    /// a cone of light from the finger (tip) up to a target (top centre, half width at the top)
    private static func beamTo(_ c: CGContext, _ bx: CGFloat, _ topY: CGFloat, _ fullHalf: CGFloat, _ tipX: CGFloat,
                               _ tipY: CGFloat, _ t: Int64, _ seed: Int32, _ color: ARGB, _ d: CGFloat, _ dark: Bool) {
        let len = tipY - topY
        if len < 8 * d { return }
        let grow = easeOut(CGFloat(t) / 120)
        let curTop = tipY - len * grow, half = fullHalf * grow
        let cone = CGMutablePath()
        cone.move(to: CGPoint(x: tipX, y: tipY))
        cone.addLine(to: CGPoint(x: bx - half, y: curTop))
        cone.addLine(to: CGPoint(x: bx + half, y: curTop))
        cone.closeSubpath()
        PK.fillLinear(c, cone, 0, tipY, 0, curTop,
                      [a(color, dark ? 205 : 150), a(color, dark ? 110 : 80), a(color, dark ? 40 : 30)], [0, 0.45, 1])
        let core = CGMutablePath()
        core.move(to: CGPoint(x: tipX, y: tipY))
        core.addLine(to: CGPoint(x: bx - half * 0.35, y: curTop))
        core.addLine(to: CGPoint(x: bx + half * 0.35, y: curTop))
        core.closeSubpath()
        PK.fillLinear(c, core, 0, tipY, 0, curTop, [a(0xFFFFFF, dark ? 150 : 110), a(0xFFFFFF, 0)])
        let edge = a(color, dark ? 220 : 170)
        PK.line(c, tipX, tipY, bx - half, curTop, edge, 1.2 * d)
        PK.line(c, tipX, tipY, bx + half, curTop, edge, 1.2 * d)
        // dust floating up in the light
        let r = JavaRandom(Int64(seed))
        let dust = ColorMath.mix(color, 0xFFFFFFFF, 0.6)
        for _ in 0..<16 {
            let ph = (Float(t) * 0.0011 + r.nextFloat()).truncatingRemainder(dividingBy: 1)
            let side = r.nextFloat() * 2 - 1, size = CGFloat(0.7 + r.nextFloat() * 0.9) * d
            let p = CGFloat(ph)
            if p > grow { continue }
            let y = tipY - len * p, x = tipX + (bx - tipX) * p + CGFloat(side) * fullHalf * p * 0.85
            PK.fill(c, PK.circle(x, y, size), a(dust, Int(220 * sin(Double(ph) * Double.pi))))
        }
        // the bright spot under the finger and a thin flare across it
        let fr = 13 * d * (0.85 + 0.15 * CGFloat(sin(Double(t) * 0.02)))
        PK.fillRadial(c, PK.circle(tipX, tipY, fr), tipX, tipY, fr,
                      [a(0xFFFFFF, 230), a(color, 170), a(color, 0)], [0, 0.35, 1])
        PK.fillLinear(c, PK.rectPath(PK.rect(tipX - 24 * d, tipY - 0.6 * d, tipX + 24 * d, tipY + 0.6 * d)),
                      tipX - 24 * d, 0, tipX + 24 * d, 0, [a(color, 0), a(0xFFFFFF, 190), a(color, 0)])
    }

    // MARK: - lightning

    /// Lightning from the finger to a point above it, flickering for a moment and then fading
    /// (t = milliseconds since the strike); a flash where it hits the key.
    private static func strike(_ c: CGContext, _ tipX: CGFloat, _ tipY: CGFloat, _ tx: CGFloat, _ ty: CGFloat,
                               _ spread: CGFloat, _ t: Int64, _ seed: Int32, _ color: ARGB, _ d: CGFloat) {
        let len = tipY - ty
        let step = t / 45
        let power: CGFloat = t < 260 ? (step % 3 == 1 ? 0.55 : 1) : max(0, 1 - CGFloat(t - 260) / 180)
        if power > 0 && len > 6 * d {
            let r = JavaRandom(Int64(seed) &* 7919 &+ step)
            let ex = tx + CGFloat(r.nextFloat() - 0.5) * spread * 0.35
            let pts = bolt(tipX, tipY, ex, ty, len * 0.16 + 3 * d, 5, r)
            let branches = 2 + Int(r.nextInt(2)), n = pts.count / 2
            for _ in 0..<branches {
                let idx = Int((0.2 + r.nextFloat() * 0.5) * Float(n - 1))
                let sx = pts[idx * 2], sy = pts[idx * 2 + 1]
                let sign: CGFloat = r.nextBoolean() ? 1 : -1
                let side = sign * CGFloat(0.25 + r.nextFloat() * 0.45) * len
                let bx = sx + side, by = sy - CGFloat(0.12 + r.nextFloat() * 0.3) * len
                let dist = ((bx - sx) * (bx - sx) + (by - sy) * (by - sy)).squareRoot()
                let bp = bolt(sx, sy, bx, by, dist * 0.2, 4, r)
                glow(c, line(bp), color, 1.1 * d, power * 0.75)
            }
            glow(c, line(pts), color, 2.1 * d, power)
        }
        if t < 200 {
            let fa = 1 - CGFloat(t) / 200, fr = 18 * d
            PK.fillRadial(c, PK.circle(tipX, tipY, fr), tipX, tipY, fr,
                          [a(0xFFFFFF, Int(230 * fa)), a(color, Int(150 * fa)), a(color, 0)], [0, 0.35, 1])
        }
    }

    /// sparks flying off the key for a moment after it is touched
    private static func sparks(_ c: CGContext, _ tipX: CGFloat, _ tipY: CGFloat, _ t: Int64, _ seed: Int32,
                               _ color: ARGB, _ d: CGFloat) {
        if t >= 340 { return }
        let sr = JavaRandom(Int64(seed))
        let al = 1 - CGFloat(t) / 340
        let spark = ColorMath.mix(color, 0xFFFFFFFF, 0.5)
        let tf = CGFloat(t)
        let col = a(spark, Int(255 * al))
        for _ in 0..<11 {
            let ang = -Double.pi / 2 + Double(sr.nextFloat() - 0.5) * Double.pi * 1.7
            let sp = CGFloat(0.07 + sr.nextFloat() * 0.13) * d
            let dist = sp * tf, fall = 0.00012 * tf * tf * d
            let ca = CGFloat(cos(ang)), sa = CGFloat(sin(ang))
            let x0 = tipX + ca * dist, y0 = tipY + sa * dist + fall
            let x1 = x0 - ca * 4.5 * d, y1 = y0 - sa * 4.5 * d
            PK.line(c, x1, y1, x0, y0, col, 1.3 * d, cap: .round)
        }
    }

    /// electricity running along the edge of a frame
    private static func crackle(_ c: CGContext, _ b: CGRect, _ t: Int64, _ seed: Int32, _ color: ARGB, _ d: CGFloat) {
        let r = JavaRandom(Int64(seed) &* 31 &+ t / 70)
        let per = 2 * (b.width + b.height)
        if per <= 0 { return }
        let arcs = 2 + Int(r.nextInt(2))
        for _ in 0..<arcs {
            let start = CGFloat(r.nextFloat()) * per, len = per * CGFloat(0.12 + r.nextFloat() * 0.16)
            let path = CGMutablePath()
            let n = 9
            for i in 0...n {
                let pt = perimeter(b, start + len * CGFloat(i) / CGFloat(n))
                let off: CGFloat = (i == 0 || i == n) ? 0 : CGFloat(r.nextFloat() - 0.3) * 5 * d // mostly outwards
                let p = CGPoint(x: pt.x + pt.nx * off, y: pt.y + pt.ny * off)
                if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
            }
            glow(c, path, color, 1.0 * d, 0.85)
        }
    }

    /// a point on the rectangle's edge (u along the edge) and the outward direction
    private static func perimeter(_ b: CGRect, _ u0: CGFloat) -> (x: CGFloat, y: CGFloat, nx: CGFloat, ny: CGFloat) {
        let w = b.width, h = b.height, per = 2 * (w + h)
        var u = (u0.truncatingRemainder(dividingBy: per) + per).truncatingRemainder(dividingBy: per)
        if u < w { return (b.minX + u, b.minY, 0, -1) }
        u -= w
        if u < h { return (b.maxX, b.minY + u, 1, 0) }
        u -= h
        if u < w { return (b.maxX - u, b.maxY, 0, 1) }
        u -= w
        return (b.minX, b.maxY - u, -1, 0)
    }

    // MARK: - radiance

    /// rays of light turning slowly around a point, a white-hot centre, twinkling glints
    private static func rays(_ c: CGContext, _ cx: CGFloat, _ cy: CGFloat, _ big: CGFloat, _ t: Int64,
                             _ color: ARGB, _ d: CGFloat, _ dark: Bool) {
        if big <= 1 { return }
        let path = CGMutablePath()
        let n = 18
        let rot = Double(t) * 0.05 * Double.pi / 180
        for i in 0..<n {
            let ang = rot + Double(i) * 2 * Double.pi / Double(n)
            let len: CGFloat = big * (i % 2 == 0 ? 1 : 0.6)
            let aw: Double = i % 2 == 0 ? 0.07 : 0.045
            path.move(to: CGPoint(x: cx, y: cy))
            path.addLine(to: CGPoint(x: cx + CGFloat(cos(ang - aw)) * len, y: cy + CGFloat(sin(ang - aw)) * len))
            path.addLine(to: CGPoint(x: cx + CGFloat(cos(ang + aw)) * len, y: cy + CGFloat(sin(ang + aw)) * len))
            path.closeSubpath()
        }
        PK.fillRadial(c, path, cx, cy, big,
                      [a(color, dark ? 230 : 170), a(color, dark ? 120 : 90), a(color, 0)], [0.15, 0.55, 1])
        PK.fillRadial(c, PK.circle(cx, cy, big * 0.6), cx, cy, big * 0.6, [a(0xFFFFFF, dark ? 150 : 110), a(color, 0)])
        for i in 0..<4 {
            let ang = rot * 1.6 + Double(i) * Double.pi / 2 + 0.4
            let gx = cx + CGFloat(cos(ang)) * big * 0.92, gy = cy + CGFloat(sin(ang)) * big * 0.92
            let tw = 0.5 + 0.5 * CGFloat(sin(Double(t) * 0.018 + Double(i) * 1.7))
            PK.fill(c, ProPainter.glintPath(gx, gy, (3 + 3 * tw) * d), a(0xFFFFFF, Int(230 * tw)))
        }
    }

    /// shock rings spreading from the key
    private static func rings(_ c: CGContext, _ tipX: CGFloat, _ tipY: CGFloat, _ t: Int64, _ color: ARGB,
                              _ d: CGFloat) {
        for k in 0..<2 {
            let tk = t - Int64(k) * 120
            if tk <= 0 || tk >= 460 { continue }
            let f = CGFloat(tk) / 460, rad = (5 + 34 * easeOut(f)) * d
            let r1 = PK.rect(tipX - rad, tipY - rad * 0.5, tipX + rad, tipY + rad * 0.5)
            PK.stroke(c, PK.oval(r1), a(color, Int(230 * (1 - f))), (2.6 * (1 - f) + 0.6) * d)
        }
    }

    // MARK: - plasma

    /// a thin flickering arc from the finger to a point above it
    private static func tether(_ c: CGContext, _ tipX: CGFloat, _ tipY: CGFloat, _ tx: CGFloat, _ ty: CGFloat,
                               _ t: Int64, _ seed: Int32, _ color: ARGB, _ d: CGFloat) {
        let gap = tipY - ty
        if gap <= 6 * d { return }
        let r = JavaRandom(Int64(seed) &* 13 &+ t / 50)
        let ex = tx + CGFloat(r.nextFloat() - 0.5) * 6 * d
        let pts = bolt(tipX, tipY, ex, ty, gap * 0.18 + 2 * d, 4, r)
        glow(c, line(pts), color, 1.0 * d, 0.85)
    }

    /// An orb: active = full of electric arcs with a hot core and a halo (the plasma ball),
    /// otherwise a small quiet glass sphere.
    private static func orb(_ c: CGContext, _ dark: Bool, _ cx: CGFloat, _ cy: CGFloat, _ ro: CGFloat,
                            _ active: Bool, _ t: Int64, _ seed: Int32, _ color: ARGB, _ d: CGFloat) {
        if ro <= 0 { return }
        if active {
            let hr = ro * 1.75
            PK.fillRadial(c, PK.circle(cx, cy, hr), cx, cy, hr, [a(color, dark ? 150 : 100), a(color, 0)])
        }
        let inner = dark ? ColorMath.mix(color, 0xFF000000, active ? 0.85 : 0.9) : ColorMath.mix(color, 0xFFFFFFFF, 0.9)
        let outer = dark ? ColorMath.mix(color, 0xFF000000, active ? 0.45 : 0.7)
            : ColorMath.mix(color, 0xFFFFFFFF, active ? 0.55 : 0.75)
        PK.fillRadial(c, PK.circle(cx, cy, ro), cx, cy, ro, [inner, outer])
        if active {
            c.saveGState()
            c.addPath(PK.circle(cx, cy, ro))
            c.clip()
            let r = JavaRandom(Int64(seed) &* 31 &+ t / 55)
            for _ in 0..<6 {
                let ang = r.nextDouble() * Double.pi * 2
                let ex = cx + CGFloat(cos(ang)) * ro * 0.98, ey = cy + CGFloat(sin(ang)) * ro * 0.98
                glow(c, line(bolt(cx, cy, ex, ey, ro * 0.3, 4, r)), color, 1.0 * d, 0.9)
            }
            PK.fillRadial(c, PK.circle(cx, cy, ro * 0.5), cx, cy, ro * 0.5,
                          [a(0xFFFFFF, 220), a(color, 150), a(color, 0)], [0, 0.4, 1])
            c.restoreGState()
        }
        let rimWidth: CGFloat = active ? 2 : 1.2
        PK.stroke(c, PK.circle(cx, cy, ro), active ? color : a(color, dark ? 150 : 170), rimWidth * d,
                  cap: .round, join: .round)
        PK.stroke(c, PK.circle(cx, cy, ro - 1.5 * d), 0x88FFFFFF, 0.8 * d, cap: .round, join: .round)
        let r1 = PK.rect(cx - ro * 0.55, cy - ro * 0.88, cx + ro * 0.55, cy - ro * 0.2)
        PK.fillLinear(c, PK.oval(r1), 0, r1.minY, 0, r1.maxY, [0x66FFFFFF, 0x00FFFFFF])
    }

    // MARK: - hologram

    /// The projector on the key and its light growing up to a target between left and right at
    /// topY, with moving scan lines.
    private static func projector(_ c: CGContext, _ left: CGFloat, _ right: CGFloat, _ topY: CGFloat,
                                  _ tipX: CGFloat, _ tipY: CGFloat, _ erx: CGFloat, _ t: Int64, _ color: ARGB,
                                  _ d: CGFloat, _ dark: Bool) {
        let unfold = easeOut(CGFloat(t) / 160)
        let ex = tipX, ey = tipY + 3 * d, ery = 3.2 * d
        let step = 3.2 * d
        if ey - topY > 6 * d && step > 0 {
            let off = (CGFloat(t) * 0.03 * d).truncatingRemainder(dividingBy: step)
            let curTop = ey - (ey - topY) * unfold
            let cl = ex - erx + (left - (ex - erx)) * unfold
            let cr = ex + erx + (right - (ex + erx)) * unfold
            let cone = CGMutablePath()
            cone.move(to: CGPoint(x: ex - erx, y: ey))
            cone.addLine(to: CGPoint(x: cl, y: curTop))
            cone.addLine(to: CGPoint(x: cr, y: curTop))
            cone.addLine(to: CGPoint(x: ex + erx, y: ey))
            cone.closeSubpath()
            PK.fillLinear(c, cone, 0, ey, 0, curTop, [a(color, dark ? 110 : 70), a(color, dark ? 30 : 20)])
            c.saveGState()
            c.addPath(cone)
            c.clip()
            let col = a(color, dark ? 60 : 45)
            let l = min(ex - erx, cl) - 2 * d, rr = max(ex + erx, cr) + 2 * d
            var y = ey - off
            while y > curTop {
                PK.fillRect(c, PK.rect(l, y, rr, y + 0.9 * d), col)
                y -= step
            }
            c.restoreGState()
            PK.line(c, ex - erx, ey, cl, curTop, a(color, 150), d)
            PK.line(c, ex + erx, ey, cr, curTop, a(color, 150), d)
        }
        let r1 = PK.rect(ex - erx, ey - ery, ex + erx, ey + ery)
        PK.fill(c, PK.oval(r1), a(color, 70))
        glow(c, PK.oval(r1), color, 1.2 * d, 1)
    }

    private static func hologram(_ c: CGContext, _ theme: KeyboardTheme, _ b: CGRect, _ key: CGRect, _ tipX: CGFloat,
                                 _ tipY: CGFloat, _ t: Int64, _ color: ARGB, _ d: CGFloat, _ label: String,
                                 _ alt: Bool) {
        let dark = theme.isDark
        projector(c, b.minX + 4 * d, b.maxX - 4 * d, b.maxY, tipX, tipY, min(key.width * 0.42, 18 * d),
                  t, color, d, dark)
        // the panel opens once the light reaches it
        let open = easeOut(CGFloat(t - 60) / 150)
        if open <= 0 { return }
        c.saveGState()
        PK.scale(c, 1, max(0.04, open), b.midX, b.maxY)
        let s = ProPainter.shapePath(theme.pro, b, min(b.width, b.height) * 0.2, d)
        holoPanel(c, s, b, t, color, d, dark)
        // the letter with colour fringes, flickering, with a small glitch now and then
        let glitch = (t / 260) % 3 == 2 && t % 260 < 70
        let gx: CGFloat = glitch ? 2.5 * d : 0
        let fl = 0.85 + 0.15 * CGFloat(sin(Double(t) * 0.07))
        letter(c, b, label, a(0x00FFFF, Int(160 * fl)), 0, d, false, gx - 1.6 * d)
        letter(c, b, label, a(0xFF00FF, Int(160 * fl)), 0, d, false, gx + 1.6 * d)
        let fill = dark ? ColorMath.mix(color, 0xFFFFFFFF, alt ? 0.85 : 0.7) : ColorMath.mix(color, 0xFF000000, 0.35)
        letter(c, b, label, a(fill, Int(255 * fl)), color, d, true, gx)
        c.restoreGState()
    }

    /// HUD corner brackets around a rectangle
    private static func brackets(_ c: CGContext, _ b: CGRect, _ color: ARGB, _ d: CGFloat) {
        let l = min(b.width, b.height) * 0.3
        let path = CGMutablePath()
        path.move(to: CGPoint(x: b.minX, y: b.minY + l))
        path.addLine(to: CGPoint(x: b.minX, y: b.minY))
        path.addLine(to: CGPoint(x: b.minX + l, y: b.minY))
        path.move(to: CGPoint(x: b.maxX - l, y: b.minY))
        path.addLine(to: CGPoint(x: b.maxX, y: b.minY))
        path.addLine(to: CGPoint(x: b.maxX, y: b.minY + l))
        path.move(to: CGPoint(x: b.maxX, y: b.maxY - l))
        path.addLine(to: CGPoint(x: b.maxX, y: b.maxY))
        path.addLine(to: CGPoint(x: b.maxX - l, y: b.maxY))
        path.move(to: CGPoint(x: b.minX + l, y: b.maxY))
        path.addLine(to: CGPoint(x: b.minX, y: b.maxY))
        path.addLine(to: CGPoint(x: b.minX, y: b.maxY - l))
        glow(c, path, color, 1.6 * d, 1)
    }

    // MARK: - helpers

    /// a jagged lightning path from (x1, y1) to (x2, y2): midpoint displacement
    private static func bolt(_ x1: CGFloat, _ y1: CGFloat, _ x2: CGFloat, _ y2: CGFloat, _ disp0: CGFloat,
                             _ levels: Int, _ r: JavaRandom) -> [CGFloat] {
        let n = 1 << levels
        var pts = [CGFloat](repeating: 0, count: (n + 1) * 2)
        pts[0] = x1
        pts[1] = y1
        pts[n * 2] = x2
        pts[n * 2 + 1] = y2
        let dx = x2 - x1, dy = y2 - y1, len = max(1, (dx * dx + dy * dy).squareRoot())
        let nx = -dy / len, ny = dx / len
        var disp = disp0
        var span = n
        while span > 1 {
            var i = 0
            while i < n {
                let m = i + span / 2
                let mx = (pts[i * 2] + pts[(i + span) * 2]) / 2, my = (pts[i * 2 + 1] + pts[(i + span) * 2 + 1]) / 2
                let o = CGFloat(r.nextFloat() - 0.5) * 2 * disp
                pts[m * 2] = mx + nx * o
                pts[m * 2 + 1] = my + ny * o
                i += span
            }
            disp *= 0.55
            span /= 2
        }
        return pts
    }

    private static func line(_ pts: [CGFloat]) -> CGPath {
        let out = CGMutablePath()
        guard pts.count >= 2 else { return out }
        out.move(to: CGPoint(x: pts[0], y: pts[1]))
        var i = 2
        while i + 1 < pts.count {
            out.addLine(to: CGPoint(x: pts[i], y: pts[i + 1]))
            i += 2
        }
        return out
    }

    /// a glowing stroke: two soft wide strokes, the color, a white core
    private static func glow(_ c: CGContext, _ path: CGPath, _ color: ARGB, _ w: CGFloat, _ alpha: CGFloat) {
        PK.stroke(c, path, a(color, Int(40 * alpha)), w * 4.5, cap: .round, join: .round)
        PK.stroke(c, path, a(color, Int(95 * alpha)), w * 2.2, cap: .round, join: .round)
        PK.stroke(c, path, a(color, Int(255 * alpha)), w, cap: .round, join: .round)
        PK.stroke(c, path, a(0xFFFFFF, Int(230 * alpha)), w * 0.4, cap: .round, join: .round)
    }

    /// a color with the given alpha (0..255)
    public static func a(_ color: ARGB, _ alpha: Int) -> ARGB {
        return ColorMath.setAlpha(color, alpha)
    }

    private static func clamp01(_ v: CGFloat) -> CGFloat {
        return v < 0 ? 0 : v > 1 ? 1 : v
    }

    private static func easeOut(_ x0: CGFloat) -> CGFloat {
        let x = clamp01(x0)
        let u = 1 - x
        return 1 - u * u * u
    }

    private static func easeOutBack(_ x0: CGFloat) -> CGFloat {
        let x = clamp01(x0)
        let c1: CGFloat = 1.70158, c3 = c1 + 1, u = x - 1
        return 1 + c3 * u * u * u + c1 * u * u
    }
}
