import UIKit
import CoreGraphics

/// Kind of a key, for its colors (KKeyboardView: isEnter / isFn / letter).
public enum KeyKind {
    case letter, function, enter
}

/// What the keyboard view calls to draw the keyboard: covers plain AND pro themes.
/// Port of the key/background part of KKeyboardView.onDraw (plain themes) and ProPainter (pro themes).
public enum KeyPainter {

    /// key insets inside the key cell (dp), as in KKeyboardView
    public static let insetXDp: CGFloat = 2.5
    public static let insetYDp: CGFloat = 3.5

    /// the drawn key rectangle inside a key cell (`frame` = the key's full cell)
    public static func keyRect(for frame: CGRect, d: CGFloat) -> CGRect {
        return frame.insetBy(dx: insetXDp * d, dy: insetYDp * d)
    }

    /// KKeyboardView's classification of a key: code 10 = Enter; shift, delete, mode, emoji, ... and
    /// keys without a label (icons) except space are function keys.
    public static func kind(code: Int, hasLabel: Bool) -> KeyKind {
        if code == 10 { return .enter }
        let fnCodes: Set<Int> = [-1, -5, -2, -3, -117, -170, -153, -158, 8204, 46]
        if fnCodes.contains(code) || (!hasLabel && code != 32) { return .function }
        return .letter
    }

    /// whole keyboard background (plain color or pro gradient/artwork).
    /// Not called when a photo background is used.
    public static func drawBackground(_ c: CGContext, theme: KeyboardTheme, size: CGSize, d: CGFloat) {
        if theme.pro != nil {
            ProPainter.background(c, theme, size.width, size.height, d)
        } else {
            c.saveGState()
            c.setFillColor(argb: theme.bg)
            c.fill(CGRect(origin: .zero, size: size))
            c.restoreGState()
        }
    }

    /// One key. `rect` is already inset. `center` = key centre as fractions (0...1) of the keyboard
    /// size (rainbow tint). `photo` = a photo background is shown (no shadows). `keyAlpha` 0...255.
    /// Returns the vertical label offset to apply (pro 3D keys move the label).
    @discardableResult
    public static func drawKey(_ c: CGContext, rect: CGRect, theme t: KeyboardTheme, kind: KeyKind, pressed: Bool,
                               center: CGPoint, photo: Bool, keyAlpha: Int, d: CGFloat) -> CGFloat {
        let r = t.radiusDp * d
        let alpha = max(0, min(255, keyAlpha))
        if let x = t.pro {
            // pro theme: gradients, glow, 3D edge, rainbow (ProPainter)
            let tint: ARGB = x.rainbow ? ProPainter.rainbow(center.x, center.y, t.isDark) : 0
            ProPainter.key(c, rect, r, t, proKind(kind), pressed, tint, d, alpha)
            // Android passes the key's full height (before the insets)
            return ProPainter.labelShift(t, pressed, d, rect.height + 2 * insetYDp * d)
        }
        if !t.borderless || pressed || kind == .enter {
            let fill: ARGB
            switch kind {
            case .enter: fill = pressed ? ColorMath.darker(t.accent) : t.accent
            case .function: fill = pressed ? t.fnPressed : t.fn
            case .letter: fill = pressed ? t.keyPressed : t.key
            }
            c.saveGState()
            if t.shadow != 0 && !photo {
                PK.fill(c, PK.roundRect(rect.offsetBy(dx: 0, dy: 1.2 * d), r), t.shadow)
            }
            let body = PK.roundRect(rect, r)
            PK.fill(c, body, ColorMath.withAlpha(fill, alpha))
            if t.stroke != 0 {
                PK.stroke(c, body, t.stroke, 1 * d)
            }
            c.restoreGState()
        }
        return 0
    }

    /// label / icon color: labels stay plain and readable (theme text); the Enter icon uses onAccent.
    /// (An active shift icon uses `theme.accent`, see `shiftActiveColor`.)
    public static func labelColor(_ theme: KeyboardTheme, kind: KeyKind) -> UIColor {
        return UIColor(argb: labelARGB(theme, kind: kind))
    }

    public static func labelARGB(_ theme: KeyboardTheme, kind: KeyKind) -> ARGB {
        return kind == .enter ? theme.onAccent : theme.text
    }

    /// small hints (long-press letters, number-row icons, space bar language name)
    public static func hintColor(_ theme: KeyboardTheme) -> UIColor {
        return UIColor(argb: theme.hint)
    }

    /// icon of an active shift key
    public static func shiftActiveColor(_ theme: KeyboardTheme) -> UIColor {
        return UIColor(argb: theme.accent)
    }

    /// glow radius of the labels in dp (multiply by d); 0 = none (pro labelGlow). Glow color = label color.
    public static func labelGlowRadius(_ theme: KeyboardTheme) -> CGFloat {
        return theme.pro?.labelGlow == true ? 4 : 0
    }

    /// glow radius of function key texts ("?123", language name ...) in dp; 0 = none
    public static func functionLabelGlowRadius(_ theme: KeyboardTheme) -> CGFloat {
        return theme.pro?.labelGlow == true ? 3 : 0
    }

    /// Draws a text label centred in `rect` (moved down by `shift`), with the theme's label glow.
    public static func drawLabel(_ c: CGContext, text: String, rect: CGRect, theme: KeyboardTheme, kind: KeyKind,
                                 font: UIFont, shift: CGFloat, d: CGFloat, color: ARGB? = nil) {
        let col = color ?? labelARGB(theme, kind: kind)
        let glowR = (kind == .function ? functionLabelGlowRadius(theme) : labelGlowRadius(theme)) * d
        // baseline so that the x-height/cap height is centred
        let baseline = rect.midY + shift + font.capHeight / 2
        PK.drawText(c, text, rect.midX, baseline, font, col, glow: col, glowRadius: glowR)
    }

    static func proKind(_ k: KeyKind) -> Int {
        switch k {
        case .letter: return ProPainter.LETTER
        case .function: return ProPainter.FUNCTION
        case .enter: return ProPainter.ENTER
        }
    }
}
