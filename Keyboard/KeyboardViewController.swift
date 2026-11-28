import UIKit

/// The keyboard extension: port of the Android InputMethodService `kurdikeyboard.java`.
/// Builds the input view (top bar = suggestion strip / tools row, keys, overlay, panels),
/// chooses layouts, and turns key codes into text operations on `textDocumentProxy`.
/// Key behaviour follows Keyboard/Layout/LAYOUTS.md.
final class KeyboardViewController: UIInputViewController, KeyboardViewDelegate {

    // MARK: state

    private let settings = AppSettings.shared
    private let feedback = Feedback()
    private lazy var engine = PredictionEngine.get(historyDirectory: AppSettings.containerURL)
    private var theme: KeyboardTheme = ThemeCatalog.forId(nil)

    private(set) var language = "kr"          // letters language on screen ("kr" | "fa" | "en")
    private var prelanguage = "kr"            // language to come back to from the symbol pages
    private var layoutId = "qwerty_kr_2"
    private var shifted = false
    private var capsLock = false
    private(set) var multiChangeCode = 46     // '.'
    private var fieldAllowsPrediction = true
    private var fieldNoLearning = false

    // prediction state (Android: mStripLang, mLastInserted, mJustAutoSpaced, mKeepSwipeAlternatives)
    private var stripLang = PredictionEngine.CKB
    private var stripWords: [String] = []
    private var lastInserted: String?
    private var justAutoSpaced = false
    private var keepSwipeAlternatives = false
    private var toolsRequested = false
    private var suggestionWork: DispatchWorkItem?
    private var swipeDecoder: SwipeDecoder?
    private var swipeDecoderSignature = ""

    // double tap (AOSP multi-tap with the settings' window)
    private var lastTapKey: String?
    private var lastTapTime: TimeInterval = 0
    private var tapCount = 0
    private var lastCommitLength = 0          // characters the last key typed (to undo it on a double tap)

    // clipboard
    private var pasteboardChangeCount = -1
    private var clipTimer: Timer?

    // MARK: views

    private let topBar = UIView()
    private var strip: SuggestionStripView!
    private var toolbar: ToolbarView!
    private let globeButton = UIButton(type: .system)
    private let keyboardView = KeyboardView()
    private let overlay = OverlayView()
    private let toastLabel = UILabel()
    private var panel: UIView?
    private var panelKind: Int = 0            // KeyCode of the open panel
    private var heightConstraint: NSLayoutConstraint?
    private let topBarHeight: CGFloat = 44

    private var topRowHidden: Bool {
        get { UserDefaults.standard.bool(forKey: "preftoprowhidden") }
        set { UserDefaults.standard.set(newValue, forKey: "preftoprowhidden") }
    }

    // MARK: lifecycle

    override func viewDidLoad() {
        super.viewDidLoad()
        Feedback.shared = feedback
        let root = view!
        root.semanticContentAttribute = .forceLeftToRight

        theme = currentTheme()
        strip = SuggestionStripView(theme: theme)
        toolbar = ToolbarView(theme: theme)

        root.addSubview(topBar)
        topBar.addSubview(toolbar)
        topBar.addSubview(strip)
        topBar.addSubview(globeButton)
        globeButton.setImage(UIImage(systemName: "globe"), for: .normal)
        globeButton.addTarget(self, action: #selector(handleInputModeList(from:with:)), for: .allTouchEvents)

        keyboardView.delegate = self
        keyboardView.overlay = overlay
        root.addSubview(keyboardView)
        root.addSubview(overlay)

        toastLabel.font = PanelFont.regular(13)
        toastLabel.textAlignment = .center
        toastLabel.numberOfLines = 2
        toastLabel.layer.cornerRadius = 10
        toastLabel.clipsToBounds = true
        toastLabel.alpha = 0
        root.addSubview(toastLabel)

        strip.onPick = { [weak self] _, word in self?.pickSuggestion(word) }
        strip.onLongPress = { [weak self] _, word in self?.forgetSuggestion(word) }
        strip.onShowTools = { [weak self] in
            self?.toolsRequested = true
            self?.refreshTopBar()
        }
        toolbar.onTool = { [weak self] tool in self?.handleCode(tool.code) }

        engine.onDictionaryLoaded = { [weak self] _ in self?.scheduleSuggestionUpdate() }

        let center = CFNotificationCenterGetDarwinNotifyCenter()
        CFNotificationCenterAddObserver(center, Unmanaged.passUnretained(self).toOpaque(), { _, observer, _, _, _ in
            guard let observer = observer else { return }
            let me = Unmanaged<KeyboardViewController>.fromOpaque(observer).takeUnretainedValue()
            DispatchQueue.main.async { me.reloadSettings() }
        }, AppSettings.changedNotification as CFString, nil, .deliverImmediately)

        reloadSettings()
    }

    deinit {
        CFNotificationCenterRemoveEveryObserver(CFNotificationCenterGetDarwinNotifyCenter(), Unmanaged.passUnretained(self).toOpaque())
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        feedback.hasFullAccess = hasFullAccess
        startInput()
        captureClipboard()
        clipTimer?.invalidate()
        clipTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in self?.captureClipboard() }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        clipTimer?.invalidate(); clipTimer = nil
        keyboardView.cancelAllTouches()
        engine.saveAsync()
        UserDefaults.standard.set(prelanguage, forKey: AppSettings.Key.lastLanguage)
    }

    override func didReceiveMemoryWarning() {
        super.didReceiveMemoryWarning()
        engine.trimMemory(keeping: dictLang())
        ProPainter.clearCache()
    }

    override func viewWillTransition(to size: CGSize, with coordinator: UIViewControllerTransitionCoordinator) {
        super.viewWillTransition(to: size, with: coordinator)
        coordinator.animate(alongsideTransition: { _ in self.updateHeight() })
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        layoutViews()
    }

    // MARK: settings / theme

    private var historyClearedAt: Double = 0

    private func reloadSettings() {
        let s = settings
        theme = currentTheme()
        feedback.reload(s)
        feedback.hasFullAccess = hasFullAccess
        keyboardView.theme = theme
        keyboardView.fontScale = CGFloat(max(60, min(160, s.fontSizePercent))) / 100
        keyboardView.previewEnabled = s.showPreview
        keyboardView.popupStyle = s.popupStyle
        keyboardView.previewGap = s.previewGap ? 24 : 8
        keyboardView.spaceCursorOn = s.spaceCursor
        keyboardView.spaceLangOn = s.spaceLang
        keyboardView.spaceStepPt = 23.8 - 1.8 * CGFloat(max(1, min(10, s.spaceCursorSpeed)))
        keyboardView.spaceHoldSeconds = Double(max(250, min(1000, s.spaceHoldMs))) / 1000
        var langs: [(code: Int, name: String)] = [(KeyCode.langEn, "English")]
        if s.langPersian { langs.append((KeyCode.langFa, "فارسی")) }
        if s.langKurdish { langs.append((KeyCode.langKr, "کُردی")) }
        keyboardView.languagesForStrip = langs
        if s.photoBackground, let img = UIImage(contentsOfFile: AppSettings.backgroundPhotoURL.path) {
            keyboardView.photo = img
            keyboardView.keyAlpha = max(40, min(255, s.keyOpacityPercent))
        } else {
            keyboardView.photo = nil
            keyboardView.keyAlpha = 255
        }
        let cleared = s.defaults.double(forKey: "history_cleared_at")
        if cleared > historyClearedAt {
            if historyClearedAt > 0 { engine.clearHistory() }
            historyClearedAt = cleared
        }
        strip.apply(theme: theme)
        strip.setSlotCount(s.suggestCount)
        toolbar.apply(theme: theme)
        toolbar.configure(hideReady: s.hideReadyButton, hideSettings: s.hideSettingsButton)
        overlay.trailColor = UIColor(argb: theme.accent)
        globeButton.tintColor = UIColor(argb: theme.text)
        toastLabel.backgroundColor = UIColor(argb: theme.text).withAlphaComponent(0.9)
        toastLabel.textColor = UIColor(argb: theme.bg)
        view.backgroundColor = UIColor(argb: theme.bg)
        topBar.backgroundColor = keyboardView.photo == nil ? UIColor(argb: theme.bg) : .clear
        closePanel()
        // a layout pref (double tap / extended Kurdish) may have changed
        if layoutId.hasPrefix("qwerty") { showLayout(letterLayoutId(language)) }
        refreshTopBar()
        keyboardView.setNeedsDisplay()
    }

    /// The theme picked last: in the app (needs Full Access to be readable here) or in the keyboard's
    /// own theme panel (kept in the extension's defaults, works without Full Access).
    private func currentTheme() -> KeyboardTheme {
        let local = UserDefaults.standard
        if let id = local.string(forKey: "kb_theme"), local.double(forKey: "kb_theme_at") >= settings.themeChangedAt {
            return ThemeCatalog.forId(id)
        }
        return ThemeCatalog.forId(settings.themeId)
    }

    private func pickThemeInKeyboard(_ t: KeyboardTheme) {
        UserDefaults.standard.set(t.id, forKey: "kb_theme")
        UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "kb_theme_at")
        if hasFullAccess { settings.themeId = t.id }   // keep the app in step when allowed
        feedback.tick()
        reloadSettings()                               // closes the panel and redraws in the new theme
    }

    // MARK: field start (Android onStartInput / onStartInputView)

    private func startInput() {
        let proxy = textDocumentProxy
        let type = proxy.keyboardType ?? .default
        prelanguage = UserDefaults.standard.string(forKey: AppSettings.Key.lastLanguage) ?? settings.lastLanguage
        if prelanguage == "fa" && !settings.langPersian { prelanguage = "en" }
        if prelanguage == "kr" && !settings.langKurdish { prelanguage = "en" }
        language = prelanguage
        switch type {
        case .numberPad, .phonePad, .decimalPad, .asciiCapableNumberPad, .namePhonePad:
            showLayout("symbols_numbers")
        case .numbersAndPunctuation:
            showLayout(prelanguage == "en" ? "symbols_en_1" : "symbols_fa_1")
        default:
            showLayout(letterLayoutId(language))
        }
        let noPredict: Set<UIKeyboardType> = [.emailAddress, .URL, .webSearch, .twitter]
        fieldAllowsPrediction = !noPredict.contains(type) && proxy.isSecureTextEntry != true
        fieldNoLearning = proxy.isSecureTextEntry == true
        shifted = false
        capsLock = false
        if language == "en" && proxy.autocapitalizationType != UITextAutocapitalizationType.none
            && (proxy.documentContextBeforeInput ?? "").isEmpty {
            shifted = true
        }
        engine.preload(dictLang())
        justAutoSpaced = false
        keepSwipeAlternatives = false
        toolsRequested = false
        closePanel()
        scheduleSuggestionUpdate()
        keyboardView.setNeedsDisplay()
    }

    override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
        scheduleSuggestionUpdate()
    }

    // MARK: layouts

    private func letterLayoutId(_ lang: String) -> String {
        switch lang {
        case "en": return "qwerty_en_2"
        case "fa": return settings.doubleTapPersian ? "qwerty_fa_2" : "qwerty_fa_2_notdouble_click"
        default:
            if settings.kurdishExtended { return "qwerty_kr_extend" }
            return settings.doubleTapKurdish ? "qwerty_kr_2" : "qwerty_kr_2_nodouble_click"
        }
    }

    private static let symbolPages = ["symbols_en_1", "symbols_en_2", "symbols_en_3", "symbols_en_4", "symbols_en_5",
                                      "symbols_en_6", "symbols_en_7", "symbols_en_8", "symbols_en_9", "symbols_en_10",
                                      "symbols_en_11", "symbols_en_12", "symbols_en_13"]

    private func symbolsPage(_ n: Int) -> String {
        if n <= 1 { return prelanguage == "en" ? "symbols_en_1" : "symbols_fa_1" }
        return Self.symbolPages[min(n, 13) - 1]
    }

    private var isLetters: Bool { layoutId.hasPrefix("qwerty") }
    private var isPersianLayout: Bool { layoutId.hasPrefix("qwerty_fa") }
    private var isKurdishLayout: Bool { layoutId.hasPrefix("qwerty_kr") }
    private var shiftWorks: Bool { layoutId == "qwerty_en_2" || layoutId == "symbols_en_10" }

    private func showLayout(_ id: String) {
        guard let l = LayoutStore.layout(id) else { return }
        layoutId = id
        if !shiftWorks { shifted = false; capsLock = false }
        keyboardView.setLayout(l)
        swipeDecoder = nil
        updateHeight()
        refreshTopBar()
    }

    private func dictLang() -> String {
        if layoutId == "qwerty_en_2" { return PredictionEngine.EN }
        if isPersianLayout { return PredictionEngine.FA }
        if isKurdishLayout { return PredictionEngine.CKB }
        return language == "fa" ? PredictionEngine.FA : language == "kr" ? PredictionEngine.CKB : PredictionEngine.EN
    }

    // MARK: geometry

    private var baseKeyHeight: CGFloat {
        let screen = UIScreen.main.bounds.size
        let landscape = screen.width > screen.height
        let pct = CGFloat(max(70, min(140, settings.keyboardHeightPercent))) / 100
        let base: CGFloat = landscape ? min(40, screen.height * 0.1) : min(58, max(46, screen.height * 0.064))
        return (base * pct).rounded()
    }

    private var topVisible: Bool { !topRowHidden }

    private func updateHeight() {
        let keysH = keyboardView.preferredHeight(baseKeyHeight: baseKeyHeight)
        let total = keysH + (topVisible ? topBarHeight : 0)
        if let c = heightConstraint {
            c.constant = total
        } else {
            let c = view.heightAnchor.constraint(equalToConstant: total)
            c.priority = UILayoutPriority(999)
            c.isActive = true
            heightConstraint = c
        }
        view.setNeedsLayout()
    }

    private func layoutViews() {
        let w = view.bounds.width, h = view.bounds.height
        let top = topVisible ? topBarHeight : 0
        topBar.isHidden = !topVisible
        topBar.frame = CGRect(x: 0, y: 0, width: w, height: top)
        let globeW: CGFloat = needsInputModeSwitchKey ? 40 : 0
        globeButton.isHidden = globeW == 0
        globeButton.frame = CGRect(x: 0, y: 0, width: globeW, height: top)
        strip.frame = CGRect(x: globeW, y: 0, width: w - globeW, height: top)
        toolbar.frame = strip.frame
        keyboardView.frame = CGRect(x: 0, y: top, width: w, height: max(0, h - top))
        overlay.frame = view.bounds
        panel?.frame = view.bounds
        let tw = min(w - 40, 300)
        toastLabel.frame = CGRect(x: (w - tw) / 2, y: max(4, top + 8), width: tw, height: 40)
        view.bringSubviewToFront(overlay)
        view.bringSubviewToFront(toastLabel)
    }

    // MARK: KeyboardViewDelegate state

    var isShifted: Bool { shifted }
    var isCapsLock: Bool { capsLock }
    var doubleTapEnabled: Bool { isPersianLayout ? settings.doubleTapPersian : isKurdishLayout ? (settings.doubleTapKurdish && !settings.kurdishExtended) : false }

    var enterSymbol: String {
        switch textDocumentProxy.returnKeyType ?? .default {
        case .search, .google, .yahoo: return "magnifyingglass"
        case .send: return "paperplane"
        case .go, .next, .continue, .route, .join: return "arrow.right"
        case .done: return "checkmark"
        default: return "return"
        }
    }

    // MARK: KeyboardViewDelegate events

    func keyDown(_ key: KeyDef) {
        feedback.keyDown(code: key.primaryCode)
    }

    func keyTapped(_ key: KeyDef) {
        let codes = key.codes
        if codes.count > 1 && key.outputText == nil {
            // AOSP multi-tap: a quick second tap on the same key replaces its letter with the next code
            let id = "\(layoutId)|\(codes)|\(key.label ?? "")"
            let now = Date().timeIntervalSince1970
            let window = Double(max(150, min(800, settings.doubleTapMs))) / 1000
            if id == lastTapKey && now - lastTapTime < window {
                tapCount = (tapCount + 1) % codes.count
                for _ in 0..<max(1, lastCommitLength) { textDocumentProxy.deleteBackward() }
            } else {
                tapCount = 0
            }
            lastTapKey = id
            lastTapTime = now
            commitKey(codes[tapCount], key: key)
            return
        }
        lastTapKey = nil
        if let text = key.outputText {
            insert(text)
            lastCommitLength = text.count
            scheduleSuggestionUpdate()
            return
        }
        commitKey(key.primaryCode, key: key)
    }

    private func commitKey(_ code: Int, key: KeyDef?) {
        let before = (textDocumentProxy.documentContextBeforeInput ?? "").count
        handleCode(code)
        let after = (textDocumentProxy.documentContextBeforeInput ?? "").count
        lastCommitLength = max(1, after - before)
        updateMultiChange(code)
    }

    func keyLongPressed(_ key: KeyDef) -> Bool {
        let c = key.primaryCode
        let fa = isPersianLayout, kr = isKurdishLayout
        func alt(_ code: Int, preview: Bool = true) -> Bool {
            if preview { keyboardView.showAltPreview(for: key, text: KeyboardView.string(code)) }
            handleCode(code)
            return true
        }
        switch c {
        case KeyCode.shift: handleCode(KeyCode.shiftLock); return true
        case 1711: return fa ? alt(1569) : kr ? alt(1711, preview: false) : false
        case 1705: return alt(1574)
        case 1583: return fa ? alt(1584) : kr ? alt(1583, preview: false) : false
        case 1585: return fa ? alt(1585, preview: false) : kr ? alt(1685) : false
        case 1586: return alt(1688)
        case 1591: return alt(1592)
        case 1575: return fa ? alt(1570) : true
        case 1604: return fa ? alt(1604, preview: false) : kr ? alt(1717) : false
        case 1608: return fa ? alt(1572) : kr ? alt(1608, preview: false) : false
        case 1593: return alt(1594)
        case 1601: return fa ? alt(1601, preview: false) : kr ? alt(1700) : false
        case 1574: return alt(1742)
        case 1589: return alt(1590)
        case KeyCode.modeChange: handleCode(KeyCode.symbolsNumbersPage); return true
        case 1734: return alt(1738)
        case 1632, 48: handleCode(KeyCode.paste); return true
        case 1641, 57: handleCode(KeyCode.copy); return true
        case 1640, 56: handleCode(KeyCode.cut); return true
        case 1639, 55: handleCode(KeyCode.selectAll); return true
        case 1637: return alt(1614)
        case 1636: return alt(1616)
        case 1635: return alt(1615)
        case 1634: return alt(1617)
        case 1633: return alt(1650)
        case KeyCode.cancel: handleCode(KeyCode.toggleTopRow); return true
        default: return false
        }
    }

    func popupChosen(code: Int, label: String?) {
        feedback.tick()
        // Android: code < 0, or a single character → onKey(code); otherwise the text
        if code < 0 || (code > 0 && (label ?? "").unicodeScalars.count <= 1) {
            handleCode(code)
        } else if let text = label {
            insert(text)
            scheduleSuggestionUpdate()
        }
        updateMultiChange(code)
    }

    func spaceCursor(forward: Bool) {
        handleCode(forward ? KeyCode.cursorForward : KeyCode.cursorBack)
    }

    func languageChosen(code: Int) { handleCode(code) }

    func swipeAllowed() -> Bool { settings.swipe && fieldAllowsPrediction && isLetters }

    // MARK: onKey

    private static let punctAfterWord = ".,!?;:،؛؟)]}…"
    private static let multiChoices: Set<Int> = [33, 34, 39, 40, 41, 43, 44, 45, 46, 47, 60, 62, 63, 64, 92, 124, 1548, 1567,
                                                 KeyCode.copy, KeyCode.paste, KeyCode.clipboard, KeyCode.readySentences, KeyCode.emoji]
    private static let multiTriggers: Set<Int> = Set("!?؟.،+-,@|()<>[]/\\\"'؋".unicodeScalars.map { Int($0.value) })
        .union([KeyCode.paste, KeyCode.copy, KeyCode.emoji, KeyCode.clipboard, KeyCode.readySentences])

    private func updateMultiChange(_ code: Int) {
        guard code != KeyCode.multiChange, Self.multiTriggers.contains(code) || Self.multiChoices.contains(code) else { return }
        multiChangeCode = Self.multiChoices.contains(code) ? code : 46
        keyboardView.setNeedsDisplay()
    }

    func handleCode(_ code: Int) {
        let proxy = textDocumentProxy
        let wasAutoSpaced = justAutoSpaced
        justAutoSpaced = false
        if toolsRequested && code > 0 { toolsRequested = false }
        keepSwipeAlternatives = false

        if code > 0 && code <= 0xFFFF && !TextNormalizer.isWordChar(UInt16(code)) {
            if wasAutoSpaced && code == KeyCode.space && proxy.documentContextBeforeInput?.hasSuffix(" ") == true {
                scheduleSuggestionUpdate()
                return  // the space is already there (added after a swipe / suggestion)
            }
            learnWordBeforeCursor()
            if wasAutoSpaced, let u = Unicode.Scalar(code), Self.punctAfterWord.unicodeScalars.contains(u),
               proxy.documentContextBeforeInput?.hasSuffix(" ") == true {
                proxy.deleteBackward()   // "word ." → "word."
            }
        }

        switch code {
        case KeyCode.enter:
            insert("\n")
        case KeyCode.delete:
            proxy.deleteBackward()   // deletes the selection too, like Android DEL
        case KeyCode.shift:
            handleShift()
        case KeyCode.shiftLock:
            guard shiftWorks else { break }
            capsLock.toggle()
            shifted = capsLock
            keyboardView.setNeedsDisplay()
        case KeyCode.cancel, KeyCode.emoji:
            togglePanel(KeyCode.emoji)
        case KeyCode.legacyToolsToggle, KeyCode.toggleTopRow:
            topRowHidden.toggle()
            toast(topRowHidden ? "ردیف پیشنهادها پنهان شد" : "ردیف پیشنهادها نمایش داده شد")
            updateHeight()
            refreshTopBar()
        case KeyCode.modeChange:
            if layoutId == "qwerty_en_2" { prelanguage = "en"; showLayout("symbols_en_1") }
            else if isPersianLayout { prelanguage = "fa"; showLayout("symbols_fa_1") }
            else if isKurdishLayout { prelanguage = "kr"; showLayout("symbols_fa_1") }
            else { language = prelanguage; showLayout(letterLayoutId(prelanguage)) }
        case KeyCode.langEn, KeyCode.langFa, KeyCode.langKr:
            language = code == KeyCode.langFa ? "fa" : code == KeyCode.langKr ? "kr" : "en"
            prelanguage = language
            UserDefaults.standard.set(language, forKey: AppSettings.Key.lastLanguage)
            showLayout(letterLayoutId(language))
            engine.preload(dictLang())
            scheduleSuggestionUpdate()
        case KeyCode.backToLetters:
            language = prelanguage
            showLayout(letterLayoutId(prelanguage))
        case KeyCode.numbersGotoSymbols:
            showLayout("symbols_en_1")
        case KeyCode.symbolsNumbersPage:
            showLayout("symbols_numbers")
        case KeyCode.symbolsSwitch:
            let page = layoutId == "symbols_fa_1" ? 1 : (Self.symbolPages.firstIndex(of: layoutId).map { $0 + 1 } ?? 0)
            showLayout(symbolsPage(page >= 13 ? 1 : page + 1))
        case KeyCode.copy:
            guard let sel = proxy.selectedText, !sel.isEmpty else { toast("متنی برای کپی انتخاب نشده"); break }
            setClipboard(sel)
            toast("کپی شد")
        case KeyCode.cut:
            guard let sel = proxy.selectedText, !sel.isEmpty else { toast("متنی برای برش وجود ندارد"); break }
            setClipboard(sel)
            proxy.deleteBackward()
            toast("برش")
        case KeyCode.paste:
            paste()
        case KeyCode.selectAll:
            toast("انتخاب همه در iOS از داخل کیبورد ممکن نیست؛ روی متن دو بار بزنید")
        case KeyCode.cursorForward:
            proxy.adjustTextPosition(byCharacterOffset: 1)
        case KeyCode.cursorBack:
            proxy.adjustTextPosition(byCharacterOffset: -1)
        case KeyCode.tatweel3: insert(String(repeating: "\u{0640}", count: 3))
        case KeyCode.tatweel5: insert(String(repeating: "\u{0640}", count: 5))
        case KeyCode.tatweel10: insert(String(repeating: "\u{0640}", count: 10))
        case KeyCode.tatweel15: insert(String(repeating: "\u{0640}", count: 15))
        case KeyCode.tatweel20: insert(String(repeating: "\u{0640}", count: 20))
        case KeyCode.wwwCom:
            insert("www..com")
            proxy.adjustTextPosition(byCharacterOffset: -4)
        case KeyCode.clipboard, KeyCode.readySentences, KeyCode.contacts, KeyCode.themePicker:
            togglePanel(code)
        case KeyCode.options:
            toast("برای تنظیمات، برنامه «کیبورد ماپریس» را باز کنید")
        case KeyCode.multiChange:
            handleCode(multiChangeCode)
            return
        case KeyCode.languageSwitch:
            break
        case 1717 where settings.kurdishJoinVav:
            insert("\u{0644}\u{0658}\u{0640}")
        case 1742 where settings.kurdishJoinVav:
            insert("\u{06CC}\u{065A}")
        case 1734 where settings.kurdishJoinVav:
            insert("\u{0648}\u{065A}")
        default:
            if code <= KeyCode.symbolsPage1 && code >= KeyCode.symbolsPage13 {
                showLayout(symbolsPage(KeyCode.symbolsPage1 - code + 1))
            } else if code > 0 {
                handleCharacter(code)
            }
        }
        scheduleSuggestionUpdate()
    }

    private func handleCharacter(_ code: Int) {
        guard let u = Unicode.Scalar(code) else { return }
        var s = String(Character(u))
        s = shifted ? s.uppercased() : s
        insert(s)
        if shiftWorks, shifted, !capsLock, s.lowercased() != s.uppercased() {
            shifted = false
            keyboardView.setNeedsDisplay()
        }
    }

    private func handleShift() {
        guard shiftWorks else { return }
        if shifted {
            if capsLock { shifted = false; capsLock = false } else { capsLock = true }
        } else {
            shifted = true
        }
        keyboardView.setNeedsDisplay()
    }

    private func insert(_ s: String) {
        textDocumentProxy.insertText(s)
    }

    // MARK: clipboard

    private func setClipboard(_ s: String) {
        guard hasFullAccess else { toast("برای کپی «اجازه دسترسی کامل» را روشن کنید"); return }
        UIPasteboard.general.string = s
        ClipStore.capture(s)
        pasteboardChangeCount = UIPasteboard.general.changeCount
    }

    private func paste() {
        guard hasFullAccess else { toast("برای چسباندن «اجازه دسترسی کامل» را روشن کنید"); return }
        guard let s = UIPasteboard.general.string, !s.isEmpty else { toast("متنی در کلیپ‌بورد نیست"); return }
        insert(s)
    }

    private func captureClipboard() {
        guard hasFullAccess else { return }
        let pb = UIPasteboard.general
        guard pb.changeCount != pasteboardChangeCount else { return }
        pasteboardChangeCount = pb.changeCount
        guard pb.hasStrings else { return }
        ClipStore.capture(pb.string)
        if panelKind == KeyCode.clipboard, let lp = panel as? ListPanel { lp.reload() }
    }

    // MARK: panels (emoji / clipboard / ready sentences / contacts)

    private func togglePanel(_ code: Int) {
        if panel != nil && panelKind == code { closePanel(); return }
        closePanel()
        let p: UIView
        switch code {
        case KeyCode.emoji:
            let e = EmojiPanel(theme: theme)
            e.onEmoji = { [weak self] s in self?.insert(s); self?.feedback.keyDown(code: 1) }
            e.onBackspace = { [weak self] in self?.textDocumentProxy.deleteBackward(); self?.feedback.keyDown(code: KeyCode.delete) }
            e.onSpace = { [weak self] in self?.insert(" ") }
            e.onClose = { [weak self] in self?.closePanel() }
            p = e
        case KeyCode.themePicker:
            let tp = ThemePanel(theme: theme)
            tp.onPick = { [weak self] t in self?.pickThemeInKeyboard(t) }
            tp.onClose = { [weak self] in self?.closePanel() }
            p = tp
        default:
            let kind: ListPanel.Kind = code == KeyCode.clipboard ? .clipboard : code == KeyCode.readySentences ? .ready : .contacts
            let font = code == KeyCode.clipboard ? settings.clipboardFont : settings.readyFont
            let l = ListPanel(kind: kind, theme: theme, fontPercent: font, hasFullAccess: hasFullAccess)
            l.onInsert = { [weak self] s in self?.insert(s); self?.closePanel() }
            l.onClose = { [weak self] in self?.closePanel() }
            p = l
        }
        keyboardView.cancelAllTouches()
        panel = p
        panelKind = code
        view.addSubview(p)
        p.frame = view.bounds
        view.bringSubviewToFront(toastLabel)
    }

    private func closePanel() {
        panel?.removeFromSuperview()
        panel = nil
        panelKind = 0
    }

    // MARK: top bar (suggestions / tools)

    private func refreshTopBar() {
        let showStrip = !stripWords.isEmpty && !toolsRequested
        strip.isHidden = !showStrip
        toolbar.isHidden = showStrip
        view.setNeedsLayout()
    }

    private func predictionActive() -> Bool { settings.prediction && fieldAllowsPrediction && topVisible && isLetters }

    private func scheduleSuggestionUpdate() {
        suggestionWork?.cancel()
        let w = DispatchWorkItem { [weak self] in self?.updateSuggestions() }
        suggestionWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.03, execute: w)
    }

    private func showSuggestions(_ words: [String], literal: Int, lang: String) {
        stripWords = words
        stripLang = lang
        strip.setSlotCount(settings.suggestCount)
        strip.show(words, literalIndex: literal, rtl: lang != PredictionEngine.EN)
        refreshTopBar()
    }

    private func updateSuggestions() {
        if keepSwipeAlternatives { return }
        let proxy = textDocumentProxy
        guard predictionActive() else { showSuggestions([], literal: -1, lang: dictLang()); return }
        if let sel = proxy.selectedText, !sel.isEmpty { showSuggestions([], literal: -1, lang: dictLang()); return }
        let before = proxy.documentContextBeforeInput ?? ""
        let curLen = PredictionEngine.trailingWordLength(before)
        let current = PredictionEngine.suffix(before, utf16Length: curLen)
        var prev = PredictionEngine.previousWord(before, currentLength: curLen)
        let lang = PredictionEngine.languageFor(dictLang(), word: current.isEmpty ? prev : current)
        if current.isEmpty && (before.isEmpty || !(before.last?.isWhitespace ?? false)) { prev = nil }
        let words = engine.suggest(lang, prev: prev, typed: current, max: max(3, min(6, settings.suggestCount)))
        let literal = !current.isEmpty && words.first == current && !engine.isKnown(lang, word: current) ? 0 : -1
        showSuggestions(words, literal: literal, lang: lang)
    }

    /// Inserts a word picked on the strip: it replaces the word at the cursor.
    private func pickSuggestion(_ word: String) {
        let proxy = textDocumentProxy
        feedback.tick()
        let before = proxy.documentContextBeforeInput ?? ""
        let prev: String?
        if keepSwipeAlternatives, let li = lastInserted, before.hasSuffix(li) {
            for _ in 0..<li.count { proxy.deleteBackward() }
            let b2 = String(before.dropLast(li.count))
            prev = PredictionEngine.previousWord(b2, currentLength: 0)
        } else {
            let curLen = PredictionEngine.trailingWordLength(before)
            let current = PredictionEngine.suffix(before, utf16Length: curLen)
            let after = proxy.documentContextAfterInput ?? ""
            let afterLen = PredictionEngine.leadingWordLength(after)
            prev = PredictionEngine.previousWord(before, currentLength: curLen)
            if afterLen > 0 {
                let afterWord = String(decoding: Array(after.utf16.prefix(afterLen)), as: UTF16.self)
                proxy.adjustTextPosition(byCharacterOffset: afterWord.count)
                for _ in 0..<afterWord.count { proxy.deleteBackward() }
            }
            for _ in 0..<current.count { proxy.deleteBackward() }
        }
        let spaceFollows = proxy.documentContextAfterInput?.first?.isWhitespace ?? false
        let insertText = word + (settings.autoSpace && !spaceFollows ? " " : "")
        insert(insertText)
        if !fieldNoLearning { engine.learn(stripLang, prev: prev, word: word) }
        lastInserted = insertText
        justAutoSpaced = insertText.hasSuffix(" ")
        keepSwipeAlternatives = false
        scheduleSuggestionUpdate()
    }

    private func forgetSuggestion(_ word: String) {
        let lang = stripLang
        guard (engine.dictionary(lang)?.indexOfKey(TextNormalizer.key(word)) ?? -1) < 0 else { return }
        engine.forget(lang, word: word)
        engine.saveAsync()
        toast("«\(word)» فراموش شد")
        scheduleSuggestionUpdate()
    }

    private func learnWordBeforeCursor() {
        guard predictionActive(), !fieldNoLearning else { return }
        let before = textDocumentProxy.documentContextBeforeInput ?? ""
        let curLen = PredictionEngine.trailingWordLength(before)
        guard curLen > 0 else { return }
        let word = PredictionEngine.suffix(before, utf16Length: curLen)
        engine.learn(PredictionEngine.languageFor(dictLang(), word: word),
                     prev: PredictionEngine.previousWord(before, currentLength: curLen), word: word)
    }

    // MARK: swipe

    func swipeFinished(points: [CGPoint]) {
        let lang = dictLang()
        guard let dict = engine.dictionary(lang) else { toast("واژه‌نامه در حال بارگذاری است…"); return }
        let sig = "\(layoutId)|\(keyboardView.bounds.size)"
        if swipeDecoder == nil || swipeDecoderSignature != sig {
            swipeDecoder = SwipeDecoder(codes: keyboardView.keys.map { $0.def.codes }, rects: keyboardView.keys.map { $0.frame })
            swipeDecoderSignature = sig
        }
        guard let decoder = swipeDecoder, decoder.isUsable() else { return }
        let proxy = textDocumentProxy
        let before = proxy.documentContextBeforeInput ?? ""
        let curLen = PredictionEngine.trailingWordLength(before)
        let prev = PredictionEngine.previousWord(before, currentLength: curLen)
        let words = decoder.decode(points: points, dict: dict, engine: engine, lang: lang, prevWord: prev, max: 3)
        guard let first = words.first else { feedback.tick(); return }
        let shown = words.map { w -> String in
            guard lang == PredictionEngine.EN, shifted else { return w }
            return capsLock ? w.uppercased() : TextNormalizer.capitalize(w)
        }
        if let last = before.last, curLen > 0 || (!last.isWhitespace && Self.punctAfterWord.contains(last)) {
            insert(" ")   // a swiped word never sticks to the text before it
        }
        let text = shown[0] + (settings.autoSpace ? " " : "")
        insert(text)
        if !fieldNoLearning { engine.learn(lang, prev: prev, word: first) }
        lastInserted = text
        justAutoSpaced = settings.autoSpace
        if shifted && !capsLock && layoutId == "qwerty_en_2" { shifted = false; keyboardView.setNeedsDisplay() }
        showSuggestions(shown, literal: -1, lang: lang)
        keepSwipeAlternatives = true
    }

    // MARK: toast

    private var toastWork: DispatchWorkItem?

    private func toast(_ s: String) {
        toastLabel.text = s
        view.bringSubviewToFront(toastLabel)
        UIView.animate(withDuration: 0.15) { self.toastLabel.alpha = 1 }
        toastWork?.cancel()
        let w = DispatchWorkItem { [weak self] in UIView.animate(withDuration: 0.3) { self?.toastLabel.alpha = 0 } }
        toastWork = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8, execute: w)
    }
}
