import Foundation
import Combine

/// Observable mirror of `AppSettings` for SwiftUI.
/// Every change is written straight through to the App Group defaults and the keyboard
/// is told about it with `AppSettings.notifyChanged()`.
final class SettingsModel: ObservableObject {

    static let shared = SettingsModel()

    /// true while values are being re-read from AppSettings (no write-back then)
    private var loading = false

    // MARK: look
    @Published var themeId: String { didSet { write(oldValue, themeId) { $0.themeId = themeId } } }
    @Published var fontSizePercent: Int { didSet { write(oldValue, fontSizePercent) { $0.fontSizePercent = fontSizePercent } } }
    @Published var keyboardHeightPercent: Int { didSet { write(oldValue, keyboardHeightPercent) { $0.keyboardHeightPercent = keyboardHeightPercent } } }
    @Published var showPreview: Bool { didSet { write(oldValue, showPreview) { $0.showPreview = showPreview } } }
    @Published var popupStyle: String { didSet { write(oldValue, popupStyle) { $0.popupStyle = popupStyle } } }
    @Published var previewGap: Bool { didSet { write(oldValue, previewGap) { $0.previewGap = previewGap } } }

    // MARK: background photo
    @Published var photoBackground: Bool { didSet { write(oldValue, photoBackground) { $0.photoBackground = photoBackground } } }
    @Published var keyOpacityPercent: Int { didSet { write(oldValue, keyOpacityPercent) { $0.keyOpacityPercent = keyOpacityPercent } } }

    // MARK: toolbar
    @Published var hideReadyButton: Bool { didSet { write(oldValue, hideReadyButton) { $0.hideReadyButton = hideReadyButton } } }
    @Published var hideSettingsButton: Bool { didSet { write(oldValue, hideSettingsButton) { $0.hideSettingsButton = hideSettingsButton } } }

    // MARK: prediction
    @Published var prediction: Bool { didSet { write(oldValue, prediction) { $0.prediction = prediction } } }
    @Published var suggestCount: Int { didSet { write(oldValue, suggestCount) { $0.suggestCount = suggestCount } } }
    @Published var swipe: Bool { didSet { write(oldValue, swipe) { $0.swipe = swipe } } }
    @Published var autoSpace: Bool { didSet { write(oldValue, autoSpace) { $0.autoSpace = autoSpace } } }

    // MARK: space bar
    @Published var spaceCursor: Bool { didSet { write(oldValue, spaceCursor) { $0.spaceCursor = spaceCursor } } }
    @Published var spaceCursorSpeed: Int { didSet { write(oldValue, spaceCursorSpeed) { $0.spaceCursorSpeed = spaceCursorSpeed } } }
    @Published var spaceLang: Bool { didSet { write(oldValue, spaceLang) { $0.spaceLang = spaceLang } } }
    @Published var spaceHoldMs: Int { didSet { write(oldValue, spaceHoldMs) { $0.spaceHoldMs = spaceHoldMs } } }

    // MARK: languages
    @Published var langPersian: Bool { didSet { write(oldValue, langPersian) { $0.langPersian = langPersian } } }
    @Published var langKurdish: Bool { didSet { write(oldValue, langKurdish) { $0.langKurdish = langKurdish } } }
    @Published var kurdishExtended: Bool { didSet { write(oldValue, kurdishExtended) { $0.kurdishExtended = kurdishExtended } } }
    @Published var kurdishJoinVav: Bool { didSet { write(oldValue, kurdishJoinVav) { $0.kurdishJoinVav = kurdishJoinVav } } }
    @Published var doubleTapPersian: Bool { didSet { write(oldValue, doubleTapPersian) { $0.doubleTapPersian = doubleTapPersian } } }
    @Published var doubleTapKurdish: Bool { didSet { write(oldValue, doubleTapKurdish) { $0.doubleTapKurdish = doubleTapKurdish } } }
    @Published var doubleTapMs: Int { didSet { write(oldValue, doubleTapMs) { $0.doubleTapMs = doubleTapMs } } }

    // MARK: feedback
    @Published var vibrate: Bool { didSet { write(oldValue, vibrate) { $0.vibrate = vibrate } } }
    @Published var vibrateStrength: Int { didSet { write(oldValue, vibrateStrength) { $0.vibrateStrength = vibrateStrength } } }
    @Published var sound: Bool { didSet { write(oldValue, sound) { $0.sound = sound } } }
    @Published var soundVolume: Int { didSet { write(oldValue, soundVolume) { $0.soundVolume = soundVolume } } }

    // MARK: panels
    @Published var clipboardFont: Int { didSet { write(oldValue, clipboardFont) { $0.clipboardFont = clipboardFont } } }
    @Published var readyFont: Int { didSet { write(oldValue, readyFont) { $0.readyFont = readyFont } } }

    init() {
        let s = AppSettings.shared
        themeId = s.themeId
        fontSizePercent = s.fontSizePercent
        keyboardHeightPercent = s.keyboardHeightPercent
        showPreview = s.showPreview
        popupStyle = s.popupStyle
        previewGap = s.previewGap
        photoBackground = s.photoBackground
        keyOpacityPercent = s.keyOpacityPercent
        hideReadyButton = s.hideReadyButton
        hideSettingsButton = s.hideSettingsButton
        prediction = s.prediction
        suggestCount = s.suggestCount
        swipe = s.swipe
        autoSpace = s.autoSpace
        spaceCursor = s.spaceCursor
        spaceCursorSpeed = s.spaceCursorSpeed
        spaceLang = s.spaceLang
        spaceHoldMs = s.spaceHoldMs
        langPersian = s.langPersian
        langKurdish = s.langKurdish
        kurdishExtended = s.kurdishExtended
        kurdishJoinVav = s.kurdishJoinVav
        doubleTapPersian = s.doubleTapPersian
        doubleTapKurdish = s.doubleTapKurdish
        doubleTapMs = s.doubleTapMs
        vibrate = s.vibrate
        vibrateStrength = s.vibrateStrength
        sound = s.sound
        soundVolume = s.soundVolume
        clipboardFont = s.clipboardFont
        readyFont = s.readyFont
    }

    /// Re-read everything (the keyboard may have written values while the app was in the background).
    func reload() {
        loading = true
        defer { loading = false }
        let s = AppSettings.shared
        themeId = s.themeId
        fontSizePercent = s.fontSizePercent
        keyboardHeightPercent = s.keyboardHeightPercent
        showPreview = s.showPreview
        popupStyle = s.popupStyle
        previewGap = s.previewGap
        photoBackground = s.photoBackground
        keyOpacityPercent = s.keyOpacityPercent
        hideReadyButton = s.hideReadyButton
        hideSettingsButton = s.hideSettingsButton
        prediction = s.prediction
        suggestCount = s.suggestCount
        swipe = s.swipe
        autoSpace = s.autoSpace
        spaceCursor = s.spaceCursor
        spaceCursorSpeed = s.spaceCursorSpeed
        spaceLang = s.spaceLang
        spaceHoldMs = s.spaceHoldMs
        langPersian = s.langPersian
        langKurdish = s.langKurdish
        kurdishExtended = s.kurdishExtended
        kurdishJoinVav = s.kurdishJoinVav
        doubleTapPersian = s.doubleTapPersian
        doubleTapKurdish = s.doubleTapKurdish
        doubleTapMs = s.doubleTapMs
        vibrate = s.vibrate
        vibrateStrength = s.vibrateStrength
        sound = s.sound
        soundVolume = s.soundVolume
        clipboardFont = s.clipboardFont
        readyFont = s.readyFont
    }

    /// Saves one value (only when it really changed) and tells an open keyboard.
    private func write<T: Equatable>(_ old: T, _ new: T, _ apply: (AppSettings) -> Void) {
        guard !loading, old != new else { return }
        apply(AppSettings.shared)
        AppSettings.notifyChanged()
    }
}
