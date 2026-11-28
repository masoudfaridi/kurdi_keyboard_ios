import UIKit
import Contacts

/// One panel type for the three in-keyboard lists that Android showed as popups / activities:
/// clipboard history (MyPopupClipboard), ready sentences (MyPopupReadySentences) and contacts
/// (ContactPickerActivity). Tap a row = type its text; swipe to delete where supported.
final class ListPanel: UIView, UITableViewDataSource, UITableViewDelegate {

    struct Row {
        let title: String
        let subtitle: String?
        let insert: String
        let delete: (() -> Void)?
    }

    enum Kind { case clipboard, ready, contacts }

    var onInsert: ((String) -> Void)?
    var onClose: (() -> Void)?

    private let kind: Kind
    private let colors: PanelColors
    private let header: PanelHeader
    private let table = UITableView(frame: .zero, style: .plain)
    private let emptyLabel = UILabel()
    private var rows: [Row] = []
    private let fontSize: CGFloat
    private let hasFullAccess: Bool

    init(kind: Kind, theme: KeyboardTheme, fontPercent: Int, hasFullAccess: Bool) {
        self.kind = kind
        self.colors = PanelColors(theme: theme)
        self.hasFullAccess = hasFullAccess
        self.fontSize = 15 * CGFloat(max(50, min(200, fontPercent))) / 72
        let title: String
        switch kind {
        case .clipboard: title = "تاریخچه کلیپ‌بورد"
        case .ready: title = "جمله‌های آماده"
        case .contacts: title = "مخاطبین"
        }
        var closeAction: (() -> Void)?
        header = PanelHeader(title: title, colors: colors, onClose: { closeAction?() })
        super.init(frame: .zero)
        closeAction = { [weak self] in self?.onClose?() }
        backgroundColor = colors.bg
        semanticContentAttribute = .forceRightToLeft
        addSubview(header)
        if kind == .clipboard {
            header.addButton(IconButton(symbol: "trash", tint: colors.text) { [weak self] in
                ClipStore.clear(); self?.reload()
            })
        }

        table.backgroundColor = .clear
        table.separatorColor = colors.divider
        table.dataSource = self
        table.delegate = self
        table.semanticContentAttribute = .forceRightToLeft
        table.register(UITableViewCell.self, forCellReuseIdentifier: "r")
        addSubview(table)

        emptyLabel.textColor = colors.hint
        emptyLabel.font = PanelFont.regular(14)
        emptyLabel.numberOfLines = 0
        emptyLabel.textAlignment = .center
        addSubview(emptyLabel)
        reload()
    }

    required init?(coder: NSCoder) { fatalError() }

    func reload() {
        switch kind {
        case .clipboard:
            rows = ClipStore.list().map { item in
                Row(title: item.text, subtitle: item.shamsiDate, insert: item.text, delete: { ClipStore.delete(item) })
            }
            emptyLabel.text = hasFullAccess
                ? "هنوز متنی کپی نشده.\nمتن‌هایی که هنگام باز بودن کیبورد کپی کنید اینجا می‌آیند."
                : "برای تاریخچه کلیپ‌بورد «اجازه دسترسی کامل» را در تنظیمات کیبورد روشن کنید."
        case .ready:
            rows = ReadySentenceStore.list().map { item in
                Row(title: item.title, subtitle: item.value, insert: item.value, delete: { ReadySentenceStore.delete(item) })
            }
            emptyLabel.text = "جمله آماده‌ای ندارید.\nاز داخل برنامه «کیبورد ماپریس» جمله اضافه کنید."
        case .contacts:
            rows = []
            emptyLabel.text = "در حال خواندن مخاطبین…"
            loadContacts()
        }
        table.reloadData()
        emptyLabel.isHidden = !rows.isEmpty
    }

    private func loadContacts() {
        guard hasFullAccess else {
            emptyLabel.text = "برای مخاطبین «اجازه دسترسی کامل» را روشن کنید و در برنامه اجازه مخاطبین را بدهید."
            return
        }
        guard CNContactStore.authorizationStatus(for: .contacts) == .authorized else {
            emptyLabel.text = "اجازه دسترسی به مخاطبین داده نشده.\nبرنامه «کیبورد ماپریس» را باز کنید و اجازه دهید."
            return
        }
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let store = CNContactStore()
            let keys = [CNContactGivenNameKey, CNContactFamilyNameKey, CNContactPhoneNumbersKey] as [CNKeyDescriptor]
            let req = CNContactFetchRequest(keysToFetch: keys)
            req.sortOrder = .userDefault
            var out: [Row] = []
            try? store.enumerateContacts(with: req) { c, _ in
                let name = "\(c.givenName) \(c.familyName)".trimmingCharacters(in: .whitespaces)
                for p in c.phoneNumbers {
                    let num = p.value.stringValue
                    out.append(Row(title: name.isEmpty ? num : name, subtitle: num, insert: num, delete: nil))
                }
            }
            DispatchQueue.main.async {
                guard let self = self else { return }
                self.rows = out
                self.emptyLabel.text = "مخاطبی پیدا نشد."
                self.emptyLabel.isHidden = !out.isEmpty
                self.table.reloadData()
            }
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        header.frame = CGRect(x: 0, y: 0, width: bounds.width, height: 40)
        table.frame = CGRect(x: 0, y: 40, width: bounds.width, height: bounds.height - 40)
        emptyLabel.frame = table.frame.insetBy(dx: 20, dy: 10)
    }

    // MARK: table

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { rows.count }

    func tableView(_ tableView: UITableView, cellForRowAt ip: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .subtitle, reuseIdentifier: nil)
        let r = rows[ip.row]
        cell.backgroundColor = .clear
        cell.textLabel?.text = r.title
        cell.textLabel?.numberOfLines = kind == .clipboard ? 3 : 1
        cell.textLabel?.font = PanelFont.regular(fontSize)
        cell.textLabel?.textColor = colors.text
        cell.textLabel?.textAlignment = .natural
        cell.detailTextLabel?.text = r.subtitle
        cell.detailTextLabel?.numberOfLines = 1
        cell.detailTextLabel?.font = PanelFont.regular(max(10, fontSize - 3))
        cell.detailTextLabel?.textColor = colors.hint
        let sel = UIView(); sel.backgroundColor = colors.surface
        cell.selectedBackgroundView = sel
        cell.semanticContentAttribute = .forceRightToLeft
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt ip: IndexPath) {
        tableView.deselectRow(at: ip, animated: true)
        onInsert?(rows[ip.row].insert)
    }

    func tableView(_ tableView: UITableView, canEditRowAt ip: IndexPath) -> Bool { rows[ip.row].delete != nil && hasFullAccess }

    func tableView(_ tableView: UITableView, commit editingStyle: UITableViewCell.EditingStyle, forRowAt ip: IndexPath) {
        guard editingStyle == .delete else { return }
        rows[ip.row].delete?()
        rows.remove(at: ip.row)
        tableView.deleteRows(at: [ip], with: .automatic)
        emptyLabel.isHidden = !rows.isEmpty
    }
}
