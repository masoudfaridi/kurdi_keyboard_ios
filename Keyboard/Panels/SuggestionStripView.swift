import UIKit

/// Row above the keys: either suggestions (while typing) or the tools row.
/// Port of SuggestionStripView.java: 3...6 slots, the middle one is the best guess,
/// a button on the side brings back the tools row, long press on a suggestion = forget word.
final class SuggestionStripView: UIView {

    static let minSlots = 3, maxSlots = 6, defaultSlots = 4

    var onPick: ((Int, String) -> Void)?
    var onLongPress: ((Int, String) -> Void)?
    var onShowTools: (() -> Void)?

    private var colors: PanelColors
    private var buttons: [UIButton] = []
    private var dividers: [UIView] = []
    private var words: [String] = []
    private var literalIndex = -1
    private var slotCount = defaultSlots
    private let toolsButton: IconButton
    private var rtl = true

    init(theme: KeyboardTheme) {
        colors = PanelColors(theme: theme)
        toolsButton = IconButton(symbol: "chevron.left", tint: colors.text)
        super.init(frame: .zero)
        backgroundColor = .clear
        toolsButton.onTap = { [weak self] in self?.onShowTools?() }
        addSubview(toolsButton)
        setSlotCount(SuggestionStripView.defaultSlots)
    }

    required init?(coder: NSCoder) { fatalError() }

    func apply(theme: KeyboardTheme) {
        colors = PanelColors(theme: theme)
        toolsButton.tintColor = colors.text
        render()
    }

    func setSlotCount(_ n: Int) {
        let n = max(Self.minSlots, min(Self.maxSlots, n))
        guard n != buttons.count else { return }
        slotCount = n
        buttons.forEach { $0.removeFromSuperview() }
        dividers.forEach { $0.removeFromSuperview() }
        buttons = (0..<n).map { i in
            let b = UIButton(type: .custom)
            b.tag = i
            b.titleLabel?.lineBreakMode = .byTruncatingTail
            b.titleLabel?.adjustsFontSizeToFitWidth = true
            b.titleLabel?.minimumScaleFactor = 0.6
            b.addTarget(self, action: #selector(tap(_:)), for: .touchUpInside)
            let lp = UILongPressGestureRecognizer(target: self, action: #selector(longPress(_:)))
            b.addGestureRecognizer(lp)
            addSubview(b)
            return b
        }
        dividers = (0..<(n - 1)).map { _ in let v = UIView(); addSubview(v); return v }
        render()
        setNeedsLayout()
    }

    /// words[0] is the best one; it is shown in the middle slot, the others around it.
    func show(_ list: [String], literalIndex: Int, rtl: Bool) {
        self.words = list
        self.literalIndex = literalIndex
        self.rtl = rtl
        render()
        setNeedsLayout()
    }

    var isEmpty: Bool { words.isEmpty }

    /// slot order: middle first, then right/left alternately (like Android).
    private func slotOrder() -> [Int] {
        let mid = slotCount / 2
        var order = [mid]
        var step = 1
        while order.count < slotCount {
            if mid - step >= 0 { order.append(mid - step) }
            if order.count < slotCount, mid + step < slotCount { order.append(mid + step) }
            step += 1
        }
        return order
    }

    private var slotWord: [Int: Int] = [:]   // slot index → index in words

    private func render() {
        slotWord.removeAll()
        let order = slotOrder()
        for i in 0..<min(words.count, slotCount) { slotWord[order[i]] = i }
        for (slot, b) in buttons.enumerated() {
            if let wi = slotWord[slot] {
                let best = wi == 0
                let literal = wi == literalIndex
                let title = literal ? "«\(words[wi])»" : words[wi]
                b.setTitle(title, for: .normal)
                b.titleLabel?.font = best ? PanelFont.bold(17) : PanelFont.regular(16)
                b.setTitleColor(best ? colors.text : colors.text.withAlphaComponent(0.85), for: .normal)
                b.isEnabled = true
            } else {
                b.setTitle(nil, for: .normal)
                b.isEnabled = false
            }
        }
        dividers.forEach { $0.backgroundColor = colors.divider }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let h = bounds.height
        let toolW: CGFloat = 40
        toolsButton.frame = CGRect(x: rtl ? bounds.width - toolW : 0, y: 0, width: toolW, height: h)
        toolsButton.transform = rtl ? CGAffineTransform(scaleX: -1, y: 1) : .identity
        let x0: CGFloat = rtl ? 0 : toolW
        let w = (bounds.width - toolW) / CGFloat(max(1, slotCount))
        for (slot, b) in buttons.enumerated() {
            // in RTL the first slot is on the right
            let visual = rtl ? slotCount - 1 - slot : slot
            b.frame = CGRect(x: x0 + CGFloat(visual) * w, y: 0, width: w, height: h).insetBy(dx: 2, dy: 0)
        }
        for (i, d) in dividers.enumerated() {
            d.frame = CGRect(x: x0 + CGFloat(i + 1) * w - 0.5, y: h * 0.25, width: 1, height: h * 0.5)
        }
    }

    @objc private func tap(_ b: UIButton) {
        guard let wi = slotWord[b.tag], wi < words.count else { return }
        onPick?(wi, words[wi])
    }

    @objc private func longPress(_ g: UILongPressGestureRecognizer) {
        guard g.state == .began, let b = g.view as? UIButton, let wi = slotWord[b.tag], wi < words.count else { return }
        onLongPress?(wi, words[wi])
    }
}

/// The tools row (Android layouttools): ready sentences, select all, copy, ←, →, cut, paste, contacts, settings.
final class ToolbarView: UIView {

    enum Tool: Int, CaseIterable {
        case ready, theme, selectAll, copy, cursorBack, cursorForward, cut, paste, clipboard, contacts, settings
        var symbol: String {
            switch self {
            case .ready: return "text.badge.plus"
            case .theme: return "paintpalette"
            case .selectAll: return "selection.pin.in.out"
            case .copy: return "doc.on.doc"
            case .cursorBack: return "arrow.right"        // RTL: "back" moves the cursor right on screen
            case .cursorForward: return "arrow.left"
            case .cut: return "scissors"
            case .paste: return "doc.on.clipboard"
            case .clipboard: return "tray.full"
            case .contacts: return "person.crop.circle"
            case .settings: return "gearshape"
            }
        }
        var code: Int {
            switch self {
            case .ready: return KeyCode.readySentences
            case .theme: return KeyCode.themePicker
            case .selectAll: return KeyCode.selectAll
            case .copy: return KeyCode.copy
            case .cursorBack: return KeyCode.cursorBack
            case .cursorForward: return KeyCode.cursorForward
            case .cut: return KeyCode.cut
            case .paste: return KeyCode.paste
            case .clipboard: return KeyCode.clipboard
            case .contacts: return KeyCode.contacts
            case .settings: return KeyCode.options
            }
        }
    }

    var onTool: ((Tool) -> Void)?
    private var buttons: [Tool: IconButton] = [:]
    private var visible: [Tool] = Tool.allCases

    init(theme: KeyboardTheme) {
        super.init(frame: .zero)
        let c = PanelColors(theme: theme)
        for t in Tool.allCases {
            let sym = UIImage(systemName: t.symbol) != nil ? t.symbol : "square"
            let b = IconButton(symbol: sym, tint: c.text, pointSize: 17) { [weak self] in self?.onTool?(t) }
            if t == .cursorBack || t == .cursorForward || t == .cut || t == .paste || t == .copy || t == .selectAll {
                // repeatable cursor keys feel better with a quick tap; long press repeats
                let lp = UILongPressGestureRecognizer(target: self, action: #selector(repeatPress(_:)))
                lp.minimumPressDuration = 0.35
                b.addGestureRecognizer(lp)
            }
            b.tag = t.rawValue
            buttons[t] = b
            addSubview(b)
        }
    }

    required init?(coder: NSCoder) { fatalError() }

    func apply(theme: KeyboardTheme) {
        let c = PanelColors(theme: theme)
        buttons.values.forEach { $0.tintColor = c.text }
    }

    func configure(hideReady: Bool, hideSettings: Bool) {
        visible = Tool.allCases.filter { !(hideReady && $0 == .ready) && !(hideSettings && $0 == .settings) }
        for (t, b) in buttons { b.isHidden = !visible.contains(t) }
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = bounds.width / CGFloat(max(1, visible.count))
        // RTL order: first tool on the right
        for (i, t) in visible.enumerated() {
            buttons[t]?.frame = CGRect(x: bounds.width - CGFloat(i + 1) * w, y: 0, width: w, height: bounds.height)
        }
    }

    private var repeatTimer: Timer?

    @objc private func repeatPress(_ g: UILongPressGestureRecognizer) {
        guard let t = Tool(rawValue: g.view?.tag ?? -1) else { return }
        switch g.state {
        case .began:
            guard t == .cursorBack || t == .cursorForward else { onTool?(t); return }
            repeatTimer?.invalidate()
            repeatTimer = Timer.scheduledTimer(withTimeInterval: 0.06, repeats: true) { [weak self] _ in self?.onTool?(t) }
        case .ended, .cancelled, .failed:
            repeatTimer?.invalidate(); repeatTimer = nil
        default: break
        }
    }
}
