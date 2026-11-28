import Foundation

/// Settings shared by the app and the keyboard extension (App Group defaults).
/// Mirrors the Android preference screen (ime_preferences.xml).
/// The keyboard can always READ these; it writes only with "Full Access" on.
public final class AppSettings {

    public static let appGroup = "group.com.kurdikeyboard.app"
    public static let shared = AppSettings()

    public let defaults: UserDefaults

    public init(defaults: UserDefaults? = nil) {
        self.defaults = defaults ?? UserDefaults(suiteName: AppSettings.appGroup) ?? .standard
    }

    /// Folder inside the App Group container (clipboard history, ready sentences, user history,
    /// background photo). Falls back to the extension's own Documents when the group is missing.
    public static var containerURL: URL {
        let base = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup)
            ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("storage", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    // MARK: keys (same names as on Android so exported values are recognisable)
    public enum Key {
        public static let theme = "pref_list_theme_selector"
        public static let themeChangedAt = "theme_changed_at"
        public static let fontSize = "prefseekbarfont"               // percent, 100 = normal
        public static let keyboardHeight = "prefseekbarsizeH"         // percent, 100 = normal
        public static let showPreview = "prefnotshowpreview"          // key preview bubble on press
        public static let popupStyle = "prefpopupstyle"               // PressEffect style id
        public static let previewGap = "prefpreviewgap"
        public static let photoBackground = "prefimagefrbackground"   // use background photo
        public static let keyOpacity = "prefseekbaropacitykey"        // percent of key opacity over photo
        public static let hideReadyButton = "preftoolbarsivkeyboard"
        public static let hideSettingsButton = "preftoolbarsivkeyboardsetting"
        public static let prediction = "prefprediction"
        public static let suggestCount = "prefsuggestcount"
        public static let swipe = "prefswipe"
        public static let autoSpace = "prefautospace"
        public static let spaceCursor = "prefspacecursor"
        public static let spaceCursorSpeed = "prefspacecursorspeed"
        public static let spaceLang = "prefspacelang"
        public static let spaceHoldMs = "prefspaceholdms"
        public static let langPersian = "preflanguage_farsi"
        public static let langKurdish = "preflanguage_kurdi"
        public static let kurdishExtended = "preflanguage_kurdi_extend"
        public static let kurdishJoinVav = "preflanguage_kurdi_vabouve"
        public static let doubleTapPersian = "preflanguage_farsi_doublecick"
        public static let doubleTapKurdish = "preflanguage_kurdi_doublecick"
        public static let doubleTapMs = "prefseekbartimewordtwofuction"
        public static let vibrate = "prefvibreh"
        public static let vibrateStrength = "prefseekbarvibrate"
        public static let sound = "prefsound"
        public static let soundVolume = "prefseekbarsound"
        public static let clipboardFont = "prefseekbarfontclipbooard"
        public static let readyFont = "prefseekbarfontreadysentences"
        public static let lastLanguage = "last_language"              // "kr" | "fa" | "en"
        public static let guideShown = "guide_shown"
    }

    private func bool(_ k: String, _ def: Bool) -> Bool { defaults.object(forKey: k) == nil ? def : defaults.bool(forKey: k) }
    private func int(_ k: String, _ def: Int) -> Int { defaults.object(forKey: k) == nil ? def : defaults.integer(forKey: k) }
    private func string(_ k: String, _ def: String) -> String { defaults.string(forKey: k) ?? def }

    public var themeId: String {
        get { string(Key.theme, KeyboardThemeDefaults.defaultId) }
        set { defaults.set(newValue, forKey: Key.theme); defaults.set(Date().timeIntervalSince1970, forKey: Key.themeChangedAt) }
    }
    /// when the app last chose a theme (the keyboard compares it with a theme picked inside the keyboard)
    public var themeChangedAt: Double { defaults.double(forKey: Key.themeChangedAt) }
    public var fontSizePercent: Int { get { int(Key.fontSize, 100) } set { defaults.set(newValue, forKey: Key.fontSize) } }
    public var keyboardHeightPercent: Int { get { int(Key.keyboardHeight, 100) } set { defaults.set(newValue, forKey: Key.keyboardHeight) } }
    public var showPreview: Bool { get { bool(Key.showPreview, true) } set { defaults.set(newValue, forKey: Key.showPreview) } }
    public var popupStyle: String { get { string(Key.popupStyle, "auto") } set { defaults.set(newValue, forKey: Key.popupStyle) } }
    public var previewGap: Bool { get { bool(Key.previewGap, false) } set { defaults.set(newValue, forKey: Key.previewGap) } }
    public var photoBackground: Bool { get { bool(Key.photoBackground, false) } set { defaults.set(newValue, forKey: Key.photoBackground) } }
    public var keyOpacityPercent: Int { get { int(Key.keyOpacity, 100) } set { defaults.set(newValue, forKey: Key.keyOpacity) } }
    public var hideReadyButton: Bool { get { bool(Key.hideReadyButton, false) } set { defaults.set(newValue, forKey: Key.hideReadyButton) } }
    public var hideSettingsButton: Bool { get { bool(Key.hideSettingsButton, false) } set { defaults.set(newValue, forKey: Key.hideSettingsButton) } }
    public var prediction: Bool { get { bool(Key.prediction, true) } set { defaults.set(newValue, forKey: Key.prediction) } }
    public var suggestCount: Int { get { int(Key.suggestCount, 4) } set { defaults.set(newValue, forKey: Key.suggestCount) } }
    public var swipe: Bool { get { bool(Key.swipe, true) } set { defaults.set(newValue, forKey: Key.swipe) } }
    public var autoSpace: Bool { get { bool(Key.autoSpace, true) } set { defaults.set(newValue, forKey: Key.autoSpace) } }
    public var spaceCursor: Bool { get { bool(Key.spaceCursor, true) } set { defaults.set(newValue, forKey: Key.spaceCursor) } }
    public var spaceCursorSpeed: Int { get { int(Key.spaceCursorSpeed, 5) } set { defaults.set(newValue, forKey: Key.spaceCursorSpeed) } }
    public var spaceLang: Bool { get { bool(Key.spaceLang, true) } set { defaults.set(newValue, forKey: Key.spaceLang) } }
    public var spaceHoldMs: Int { get { int(Key.spaceHoldMs, 450) } set { defaults.set(newValue, forKey: Key.spaceHoldMs) } }
    public var langPersian: Bool { get { bool(Key.langPersian, true) } set { defaults.set(newValue, forKey: Key.langPersian) } }
    public var langKurdish: Bool { get { bool(Key.langKurdish, true) } set { defaults.set(newValue, forKey: Key.langKurdish) } }
    public var kurdishExtended: Bool { get { bool(Key.kurdishExtended, false) } set { defaults.set(newValue, forKey: Key.kurdishExtended) } }
    public var kurdishJoinVav: Bool { get { bool(Key.kurdishJoinVav, false) } set { defaults.set(newValue, forKey: Key.kurdishJoinVav) } }
    public var doubleTapPersian: Bool { get { bool(Key.doubleTapPersian, true) } set { defaults.set(newValue, forKey: Key.doubleTapPersian) } }
    public var doubleTapKurdish: Bool { get { bool(Key.doubleTapKurdish, true) } set { defaults.set(newValue, forKey: Key.doubleTapKurdish) } }
    public var doubleTapMs: Int { get { int(Key.doubleTapMs, 300) } set { defaults.set(newValue, forKey: Key.doubleTapMs) } }
    public var vibrate: Bool { get { bool(Key.vibrate, true) } set { defaults.set(newValue, forKey: Key.vibrate) } }
    public var vibrateStrength: Int { get { int(Key.vibrateStrength, 50) } set { defaults.set(newValue, forKey: Key.vibrateStrength) } }
    public var sound: Bool { get { bool(Key.sound, true) } set { defaults.set(newValue, forKey: Key.sound) } }
    public var soundVolume: Int { get { int(Key.soundVolume, 50) } set { defaults.set(newValue, forKey: Key.soundVolume) } }
    public var clipboardFont: Int { get { int(Key.clipboardFont, 72) } set { defaults.set(newValue, forKey: Key.clipboardFont) } }
    public var readyFont: Int { get { int(Key.readyFont, 72) } set { defaults.set(newValue, forKey: Key.readyFont) } }
    public var lastLanguage: String { get { string(Key.lastLanguage, "kr") } set { defaults.set(newValue, forKey: Key.lastLanguage) } }
    public var guideShown: Bool { get { bool(Key.guideShown, false) } set { defaults.set(newValue, forKey: Key.guideShown) } }

    /// URL of the user's background photo (written by the app, read by the keyboard).
    public static var backgroundPhotoURL: URL { containerURL.appendingPathComponent("background.jpg") }

    /// Posted (Darwin notification) by the app when settings change, so an open keyboard refreshes.
    public static let changedNotification = "com.kurdikeyboard.settingsChanged"
    public static func notifyChanged() {
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                             CFNotificationName(changedNotification as CFString), nil, nil, true)
    }
}

/// Kept apart so AppSettings compiles even before the theme files are in place.
public enum KeyboardThemeDefaults {
    public static let defaultId = "light"
}
