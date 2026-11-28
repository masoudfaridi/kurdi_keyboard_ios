# Kurdi Keyboard for iOS — architecture and contracts

Port of the Android keyboard in `D:\backupkeyboard\keyboard` (package `com.kurdikeyboard`).
Swift 5.9, iOS 15+, UIKit for the keyboard extension, SwiftUI for the container app.
Project is generated with XcodeGen (`project.yml`). There is no Mac here, so code cannot be
compiled locally — write it carefully, avoid APIs newer than iOS 15 (or guard with `#available`).

## Targets / folders

| Folder | Target | Content |
|---|---|---|
| `Shared/` | app **and** keyboard | settings, stores, themes, painters (must be `APPLICATION_EXTENSION_API_ONLY` safe: no `UIApplication.shared`) |
| `Keyboard/` | keyboard extension | `KeyboardViewController`, key view, layouts, prediction, panels |
| `App/` | container app | SwiftUI: guide, theme picker, settings, ready sentences, clipboard |
| `Tests/` | unit tests | prediction tests |

Files in `Keyboard/Resources/**` are bundled flat: load with `Bundle.main.url(forResource: "ckb", withExtension: "dict")`
(or a `Bundle` passed in, for tests).

## Units and drawing
* 1 iOS point ≈ 1 Android dp. Everything ported keeps the Java `d` (density) parameter; callers pass `d = 1`.
* Colors stay as Android ARGB `UInt32` (`0xAARRGGBB`) — `typealias ARGB = UInt32`, helpers in `Shared/Theme/Color+ARGB.swift`.
* Drawing is Core Graphics into a `CGContext` whose origin is top-left, y down (UIKit `draw(_:)`), same as Android Canvas.
  For text use `UIGraphicsPushContext(ctx)` + `NSAttributedString.draw(...)`.

## Contract: themes (`Shared/Theme/`)
```swift
public typealias ARGB = UInt32
extension UIColor { convenience init(argb: ARGB) }

public final class KeyboardTheme {             // port of KeyboardTheme.java, same field names
    public let id: String, name: String        // name in Persian
    public let bg, key, keyPressed, fn, fnPressed, text, hint, accent, onAccent, shadow, stroke: ARGB
    public let radiusDp: CGFloat
    public let borderless: Bool
    public let pro: Pro?                       // KeyboardTheme.Pro port
    public var isDark: Bool { get }
    public var isPro: Bool { get }
}
public enum ThemeCatalog {
    public static let defaultId: String        // "light"
    public static var all: [KeyboardTheme]     // catalogue order (plain first, then pro)
    public static func forId(_ id: String?) -> KeyboardTheme   // understands old 2017 ids, falls back to default
}
public enum KeyKind { case letter, function, enter }

public enum KeyPainter {                       // what the keyboard view calls; covers plain AND pro themes
    /// whole keyboard background (plain color or pro gradient/artwork). Not called when a photo background is used.
    public static func drawBackground(_ c: CGContext, theme: KeyboardTheme, size: CGSize, d: CGFloat)
    /// one key. `rect` is already inset. `center` = key centre as fractions (0...1) of the keyboard size (rainbow tint).
    /// `photo` = a photo background is shown (no shadows). `keyAlpha` 0...255.
    /// Returns the vertical label offset to apply (pro 3D keys move the label).
    @discardableResult
    public static func drawKey(_ c: CGContext, rect: CGRect, theme: KeyboardTheme, kind: KeyKind, pressed: Bool,
                               center: CGPoint, photo: Bool, keyAlpha: Int, d: CGFloat) -> CGFloat
    public static func labelColor(_ theme: KeyboardTheme, kind: KeyKind) -> UIColor
    public static func labelGlowRadius(_ theme: KeyboardTheme) -> CGFloat   // 0 = none (pro labelGlow)
}
public enum ProPainter { /* full port of ProPainter.java, used by KeyPainter */ }

public enum PressEffect {                      // port of PressEffect.java: key preview bubble + long-press menu
    public struct Style { public let id: String; public let name: String }   // name in Persian
    public static var styles: [Style]
    public static func resolve(_ style: String, theme: KeyboardTheme) -> String
    public static func bubbleMargin(...)       // same as Java margin()/minGapDp()
    public static func drawBubble(_ c: CGContext, style: String, theme: KeyboardTheme, bubble: CGRect, key: CGRect,
                                  text: String, time: TimeInterval, d: CGFloat)     // `time` since press, for animations
    public struct MenuItem { public let label: String; public let code: Int }
    public static func drawMenu(_ c: CGContext, style: String, theme: KeyboardTheme, panel: CGRect, items: [MenuItem],
                                itemRects: [CGRect], selected: Int, key: CGRect, time: TimeInterval, d: CGFloat)
    public static func isAnimated(_ style: String) -> Bool
}
public enum ThemePreview {
    /// small picture of a keyboard (3 rows of keys + space row) in this theme, for the theme picker
    public static func image(theme: KeyboardTheme, size: CGSize, scale: CGFloat) -> UIImage
}
```

## Contract: layouts (`Keyboard/Layout/`)
```swift
public struct KeyDef: Codable {
    public let codes: [Int]          // Android android:codes (codes[1] = double-tap alternative)
    public let label: String?        // keyLabel
    public let icon: String?         // Android drawable name without "@drawable/" (e.g. "delete_black")
    public let width: CGFloat        // fraction of keyboard width (0...1)
    public let gapBefore: CGFloat    // horizontal gap before the key, fraction of keyboard width
    public let repeatable: Bool
    public let popupLayout: String?  // id of the popup layout (android:popupKeyboard), if any
    public let popupCharacters: String?
}
public struct RowDef: Codable { public let height: CGFloat; public let keys: [KeyDef] }   // height: fraction of the base key height (letters row = 1)
public struct LayoutDef: Codable { public let id: String; public let rows: [RowDef] }
public enum LayoutStore { public static func layout(_ id: String) -> LayoutDef? }   // id = Android xml file name, e.g. "qwerty_kr_2"
```
Data in `Keyboard/Resources/layouts.json`, generated from the Android XML by `tools/convert_layouts.py`.

## Contract: prediction (`Keyboard/Prediction/`)
Same class names and behaviour as `com.kurdikeyboard.predict.*` (PredictionEngine, WordDictionary,
UserHistory, TextNormalizer, SwipeDecoder). UserHistory persists to a file URL under `AppSettings.containerURL`.

## Shared stores (`Shared/Store/`) — already written
`AppSettings` (App Group UserDefaults, Android pref names), `ReadySentenceStore`, `ClipStore`.

## iOS limits vs Android (by design)
* Clipboard: captured only while the keyboard is open (no background watcher).
* Haptics/sound, clipboard, contacts, writing shared files need **Full Access** (`hasFullAccess`).
* Popups must stay inside the keyboard view's bounds (the view is made taller while a popup is shown).
* Screens that Android opened as Activities from the keyboard (contacts, ready sentences editor) are in-keyboard panels.
