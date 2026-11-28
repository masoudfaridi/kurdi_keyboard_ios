import UIKit

/// Emoji panel (port of EmojiPanel.java): tabs (recents + 9 groups), grid, bottom row with
/// ABC / space / backspace. Colors follow the keyboard theme. Recents kept in the extension's
/// own defaults, which work without Full Access.
final class EmojiPanel: UIView, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {

    var onEmoji: ((String) -> Void)?
    var onBackspace: (() -> Void)?
    var onSpace: (() -> Void)?
    var onClose: (() -> Void)?

    private static let tabs = ["🕘", "😀", "👋", "🐻", "🍔", "⚽", "🚗", "💡", "❤️", "🏳️"]
    private static let maxRecents = 40
    private static let recentsKey = "emoji_recents_v2"

    private let groups: [[String]] = EmojiData.groups.map { $0.split(separator: " ").map(String.init) }
    private var tab = 1
    private var shown: [String] = []
    private let colors: PanelColors

    private let tabBar = UIStackView()
    private var tabButtons: [UIButton] = []
    private let grid: UICollectionView
    private let bottom = UIView()
    private let abcButton = UIButton(type: .system)
    private let spaceButton = UIButton(type: .system)
    private let backButton: IconButton
    private var backTimer: Timer?

    init(theme: KeyboardTheme) {
        colors = PanelColors(theme: theme)
        let layout = UICollectionViewFlowLayout()
        layout.scrollDirection = .horizontal
        layout.minimumInteritemSpacing = 0
        layout.minimumLineSpacing = 0
        grid = UICollectionView(frame: .zero, collectionViewLayout: layout)
        backButton = IconButton(symbol: "delete.left", tint: colors.text, pointSize: 20)
        super.init(frame: .zero)
        backgroundColor = colors.bg
        semanticContentAttribute = .forceLeftToRight

        tabBar.axis = .horizontal
        tabBar.distribution = .fillEqually
        for (i, t) in Self.tabs.enumerated() {
            let b = UIButton(type: .custom)
            b.setTitle(t, for: .normal)
            b.titleLabel?.font = .systemFont(ofSize: 20)
            b.tag = i
            b.layer.cornerRadius = 8
            b.addTarget(self, action: #selector(tabTapped(_:)), for: .touchUpInside)
            tabButtons.append(b)
            tabBar.addArrangedSubview(b)
        }
        addSubview(tabBar)

        grid.backgroundColor = .clear
        grid.dataSource = self
        grid.delegate = self
        grid.showsHorizontalScrollIndicator = false
        grid.register(EmojiCell.self, forCellWithReuseIdentifier: "e")
        addSubview(grid)

        addSubview(bottom)
        for b in [abcButton, spaceButton] {
            b.backgroundColor = colors.surface
            b.layer.cornerRadius = 6
            b.setTitleColor(colors.text, for: .normal)
            b.titleLabel?.font = PanelFont.bold(15)
            bottom.addSubview(b)
        }
        abcButton.setTitle("ABC", for: .normal)
        abcButton.addTarget(self, action: #selector(closeTapped), for: .touchUpInside)
        spaceButton.setTitle("فاصله", for: .normal)
        spaceButton.addTarget(self, action: #selector(spaceTapped), for: .touchUpInside)
        backButton.backgroundColor = colors.surface
        backButton.layer.cornerRadius = 6
        backButton.addTarget(self, action: #selector(backDown), for: .touchDown)
        backButton.addTarget(self, action: #selector(backUp), for: [.touchUpInside, .touchUpOutside, .touchCancel])
        bottom.addSubview(backButton)

        tab = recents().isEmpty ? 1 : 0
        select(tab)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = bounds.width, h = bounds.height
        let tabH: CGFloat = 38, bottomH: CGFloat = 44
        tabBar.frame = CGRect(x: 4, y: 2, width: w - 8, height: tabH)
        grid.frame = CGRect(x: 0, y: tabH + 4, width: w, height: max(0, h - tabH - bottomH - 8))
        bottom.frame = CGRect(x: 0, y: h - bottomH, width: w, height: bottomH)
        let pad: CGFloat = 4
        let small = w * 0.18
        abcButton.frame = CGRect(x: pad, y: pad, width: small, height: bottomH - 2 * pad)
        backButton.frame = CGRect(x: w - small - pad, y: pad, width: small, height: bottomH - 2 * pad)
        spaceButton.frame = CGRect(x: small + 2 * pad, y: pad, width: w - 2 * small - 4 * pad, height: bottomH - 2 * pad)
        grid.collectionViewLayout.invalidateLayout()
    }

    // MARK: data

    private func recents() -> [String] {
        (UserDefaults.standard.string(forKey: Self.recentsKey) ?? "").split(separator: " ").map(String.init)
    }

    private func addRecent(_ e: String) {
        var r = recents().filter { $0 != e }
        r.insert(e, at: 0)
        UserDefaults.standard.set(r.prefix(Self.maxRecents).joined(separator: " "), forKey: Self.recentsKey)
    }

    private func select(_ i: Int) {
        tab = i
        shown = i == 0 ? recents() : groups[min(i - 1, groups.count - 1)]
        for b in tabButtons { b.backgroundColor = b.tag == i ? colors.surface : .clear }
        grid.reloadData()
        grid.setContentOffset(.zero, animated: false)
    }

    // MARK: collection

    func collectionView(_ cv: UICollectionView, numberOfItemsInSection section: Int) -> Int { shown.count }

    func collectionView(_ cv: UICollectionView, cellForItemAt ip: IndexPath) -> UICollectionViewCell {
        let c = cv.dequeueReusableCell(withReuseIdentifier: "e", for: ip) as! EmojiCell
        c.label.text = shown[ip.item]
        return c
    }

    func collectionView(_ cv: UICollectionView, layout: UICollectionViewLayout, sizeForItemAt ip: IndexPath) -> CGSize {
        let rows: CGFloat = 4
        let side = floor(cv.bounds.height / rows)
        return CGSize(width: max(36, side), height: side)
    }

    func collectionView(_ cv: UICollectionView, didSelectItemAt ip: IndexPath) {
        let e = shown[ip.item]
        onEmoji?(e)
        addRecent(e)
    }

    // MARK: actions

    @objc private func tabTapped(_ b: UIButton) { select(b.tag) }
    @objc private func closeTapped() { onClose?() }
    @objc private func spaceTapped() { onSpace?() }

    @objc private func backDown() {
        onBackspace?()
        backTimer?.invalidate()
        backTimer = Timer.scheduledTimer(withTimeInterval: 0.4, repeats: false) { [weak self] _ in
            self?.backTimer = Timer.scheduledTimer(withTimeInterval: 0.07, repeats: true) { [weak self] _ in self?.onBackspace?() }
        }
    }

    @objc private func backUp() { backTimer?.invalidate(); backTimer = nil }
}

private final class EmojiCell: UICollectionViewCell {
    let label = UILabel()
    override init(frame: CGRect) {
        super.init(frame: frame)
        label.font = .systemFont(ofSize: 28)
        label.textAlignment = .center
        contentView.addSubview(label)
    }
    required init?(coder: NSCoder) { fatalError() }
    override func layoutSubviews() { super.layoutSubviews(); label.frame = contentView.bounds }
}
