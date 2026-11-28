import Foundation

/// Key codes used in the layouts (same numbers as Android: Keyboard.KEYCODE_* and KKeyboardView.KEYCODE_*).
enum KeyCode {
    static let shift = -1
    static let modeChange = -2           // ?123 / ABC
    static let cancel = -3               // emoji (Android: KEYCODE_CANCEL → toggle emoji)
    static let delete = -5
    static let options = -100            // settings
    static let languageSwitch = -101
    static let shiftLock = -105
    static let selectAll = -111
    static let copy = -112
    static let cursorBack = -113
    static let cursorForward = -114
    static let cut = -115
    static let paste = -116
    static let symbolsSwitch = -117
    static let tatweel3 = -118
    static let tatweel5 = -119
    static let tatweel10 = -120
    static let tatweel15 = -121
    static let tatweel20 = -122
    static let wwwCom = -123
    static let symbolsPage1 = -124       // ... page 13 = -136
    static let symbolsPage13 = -136
    static let longGeh = -137
    static let longKeh = -138
    static let longDeh = -139
    static let longReh = -140
    static let longZeh = -141
    static let longTeh = -142
    static let longAlef = -143
    static let longLam = -144
    static let longHeh = -145
    static let longAyn = -146
    static let longFeh = -147
    static let longYeh = -148
    static let longSad = -149
    static let clipboard = -150          // clipboard history panel
    static let contacts = -151
    static let readySentences = -152
    static let numbersGotoSymbols = -153
    static let longVeh = -154
    static let symbolsNumbersPage = -155
    static let longVehKurdish = -156
    static let emoji = -157
    static let multiChange = -158        // key that remembers the last chosen tool (copy/paste/clipboard/notes/emoji)
    static let backToLetters = -170
    static let langEn = -171
    static let langFa = -172
    static let langKr = -173
    static let toggleTopRow = -174
    static let themePicker = -175        // iOS: theme panel inside the keyboard
    static let legacyToolsToggle = -999999

    static let space = 32
    static let enter = 10
    static let zwnj = 0x200C             // half space
}
