import UIKit

/// Small helpers shared by the keyboard's panels (toolbar, strip, emoji, lists).
/// Colors come from the active KeyboardTheme so every panel follows the theme.
struct PanelColors {
    let bg: UIColor
    let surface: UIColor      // cells / buttons
    let text: UIColor
    let hint: UIColor
    let accent: UIColor
    let onAccent: UIColor
    let divider: UIColor

    init(theme: KeyboardTheme) {
        bg = UIColor(argb: theme.bg)
        surface = UIColor(argb: theme.key)
        text = UIColor(argb: theme.text)
        hint = UIColor(argb: theme.hint)
        accent = UIColor(argb: theme.accent)
        onAccent = UIColor(argb: theme.onAccent)
        divider = UIColor(argb: theme.hint).withAlphaComponent(0.25)
    }
}

enum PanelFont {
    /// Persian/Kurdish text reads better a bit larger than Latin.
    static func regular(_ size: CGFloat) -> UIFont { UIFont.systemFont(ofSize: size) }
    static func bold(_ size: CGFloat) -> UIFont { UIFont.systemFont(ofSize: size, weight: .semibold) }
}

/// Icon button with an SF Symbol, tinted with the theme text color.
final class IconButton: UIButton {
    var onTap: (() -> Void)?

    convenience init(symbol: String, tint: UIColor, pointSize: CGFloat = 18, onTap: (() -> Void)? = nil) {
        self.init(type: .system)
        let cfg = UIImage.SymbolConfiguration(pointSize: pointSize, weight: .regular)
        setImage(UIImage(systemName: symbol, withConfiguration: cfg), for: .normal)
        tintColor = tint
        self.onTap = onTap
        addTarget(self, action: #selector(tapped), for: .touchUpInside)
        accessibilityLabel = symbol
    }

    @objc private func tapped() { onTap?() }
}

/// Panel header: title + close button (used by clipboard, ready sentences, contacts).
final class PanelHeader: UIView {
    let titleLabel = UILabel()
    private(set) var closeButton: IconButton!
    private var extraButtons: [UIView] = []

    init(title: String, colors: PanelColors, onClose: @escaping () -> Void) {
        super.init(frame: .zero)
        titleLabel.text = title
        titleLabel.font = PanelFont.bold(15)
        titleLabel.textColor = colors.text
        titleLabel.textAlignment = .center
        addSubview(titleLabel)
        closeButton = IconButton(symbol: "xmark", tint: colors.text, onTap: onClose)
        addSubview(closeButton)
        let line = UIView()
        line.backgroundColor = colors.divider
        line.tag = 99
        addSubview(line)
    }

    required init?(coder: NSCoder) { fatalError() }

    func addButton(_ b: UIView) { extraButtons.append(b); addSubview(b) }

    override func layoutSubviews() {
        super.layoutSubviews()
        let h = bounds.height
        closeButton.frame = CGRect(x: bounds.width - h - 4, y: 0, width: h, height: h)
        var x: CGFloat = 4
        for b in extraButtons { b.frame = CGRect(x: x, y: 0, width: h, height: h); x += h }
        titleLabel.frame = bounds.insetBy(dx: h + 8, dy: 0)
        viewWithTag(99)?.frame = CGRect(x: 0, y: h - 0.5, width: bounds.width, height: 0.5)
    }
}
