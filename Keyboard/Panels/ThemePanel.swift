import UIKit

/// Theme picker inside the keyboard (all plain + pro themes, drawn with ThemePreview).
/// Works without Full Access: the choice is kept in the extension's own defaults, so the keyboard
/// can change theme even when it cannot read the app's settings.
final class ThemePanel: UIView, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {

    var onPick: ((KeyboardTheme) -> Void)?
    var onClose: (() -> Void)?

    private let sections: [(title: String, themes: [KeyboardTheme])]
    private let currentId: String
    private let colors: PanelColors
    private let header: PanelHeader
    private let grid: UICollectionView
    private let cache = NSCache<NSString, UIImage>()
    private let renderQueue = DispatchQueue(label: "theme.previews", qos: .userInitiated)

    init(theme: KeyboardTheme) {
        let all = ThemeCatalog.all
        sections = [("تم‌های ساده", all.filter { !$0.isPro }), ("✨ تم‌های حرفه‌ای", all.filter { $0.isPro })]
        currentId = theme.id
        colors = PanelColors(theme: theme)
        var closeAction: (() -> Void)?
        header = PanelHeader(title: "تم کیبورد", colors: colors, onClose: { closeAction?() })
        let layout = UICollectionViewFlowLayout()
        layout.minimumInteritemSpacing = 8
        layout.minimumLineSpacing = 10
        layout.sectionInset = UIEdgeInsets(top: 4, left: 10, bottom: 12, right: 10)
        layout.headerReferenceSize = CGSize(width: 10, height: 26)
        grid = UICollectionView(frame: .zero, collectionViewLayout: layout)
        super.init(frame: .zero)
        closeAction = { [weak self] in self?.onClose?() }
        cache.countLimit = 40   // keep memory low in the extension
        backgroundColor = colors.bg
        addSubview(header)
        grid.backgroundColor = .clear
        grid.dataSource = self
        grid.delegate = self
        grid.semanticContentAttribute = .forceRightToLeft
        grid.register(ThemeCell.self, forCellWithReuseIdentifier: "t")
        grid.register(SectionTitle.self, forSupplementaryViewOfKind: UICollectionView.elementKindSectionHeader, withReuseIdentifier: "h")
        addSubview(grid)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        header.frame = CGRect(x: 0, y: 0, width: bounds.width, height: 40)
        grid.frame = CGRect(x: 0, y: 40, width: bounds.width, height: bounds.height - 40)
        grid.collectionViewLayout.invalidateLayout()
    }

    private func cellSize() -> CGSize {
        let cols: CGFloat = bounds.width > 500 ? 4 : 3
        let w = floor((bounds.width - 20 - (cols - 1) * 8) / cols)
        return CGSize(width: w, height: w * 0.62 + 18)
    }

    func numberOfSections(in collectionView: UICollectionView) -> Int { sections.count }

    func collectionView(_ cv: UICollectionView, numberOfItemsInSection s: Int) -> Int { sections[s].themes.count }

    func collectionView(_ cv: UICollectionView, layout: UICollectionViewLayout, sizeForItemAt ip: IndexPath) -> CGSize { cellSize() }

    func collectionView(_ cv: UICollectionView, viewForSupplementaryElementOfKind kind: String, at ip: IndexPath) -> UICollectionReusableView {
        let v = cv.dequeueReusableSupplementaryView(ofKind: kind, withReuseIdentifier: "h", for: ip) as! SectionTitle
        v.label.text = "\(sections[ip.section].title) (\(sections[ip.section].themes.count))"
        v.label.textColor = colors.hint
        return v
    }

    func collectionView(_ cv: UICollectionView, cellForItemAt ip: IndexPath) -> UICollectionViewCell {
        let c = cv.dequeueReusableCell(withReuseIdentifier: "t", for: ip) as! ThemeCell
        let t = sections[ip.section].themes[ip.item]
        c.name.text = t.name
        c.name.textColor = colors.text
        c.selectedRing.layer.borderColor = colors.accent.cgColor
        c.selectedRing.isHidden = t.id != currentId
        c.themeId = t.id
        let size = cellSize()
        let imgSize = CGSize(width: size.width, height: size.height - 18)
        if let img = cache.object(forKey: t.id as NSString) {
            c.image.image = img
        } else {
            c.image.image = nil
            renderQueue.async { [weak self] in
                let img = ThemePreview.image(theme: t, size: imgSize, scale: UIScreen.main.scale)
                DispatchQueue.main.async {
                    self?.cache.setObject(img, forKey: t.id as NSString)
                    if c.themeId == t.id { c.image.image = img }
                }
            }
        }
        return c
    }

    func collectionView(_ cv: UICollectionView, didSelectItemAt ip: IndexPath) {
        onPick?(sections[ip.section].themes[ip.item])
    }
}

private final class ThemeCell: UICollectionViewCell {
    let image = UIImageView()
    let name = UILabel()
    let selectedRing = UIView()
    var themeId = ""

    override init(frame: CGRect) {
        super.init(frame: frame)
        image.contentMode = .scaleAspectFill
        image.clipsToBounds = true
        image.layer.cornerRadius = 8
        name.font = .systemFont(ofSize: 11)
        name.textAlignment = .center
        selectedRing.layer.borderWidth = 2.5
        selectedRing.layer.cornerRadius = 10
        selectedRing.isUserInteractionEnabled = false
        contentView.addSubview(image)
        contentView.addSubview(name)
        contentView.addSubview(selectedRing)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func layoutSubviews() {
        super.layoutSubviews()
        let b = contentView.bounds
        image.frame = CGRect(x: 0, y: 0, width: b.width, height: b.height - 18)
        selectedRing.frame = image.frame.insetBy(dx: -2, dy: -2)
        name.frame = CGRect(x: 0, y: b.height - 16, width: b.width, height: 16)
    }
}

private final class SectionTitle: UICollectionReusableView {
    let label = UILabel()
    override init(frame: CGRect) {
        super.init(frame: frame)
        label.font = .systemFont(ofSize: 13, weight: .semibold)
        label.textAlignment = .right
        addSubview(label)
    }
    required init?(coder: NSCoder) { fatalError() }
    override func layoutSubviews() { super.layoutSubviews(); label.frame = bounds.insetBy(dx: 12, dy: 0) }
}
