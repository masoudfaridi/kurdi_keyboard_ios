import UIKit

/// What the key view needs to know from the controller to draw and to route gestures.
protocol KeyboardViewDelegate: AnyObject {
    // state
    var isShifted: Bool { get }
    var isCapsLock: Bool { get }
    var language: String { get }                 // "kr" | "fa" | "en"
    var multiChangeCode: Int { get }             // current function of the -158 key
    var enterSymbol: String { get }              // SF Symbol for the return key
    var doubleTapEnabled: Bool { get }           // draw the second letter of two-letter keys
    // events
    func keyDown(_ key: KeyDef)
    func keyTapped(_ key: KeyDef)
    /// long press on a key: return true when the controller handled it (shift lock, two-letter key ...);
    /// false → the view opens the key's popup (popupCharacters / popupLayout), if any.
    func keyLongPressed(_ key: KeyDef) -> Bool
    func popupChosen(code: Int, label: String?)
    func spaceCursor(forward: Bool)
    func languageChosen(code: Int)
    func swipeAllowed() -> Bool
    func swipeFinished(points: [CGPoint])
}

/// A laid-out key: frame in the view + its definition.
struct PlacedKey {
    let def: KeyDef
    let frame: CGRect
    let index: Int
}

/// Draws a LayoutDef with the theme painters and turns touches into key events.
/// Port of KKeyboardView (drawing, long-press slide popups, space-bar cursor / language strip,
/// swipe trail, key preview).
final class KeyboardView: UIView {

    weak var delegate: KeyboardViewDelegate?
    /// Transparent view above the whole keyboard where previews, popups and the swipe trail are drawn
    /// (they may reach above the top row, over the suggestion strip).
    weak var overlay: OverlayView?

    private(set) var layout: LayoutDef?
    private(set) var keys: [PlacedKey] = []
    private(set) var hasLetters = true
    var theme: KeyboardTheme = ThemeCatalog.forId(nil) { didSet { setNeedsDisplay() } }
    var photo: UIImage? { didSet { setNeedsDisplay() } }
    var keyAlpha: Int = 255
    var fontScale: CGFloat = 1
    var previewEnabled = true
    var popupStyle = "auto"
    var previewGap: CGFloat = 8
    var spaceCursorOn = true
    var spaceLangOn = true
    var spaceStepPt: CGFloat = 14.8
    var spaceHoldSeconds: TimeInterval = 0.45
    var languagesForStrip: [(code: Int, name: String)] = []

    private var pressed: Set<Int> = []

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        isOpaque = false
        contentMode = .redraw
        backgroundColor = .clear
    }

    required init?(coder: NSCoder) { fatalError() }

    // MARK: layout

    func setLayout(_ l: LayoutDef) {
        layout = l
        hasLetters = l.rows.contains { r in r.keys.contains { k in
            let c = k.primaryCode
            return (c >= 0x0620 && c <= 0x06FF && r.height >= 0.9) || (c >= 97 && c <= 122)
        } }
        cancelAllTouches()
        relayoutKeys()
        setNeedsDisplay()
    }

    /// Height for a given base key height (row heights are fractions of it).
    func preferredHeight(baseKeyHeight: CGFloat) -> CGFloat {
        (layout?.totalHeight ?? 4) * baseKeyHeight
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        relayoutKeys()
    }

    private var laidSize: CGSize = .zero

    private func relayoutKeys() {
        guard let l = layout, bounds.width > 0, bounds.height > 0 else { keys = []; return }
        if laidSize == bounds.size && !keys.isEmpty && keys.count == l.rows.reduce(0, { $0 + $1.keys.count }) { return }
        laidSize = bounds.size
        let base = bounds.height / max(0.01, l.totalHeight)
        var out: [PlacedKey] = []
        var y: CGFloat = 0
        for row in l.rows {
            let h = row.height * base
            var x: CGFloat = 0
            for k in row.keys {
                x += k.gapBefore * bounds.width
                let w = k.width * bounds.width
                out.append(PlacedKey(def: k, frame: CGRect(x: x, y: y, width: w, height: h), index: out.count))
                x += w
            }
            y += h
        }
        keys = out
        setNeedsDisplay()
    }

    func key(at p: CGPoint) -> PlacedKey? {
        if let k = keys.first(where: { $0.frame.contains(p) }) { return k }
        // between keys / on the edges: nearest key of the row
        guard bounds.insetBy(dx: -20, dy: -20).contains(p) else { return nil }
        return keys.min { a, b in dist(a.frame, p) < dist(b.frame, p) }
    }

    private func dist(_ r: CGRect, _ p: CGPoint) -> CGFloat {
        let dx = max(r.minX - p.x, 0, p.x - r.maxX), dy = max(r.minY - p.y, 0, p.y - r.maxY)
        return dx * dx + dy * dy
    }

    // MARK: drawing

    static func kind(of k: KeyDef) -> KeyKind {
        let c = k.primaryCode
        if c == KeyCode.enter { return .enter }
        let fnCodes: Set<Int> = [KeyCode.shift, KeyCode.delete, KeyCode.modeChange, KeyCode.cancel, KeyCode.symbolsSwitch,
                                 KeyCode.backToLetters, KeyCode.numbersGotoSymbols, KeyCode.multiChange, KeyCode.zwnj, 46]
        if fnCodes.contains(c) || (k.label == nil && c != KeyCode.space && !(k.icon ?? "").hasPrefix("arab_")) { return .function }
        return .letter
    }

    override func draw(_ rect: CGRect) {
        guard let c = UIGraphicsGetCurrentContext() else { return }
        let t = theme
        let d: CGFloat = 1
        if let img = photo {
            drawAspectFill(img, in: bounds)
        } else {
            KeyPainter.drawBackground(c, theme: t, size: bounds.size, d: d)
        }
        let insetX: CGFloat = 2.5, insetY: CGFloat = 3.5
        for pk in keys {
            let f = pk.frame
            guard f.width >= 8, f.height >= 8 else { continue }
            let kind = Self.kind(of: pk.def)
            var r = f.insetBy(dx: insetX, dy: insetY)
            let center = CGPoint(x: f.midX / max(1, bounds.width), y: f.midY / max(1, bounds.height))
            c.saveGState()
            let shift = KeyPainter.drawKey(c, rect: r, theme: t, kind: kind, pressed: pressed.contains(pk.index),
                                           center: center, photo: photo != nil, keyAlpha: keyAlpha, d: d)
            c.restoreGState()
            r = r.offsetBy(dx: 0, dy: shift)
            drawContent(pk, in: r, kind: kind, ctx: c)
        }
    }

    private func drawAspectFill(_ img: UIImage, in r: CGRect) {
        let s = max(r.width / max(1, img.size.width), r.height / max(1, img.size.height))
        let w = img.size.width * s, h = img.size.height * s
        img.draw(in: CGRect(x: r.midX - w / 2, y: r.midY - h / 2, width: w, height: h))
    }

    private func drawContent(_ pk: PlacedKey, in r: CGRect, kind: KeyKind, ctx: CGContext) {
        let k = pk.def
        let t = theme
        let color = KeyPainter.labelColor(t, kind: kind)
        let hint = UIColor(argb: t.hint)
        let glow = KeyPainter.labelGlowRadius(t)
        let iconSize = min(r.height * 0.46, 26)
        let fnFont = UIFont.systemFont(ofSize: 15 * fontScale, weight: .medium)
        let code = k.primaryCode
        let st = delegate
        let lang = st?.language ?? "kr"

        func text(_ s: String, _ font: UIFont, _ col: UIColor, at p: CGPoint? = nil) {
            // labels never spill out of the key: shrink to its width
            drawText(s, font: font, color: col, center: p ?? CGPoint(x: r.midX, y: r.midY), glow: glow, ctx: ctx,
                     maxWidth: p == nil ? r.width - 6 : .greatestFiniteMagnitude)
        }
        func symbol(_ name: String, _ col: UIColor, size: CGFloat? = nil) {
            drawSymbol(name, color: col, center: CGPoint(x: r.midX, y: r.midY), size: size ?? iconSize, glow: glow)
        }

        switch code {
        case KeyCode.enter:
            symbol(st?.enterSymbol ?? "return", UIColor(argb: t.onAccent)); return
        case KeyCode.shift:
            let on = st?.isShifted ?? false
            let caps = st?.isCapsLock ?? false
            symbol(caps ? "capslock.fill" : on ? "shift.fill" : "shift", on ? UIColor(argb: t.accent) : color); return
        case KeyCode.delete:
            symbol("delete.left", color); return
        case KeyCode.cancel, KeyCode.emoji:
            symbol("face.smiling", color); return
        case KeyCode.space:
            if !hasLetters { text("␣", fnFont, hint); return }
            text(lang == "fa" ? "فارسی" : lang == "kr" ? "کُردی" : "English", fnFont, hint); return
        case KeyCode.backToLetters:
            text(lang == "en" ? "ABC" : lang == "kr" ? "ئ ب پ" : "الف", fnFont, color); return
        case KeyCode.numbersGotoSymbols:
            text("#+=", fnFont, color); return
        case KeyCode.modeChange:
            text(hasLetters ? "?123" : (lang == "en" ? "ABC" : "الف"), fnFont, color); return
        case KeyCode.multiChange:
            let v = st?.multiChangeCode ?? 46
            if let s = Self.toolSymbol(v) { symbol(s, color, size: iconSize * 0.9); return }
            text(Self.string(v > 0 ? v : 46), UIFont.systemFont(ofSize: 20 * fontScale), color)
            hint.setFill()
            UIBezierPath(ovalIn: CGRect(x: r.maxX - 7.6, y: r.minY + 4.4, width: 3.2, height: 3.2)).fill()
            return
        case KeyCode.zwnj:
            var s = "نیم‌فاصله"
            let f = fnFont.withSize(fnFont.pointSize * 0.8)
            if (s as NSString).size(withAttributes: [.font: f]).width > r.width - 6 { s = "␣" }
            text(s, f, color); return
        default: break
        }
        if let s = Self.toolSymbol(code), k.label == nil { symbol(s, color); return }

        if let label = k.label, !label.isEmpty {
            let shifted = st?.isShifted ?? false
            let shown = shifted ? label.uppercased() : label
            if !hasLetters, let pc = k.popupCharacters, let first = pc.first {
                text(String(first), UIFont.systemFont(ofSize: 11), hint, at: CGPoint(x: r.maxX - 9, y: r.minY + 9))
            }
            let isNumberRow = hasLetters && pk.frame.height < (bounds.height / max(1, layout?.totalHeight ?? 4)) * 0.9
            let size: CGFloat = (isNumberRow ? 17 : (shown.count > 2 ? 15 : 22)) * fontScale
            let font = UIFont.systemFont(ofSize: size)
            if isNumberRow {
                text(shown, font, color)
                drawNumberHint(label, in: r, ctx: ctx)
            } else if let alt = k.doubleTapCode, alt > 0, st?.doubleTapEnabled ?? false, hasLetters {
                // two-letter key: main letter + the double-tap letter small in the corner
                text(shown, font, color, at: CGPoint(x: r.midX, y: r.midY + 2))
                text(Self.string(alt), UIFont.systemFont(ofSize: 11 * fontScale), hint, at: CGPoint(x: r.minX + 9, y: r.minY + 10))
            } else {
                text(shown, font, color)
            }
        } else if let icon = k.icon {
            if icon.hasPrefix("arab_"), code > 0 {
                text("ـ" + Self.string(code), UIFont.systemFont(ofSize: 22 * fontScale), color)
            } else if code == 46 {
                text(".", UIFont.systemFont(ofSize: 22 * fontScale), color)
            } else if code > 0 {
                text(Self.string(code), UIFont.systemFont(ofSize: 20 * fontScale), color)
            }
        }
    }

    /// number row shortcuts (long press 7…0) and Arabic marks on ١…٥, like Android drawNumberHint.
    private func drawNumberHint(_ label: String, in r: CGRect, ctx: CGContext) {
        let hint = UIColor(argb: theme.hint)
        let sym: String?
        switch label {
        case "7", "٧": sym = "selection.pin.in.out"
        case "8", "٨": sym = "scissors"
        case "9", "٩": sym = "doc.on.doc"
        case "0", "٠": sym = "doc.on.clipboard"
        default: sym = nil
        }
        if let s = sym {
            let sz = min(r.width, r.height) * 0.26
            drawSymbol(s, color: hint, center: CGPoint(x: r.minX + r.width * 0.8, y: r.minY + r.height * 0.72), size: sz, glow: 0)
            return
        }
        let marks: [String: String] = ["٥": "َ", "٤": "ِ", "٣": "ُ", "٢": "ّ", "١": "ٲ"]
        if let m = marks[label] {
            drawText("ـ" + m, font: .systemFont(ofSize: 11), color: hint,
                     center: CGPoint(x: r.minX + r.width * 0.25, y: r.minY + r.height * 0.55), glow: 0, ctx: ctx)
        }
    }

    static func toolSymbol(_ code: Int) -> String? {
        switch code {
        case KeyCode.copy: return "doc.on.doc"
        case KeyCode.paste: return "doc.on.clipboard"
        case KeyCode.clipboard: return "tray.full"
        case KeyCode.readySentences: return "text.badge.plus"
        case KeyCode.emoji: return "face.smiling"
        case KeyCode.contacts: return "person.crop.circle"
        case KeyCode.cut: return "scissors"
        case KeyCode.selectAll: return "selection.pin.in.out"
        case KeyCode.cursorBack: return "arrow.right"
        case KeyCode.cursorForward: return "arrow.left"
        case KeyCode.options: return "gearshape"
        default: return nil
        }
    }

    /// short text for tool codes inside long-press menus (menus draw text, not icons)
    static func toolLabel(_ code: Int) -> String? {
        switch code {
        case KeyCode.copy: return "کپی"
        case KeyCode.paste: return "چسباندن"
        case KeyCode.clipboard: return "📋"
        case KeyCode.readySentences: return "📝"
        case KeyCode.emoji: return "😀"
        case KeyCode.contacts: return "👤"
        case KeyCode.cut: return "برش"
        case KeyCode.selectAll: return "همه"
        default: return nil
        }
    }

    static func string(_ code: Int) -> String {
        guard code > 0, let u = Unicode.Scalar(code) else { return "" }
        return String(Character(u))
    }

    private func drawText(_ s: String, font: UIFont, color: UIColor, center: CGPoint, glow: CGFloat, ctx: CGContext,
                          maxWidth: CGFloat = .greatestFiniteMagnitude) {
        var font = font
        let natural = (s as NSString).size(withAttributes: [.font: font]).width
        if natural > maxWidth, maxWidth > 4 {
            font = font.withSize(max(8, font.pointSize * maxWidth / natural))
        }
        let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
        let size = (s as NSString).size(withAttributes: attrs)
        ctx.saveGState()
        if glow > 0 { ctx.setShadow(offset: .zero, blur: glow * 2, color: color.cgColor) }
        (s as NSString).draw(at: CGPoint(x: center.x - size.width / 2, y: center.y - size.height / 2), withAttributes: attrs)
        ctx.restoreGState()
    }

    private func drawSymbol(_ name: String, color: UIColor, center: CGPoint, size: CGFloat, glow: CGFloat) {
        let cfg = UIImage.SymbolConfiguration(pointSize: size * 0.8, weight: .regular)
        guard let img = (UIImage(systemName: name, withConfiguration: cfg) ?? UIImage(systemName: "circle", withConfiguration: cfg))?
            .withTintColor(color, renderingMode: .alwaysOriginal) else { return }
        let ctx = UIGraphicsGetCurrentContext()
        ctx?.saveGState()
        if glow > 0 { ctx?.setShadow(offset: .zero, blur: glow * 2, color: color.cgColor) }
        img.draw(at: CGPoint(x: center.x - img.size.width / 2, y: center.y - img.size.height / 2))
        ctx?.restoreGState()
    }

    // MARK: touches

    private enum Mode { case normal, popup, spaceCursor, spaceLang, swipe, done }

    private final class Track {
        var key: PlacedKey
        let start: CGPoint
        var last: CGPoint
        var mode: Mode = .normal
        var longTimer: Timer?
        var repeatTimer: Timer?
        var spaceTimer: Timer?
        var repeated = false
        var spaceLastX: CGFloat = 0
        var points: [CGPoint] = []
        init(key: PlacedKey, start: CGPoint) { self.key = key; self.start = start; self.last = start }
        func stop() { longTimer?.invalidate(); repeatTimer?.invalidate(); spaceTimer?.invalidate() }
    }

    private var tracks: [ObjectIdentifier: Track] = [:]

    // popup (slide menu) state
    private var menuItems: [PressEffect.MenuItem] = []
    private var menuTexts: [String?] = []     // text a pick inserts (nil = use the code)
    private var menuRects: [CGRect] = []     // in this view's coordinates
    private var menuPanel: CGRect = .zero
    private var menuSelected = -1
    private var menuKey: CGRect = .zero
    private var menuStart = Date()

    func cancelAllTouches() {
        tracks.values.forEach { $0.stop() }
        tracks.removeAll()
        pressed.removeAll()
        closeMenu()
        overlay?.clearAll()
        setNeedsDisplay()
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches {
            let p = t.location(in: self)
            // a second finger ends space gestures / swipes of the other finger (fast two-thumb typing)
            for other in tracks.values where other.mode == .spaceCursor || other.mode == .swipe {
                other.mode = .done
                overlay?.setTrail([])
            }
            guard let k = key(at: p) else { continue }
            let tr = Track(key: k, start: p)
            tr.points = [p]
            tracks[ObjectIdentifier(t)] = tr
            press(k, track: tr)
        }
    }

    private func press(_ k: PlacedKey, track tr: Track) {
        pressed.insert(k.index)
        setNeedsDisplay(k.frame.insetBy(dx: -12, dy: -12))
        delegate?.keyDown(k.def)
        showPreview(for: k)
        let code = k.def.primaryCode
        if k.def.repeatable && (code == KeyCode.delete || code < 0) {
            // repeatable keys type on press, then repeat while held
            delegate?.keyTapped(k.def)
            tr.repeated = true
            tr.repeatTimer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: false) { [weak self, weak tr] _ in
                guard let tr = tr else { return }
                tr.repeatTimer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self, weak tr] _ in
                    guard let self = self, let tr = tr, tr.mode == .normal else { return }
                    self.delegate?.keyTapped(tr.key.def)
                }
            }
            return
        }
        if code == KeyCode.space && hasLetters && (spaceCursorOn || spaceLangOn) {
            tr.spaceLastX = tr.start.x
            if spaceLangOn && languagesForStrip.count > 1 {
                tr.spaceTimer = Timer.scheduledTimer(withTimeInterval: spaceHoldSeconds, repeats: false) { [weak self, weak tr] _ in
                    guard let self = self, let tr = tr, tr.mode == .normal else { return }
                    self.openLanguageStrip(tr)
                }
            }
            return
        }
        tr.longTimer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: false) { [weak self, weak tr] _ in
            guard let self = self, let tr = tr, tr.mode == .normal else { return }
            self.longPress(tr)
        }
    }

    private func release(_ k: PlacedKey) {
        pressed.remove(k.index)
        setNeedsDisplay(k.frame.insetBy(dx: -12, dy: -12))
    }

    private func longPress(_ tr: Track) {
        let k = tr.key
        // symbols / number pad: the key's popup first (Android onLongPress)
        if !hasLetters, (k.def.popupCharacters?.isEmpty == false || k.def.popupLayout != nil), openMenu(for: k) {
            tr.mode = .popup
            return
        }
        if delegate?.keyLongPressed(k.def) == true {
            // the controller may have shown the key's second letter in the bubble: it stays until lift
            tr.mode = .done
            release(k)
            return
        }
        if openMenu(for: k) { tr.mode = .popup }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches {
            guard let tr = tracks[ObjectIdentifier(t)] else { continue }
            let p = t.location(in: self)
            tr.last = p
            switch tr.mode {
            case .popup:
                let sel = menuIndex(at: p)
                if sel != menuSelected { menuSelected = sel; Feedback.shared?.tick(); updateMenuOverlay() }
            case .spaceLang:
                if let i = menuRects.firstIndex(where: { p.y >= $0.minY && p.y < $0.maxY }), i != menuSelected {
                    menuSelected = i; Feedback.shared?.tick(); updateMenuOverlay()
                }
            case .spaceCursor:
                stepCursor(tr, x: p.x)
            case .swipe:
                if let lp = tr.points.last, hypot(lp.x - p.x, lp.y - p.y) >= 3 { tr.points.append(p) }
                overlay?.setTrail(tr.points.map { convert($0, to: overlay) })
            case .done:
                break
            case .normal:
                tr.points.append(p)
                let dx = p.x - tr.start.x, dy = p.y - tr.start.y
                let code = tr.key.def.primaryCode
                if code == KeyCode.space && hasLetters {
                    if spaceCursorOn && abs(dx) > 12 {
                        tr.stop()
                        tr.mode = .spaceCursor
                        tr.spaceLastX = tr.start.x
                        release(tr.key)
                        hidePreview()
                        stepCursor(tr, x: p.x)
                    }
                    continue
                }
                if code > 0, code != KeyCode.space, tracks.count == 1, hasLetters,
                   hypot(dx, dy) > max(18, tr.key.frame.width * 0.55), delegate?.swipeAllowed() == true {
                    tr.stop()
                    tr.mode = .swipe
                    release(tr.key)
                    hidePreview()
                    overlay?.setTrail(tr.points.map { convert($0, to: overlay) })
                    continue
                }
                // finger slid to another key: that key is the pressed one (like Android)
                if !tr.key.frame.insetBy(dx: -4, dy: -4).contains(p), let nk = key(at: p), nk.index != tr.key.index,
                   !tr.repeated {
                    tr.stop()
                    release(tr.key)
                    tr.key = nk
                    pressed.insert(nk.index)
                    setNeedsDisplay(nk.frame.insetBy(dx: -12, dy: -12))
                    showPreview(for: nk)
                    tr.longTimer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: false) { [weak self, weak tr] _ in
                        guard let self = self, let tr = tr, tr.mode == .normal else { return }
                        self.longPress(tr)
                    }
                }
            }
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches {
            guard let tr = tracks.removeValue(forKey: ObjectIdentifier(t)) else { continue }
            tr.stop()
            release(tr.key)
            switch tr.mode {
            case .normal:
                if !tr.repeated { delegate?.keyTapped(tr.key.def) }
                hidePreviewSoon()
            case .popup:
                let sel = menuSelected
                let item = sel >= 0 && sel < menuItems.count ? menuItems[sel] : nil
                let text = sel >= 0 && sel < menuTexts.count ? menuTexts[sel] : nil
                closeMenu()
                // nothing is chosen until the finger moved (Android: lift without moving = nothing)
                if let it = item, moved(tr) { delegate?.popupChosen(code: it.code, label: text) }
                hidePreview()
            case .spaceLang:
                let sel = menuSelected
                let code = sel >= 0 && sel < menuItems.count ? menuItems[sel].code : nil
                closeMenu()
                if let c = code { delegate?.languageChosen(code: c) }
            case .swipe:
                overlay?.setTrail([])
                if tr.points.count >= 3 { delegate?.swipeFinished(points: tr.points) }
            case .spaceCursor, .done:
                hidePreview()
            }
        }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        for t in touches {
            guard let tr = tracks.removeValue(forKey: ObjectIdentifier(t)) else { continue }
            tr.stop()
            release(tr.key)
            if tr.mode == .popup || tr.mode == .spaceLang { closeMenu() }
            if tr.mode == .swipe { overlay?.setTrail([]) }
        }
        hidePreview()
    }

    private func moved(_ tr: Track) -> Bool { hypot(tr.last.x - tr.start.x, tr.last.y - tr.start.y) > 6 }

    private func stepCursor(_ tr: Track, x: CGFloat) {
        let rtl = (delegate?.language ?? "kr") != "en"
        while abs(x - tr.spaceLastX) >= spaceStepPt {
            let right = x > tr.spaceLastX
            tr.spaceLastX += right ? spaceStepPt : -spaceStepPt
            delegate?.spaceCursor(forward: right != rtl)
        }
    }

    // MARK: popup menu (long press)

    private func menuItemsFor(_ k: PlacedKey) -> [[(PressEffect.MenuItem, String?)]] {
        if let pc = k.def.popupCharacters, !pc.isEmpty {
            let items = pc.unicodeScalars.map { (PressEffect.MenuItem(label: String($0), code: Int($0.value)), Optional(String($0))) }
            return stride(from: 0, to: items.count, by: 8).map { Array(items[$0..<min(items.count, $0 + 8)]) }
        }
        guard let id = k.def.popupLayout, let l = LayoutStore.layout(id) else { return [] }
        var rows: [[(PressEffect.MenuItem, String?)]] = []
        for r in l.rows {
            let items: [(PressEffect.MenuItem, String?)] = r.keys.compactMap { pk in
                let code = pk.primaryCode
                var label = pk.label
                if label == nil, let icon = pk.icon {
                    if icon.hasPrefix("arab_"), code > 0 { label = "ـ" + Self.string(code) }
                    else if let s = Self.toolLabel(code) { label = s }
                    else if code == KeyCode.zwnj { label = "نیم‌فاصله" }
                    else if code == 46 { label = "." }
                }
                if label == nil, code > 0 { label = Self.string(code) }
                guard let l = label, !l.isEmpty else { return nil }
                return (PressEffect.MenuItem(label: l, code: code), pk.outputText ?? pk.label)
            }
            for i in stride(from: 0, to: items.count, by: 8) { rows.append(Array(items[i..<min(items.count, i + 8)])) }
        }
        return rows
    }

    private func openMenu(for k: PlacedKey) -> Bool {
        let rows = menuItemsFor(k).filter { !$0.isEmpty }
        guard !rows.isEmpty, let ov = overlay else { return false }
        let maxCols = rows.map { $0.count }.max() ?? 1
        let cellW = min(max(k.frame.width * 0.95, 40), (bounds.width - 16) / CGFloat(maxCols))
        let cellH = max(k.frame.height * 0.9, 44)
        let pad: CGFloat = 6
        let popW = cellW * CGFloat(maxCols) + 2 * pad
        let popH = cellH * CGFloat(rows.count) + 2 * pad
        var x = k.frame.midX - popW / 2
        x = max(0, min(bounds.width - popW, x))
        var y = k.frame.minY - popH - previewGap
        let topLimit = convert(ov.bounds, from: ov).minY      // may go over the suggestion strip, not above the overlay
        y = max(y, topLimit)
        var items: [PressEffect.MenuItem] = []
        var texts: [String?] = []
        var rects: [CGRect] = []
        for (ri, row) in rows.enumerated() {
            let start = x + pad + (popW - 2 * pad - cellW * CGFloat(row.count)) / 2
            for (ci, it) in row.enumerated() {
                items.append(it.0)
                texts.append(it.1)
                rects.append(CGRect(x: start + CGFloat(ci) * cellW, y: y + pad + CGFloat(ri) * cellH, width: cellW, height: cellH))
            }
        }
        menuItems = items
        menuTexts = texts
        menuRects = rects
        menuPanel = CGRect(x: x, y: y, width: popW, height: popH)
        menuKey = k.frame
        menuSelected = -1
        menuStart = Date()
        hidePreview()
        updateMenuOverlay()
        return true
    }

    private func openLanguageStrip(_ tr: Track) {
        guard let ov = overlay, !languagesForStrip.isEmpty else { return }
        let k = tr.key
        let cellW = max(k.frame.width * 0.6, 150), cellH: CGFloat = 50, pad: CGFloat = 6
        let popW = cellW + 2 * pad, popH = cellH * CGFloat(languagesForStrip.count) + 2 * pad
        var x = k.frame.midX - popW / 2
        x = max(0, min(bounds.width - popW, x))
        let topLimit = convert(ov.bounds, from: ov).minY
        let y = max(topLimit, k.frame.minY - popH - 8)
        menuTexts = []
        menuItems = languagesForStrip.map { PressEffect.MenuItem(label: $0.name, code: $0.code) }
        menuRects = languagesForStrip.indices.map { CGRect(x: x + pad, y: y + pad + CGFloat($0) * cellH, width: cellW, height: cellH) }
        menuPanel = CGRect(x: x, y: y, width: popW, height: popH)
        menuKey = k.frame
        let cur = delegate?.language ?? "kr"
        menuSelected = languagesForStrip.firstIndex { ($0.code == KeyCode.langFa && cur == "fa") || ($0.code == KeyCode.langKr && cur == "kr")
            || ($0.code == KeyCode.langEn && cur == "en") } ?? 0
        menuStart = Date()
        tr.mode = .spaceLang
        release(k)
        hidePreview()
        Feedback.shared?.tick()
        updateMenuOverlay()
    }

    private func menuIndex(at p: CGPoint) -> Int {
        guard !menuRects.isEmpty else { return -1 }
        // row by height (clamped: the finger is usually below the popup), nearest cell in the row
        let rowTops = Array(Set(menuRects.map { $0.minY })).sorted()
        let h = menuRects[0].height
        let r = max(0, min(rowTops.count - 1, Int(floor((p.y - rowTops[0]) / h))))
        let rowY = rowTops[r]
        var best = -1
        var bestD = CGFloat.greatestFiniteMagnitude
        for (i, rc) in menuRects.enumerated() where rc.minY == rowY {
            let dd = abs(rc.midX - p.x)
            if dd < bestD { bestD = dd; best = i }
        }
        return best
    }

    private func updateMenuOverlay() {
        guard let ov = overlay else { return }
        ov.menu = OverlayView.Menu(style: PressEffect.resolve(popupStyle, theme: theme), theme: theme,
                                   panel: convert(menuPanel, to: ov), items: menuItems,
                                   rects: menuRects.map { convert($0, to: ov) }, selected: menuSelected,
                                   key: convert(menuKey, to: ov), start: menuStart)
    }

    private func closeMenu() {
        menuItems = []
        menuRects = []
        menuSelected = -1
        overlay?.menu = nil
    }

    // MARK: key preview bubble

    private func previewText(_ k: PlacedKey) -> String? {
        let code = k.def.primaryCode
        guard code > 0, code != KeyCode.space, code != KeyCode.enter, code != KeyCode.zwnj,
              let l = k.def.label, !l.isEmpty, l.count <= 3 else { return nil }
        return (delegate?.isShifted ?? false) ? l.uppercased() : l
    }

    private func showPreview(for k: PlacedKey, text forced: String? = nil) {
        guard let ov = overlay else { return }
        guard let text = forced ?? (previewEnabled ? previewText(k) : nil) else { ov.bubble = nil; return }
        let keyR = convert(k.frame, to: ov)
        let w = max(keyR.width * 1.25, 44), h = max(keyR.height * 1.25, 52)
        var x = keyR.midX - w / 2
        x = max(0, min(ov.bounds.width - w, x))
        let y = max(0, keyR.minY - h - previewGap + 6)
        ov.bubble = OverlayView.Bubble(style: PressEffect.resolve(popupStyle, theme: theme), theme: theme,
                                       rect: CGRect(x: x, y: y, width: w, height: h), key: keyR, text: text, start: Date())
    }

    /// held two-letter key: show its second letter (Android showAltPreview), even when previews are off.
    func showAltPreview(for def: KeyDef, text: String) {
        guard let k = keys.first(where: { $0.def.primaryCode == def.primaryCode && $0.def.label == def.label }) else { return }
        showPreview(for: k, text: text)
    }

    private var hideWork: DispatchWorkItem?

    private func hidePreviewSoon() {
        hideWork?.cancel()
        let w = DispatchWorkItem { [weak self] in
            guard let self = self, self.tracks.isEmpty else { return }
            self.overlay?.bubble = nil
        }
        hideWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.06, execute: w)
    }

    private func hidePreview() { hideWork?.cancel(); overlay?.bubble = nil }
}

/// Transparent, touch-through view over the whole input view for previews, popups and the swipe trail.
final class OverlayView: UIView {

    struct Bubble { let style: String; let theme: KeyboardTheme; let rect: CGRect; let key: CGRect; let text: String; let start: Date }
    struct Menu {
        let style: String; let theme: KeyboardTheme; let panel: CGRect; let items: [PressEffect.MenuItem]
        let rects: [CGRect]; let selected: Int; let key: CGRect; let start: Date
    }

    var bubble: Bubble? { didSet { changed() } }
    var menu: Menu? { didSet { changed() } }
    var trailColor: UIColor = .systemBlue
    private var trail: [CGPoint] = []
    private var link: CADisplayLink?

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        isOpaque = false
        backgroundColor = .clear
    }

    required init?(coder: NSCoder) { fatalError() }

    func setTrail(_ pts: [CGPoint]) { trail = pts; setNeedsDisplay() }

    func clearAll() { bubble = nil; menu = nil; trail = [] ; setNeedsDisplay() }

    private func changed() {
        setNeedsDisplay()
        let animated = (bubble.map { PressEffect.isAnimated($0.style) } ?? false) || (menu.map { PressEffect.isAnimated($0.style) } ?? false)
        if animated && link == nil {
            let l = CADisplayLink(target: self, selector: #selector(frameTick))
            l.add(to: .main, forMode: .common)
            link = l
        } else if !animated {
            link?.invalidate(); link = nil
        }
    }

    @objc private func frameTick() { setNeedsDisplay() }

    override func removeFromSuperview() { link?.invalidate(); link = nil; super.removeFromSuperview() }

    override func draw(_ rect: CGRect) {
        guard let c = UIGraphicsGetCurrentContext() else { return }
        if trail.count > 1 {
            c.saveGState()
            let path = UIBezierPath()
            path.move(to: trail[0])
            for p in trail.dropFirst() { path.addLine(to: p) }
            c.setShadow(offset: .zero, blur: 6, color: trailColor.cgColor)
            trailColor.withAlphaComponent(0.85).setStroke()
            path.lineWidth = 6
            path.lineCapStyle = .round
            path.lineJoinStyle = .round
            path.stroke()
            c.restoreGState()
        }
        if let m = menu {
            c.saveGState()
            PressEffect.drawMenu(c, style: m.style, theme: m.theme, panel: m.panel, items: m.items, itemRects: m.rects,
                                 selected: m.selected, key: m.key, time: Date().timeIntervalSince(m.start), d: 1)
            c.restoreGState()
        } else if let b = bubble {
            c.saveGState()
            PressEffect.drawBubble(c, style: b.style, theme: b.theme, bubble: b.rect, key: b.key, text: b.text,
                                   time: Date().timeIntervalSince(b.start), d: 1)
            c.restoreGState()
        }
    }
}
