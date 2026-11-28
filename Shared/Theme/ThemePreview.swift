import UIKit
import CoreGraphics

/// Small picture of a keyboard in a theme, for the theme picker: three rows of letter keys and a
/// space row, drawn with `KeyPainter` (the same code as the keyboard).
public enum ThemePreview {

    private struct K {
        let label: String
        let kind: KeyKind
        let units: CGFloat
    }

    private static let rows: [[K]] = {
        func letters(_ s: String) -> [K] {
            return s.split(separator: " ").map { K(label: String($0), kind: .letter, units: 1) }
        }
        let r1 = letters("ض ص ث ق ف غ ع ه خ ح")
        let r2 = letters("ش س ی ب ل ا ت ن م ک")
        let r3 = [K(label: "⇧", kind: .function, units: 1.5)] + letters("ظ ط ز ر ذ د پ")
            + [K(label: "⌫", kind: .function, units: 1.5)]
        let r4 = [K(label: "123", kind: .function, units: 1.5), K(label: "☺", kind: .function, units: 1),
                  K(label: "", kind: .letter, units: 5), K(label: ".", kind: .function, units: 1),
                  K(label: "↵", kind: .enter, units: 1.5)]
        return [r1, r2, r3, r4]
    }()

    /// small picture of a keyboard (3 rows of keys + space row) in this theme, for the theme picker
    public static func image(theme: KeyboardTheme, size: CGSize, scale: CGFloat) -> UIImage {
        let w = max(1, size.width), h = max(1, size.height)
        let format = UIGraphicsImageRendererFormat()
        format.scale = max(1, scale)
        format.opaque = false
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: w, height: h), format: format)
        return renderer.image { ctx in
            draw(ctx.cgContext, theme: theme, size: CGSize(width: w, height: h))
        }
    }

    /// Draws the preview into a context (origin top-left). `pressedIndex` optionally shows one
    /// letter key of the first row pressed.
    public static func draw(_ c: CGContext, theme t: KeyboardTheme, size: CGSize, pressedIndex: Int = -1) {
        let w = size.width, h = size.height
        guard w > 0, h > 0 else { return }
        // a preview is much smaller than the keyboard: scale the dp sizes (insets, radius, glow) down
        let d = max(0.35, min(1, w / 360))
        c.saveGState()
        defer { c.restoreGState() }
        c.clip(to: CGRect(x: 0, y: 0, width: w, height: h))
        if t.pro != nil {
            ProPainter.paintBackground(c, t, w, h, d)
        } else {
            c.setFillColor(argb: t.bg)
            c.fill(CGRect(x: 0, y: 0, width: w, height: h))
        }
        let pad = 2 * d
        let rowH = (h - 2 * pad) / CGFloat(rows.count)
        let unitW = (w - 2 * pad) / 10
        for (ri, row) in rows.enumerated() {
            let total = row.reduce(CGFloat(0)) { $0 + $1.units }
            var x = pad + (10 - total) * unitW / 2
            let y = pad + CGFloat(ri) * rowH
            for (ki, k) in row.enumerated() {
                let cell = CGRect(x: x, y: y, width: k.units * unitW, height: rowH)
                x += cell.width
                let rect = KeyPainter.keyRect(for: cell, d: d)
                guard rect.width > 1, rect.height > 1 else { continue }
                let center = CGPoint(x: cell.midX / w, y: cell.midY / h)
                let pressed = ri == 0 && ki == pressedIndex
                let shift = KeyPainter.drawKey(c, rect: rect, theme: t, kind: k.kind, pressed: pressed,
                                               center: center, photo: false, keyAlpha: 255, d: d)
                if k.label.isEmpty { continue }
                let fontSize = max(4, rect.height * (k.kind == .letter ? 0.5 : 0.42))
                let font = k.kind == .letter ? UIFont.systemFont(ofSize: fontSize)
                    : UIFont.systemFont(ofSize: fontSize, weight: .medium)
                KeyPainter.drawLabel(c, text: k.label, rect: rect, theme: t, kind: k.kind, font: font,
                                     shift: shift, d: d)
            }
        }
    }
}
