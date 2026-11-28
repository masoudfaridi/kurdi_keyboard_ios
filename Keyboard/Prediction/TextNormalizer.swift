import Foundation

/// Folds spelling variants so that what the user types on the keyboard can be matched
/// against dictionary words. The folded form ("key") is only used for matching; the
/// dictionary spelling is what gets inserted.
///
/// Port of `com.kurdikeyboard.predict.TextNormalizer`. Java works on UTF-16 `char`s, so every
/// character-level function here works on UTF-16 code units (`UInt16`), and string-level
/// functions iterate `String.utf16`. This keeps lengths / indices identical to Android.
public enum TextNormalizer {

    public static let ZWNJ: UInt16 = 0x200C

    // MARK: - keys

    /// Matching key for a word or a prefix.
    public static func key(_ s: String?) -> String {
        guard let s = s, !s.isEmpty else { return "" }
        return String(decoding: keyUnits(Array(s.utf16)), as: UTF16.self)
    }

    /// Matching key as UTF-16 code units (what the dictionary stores and compares).
    public static func keyUnits(of s: String?) -> [UInt16] {
        guard let s = s, !s.isEmpty else { return [] }
        return keyUnits(Array(s.utf16))
    }

    /// Matching key of a UTF-16 sequence.
    public static func keyUnits(_ u: [UInt16]) -> [UInt16] {
        let n = u.count
        var out = [UInt16]()
        out.reserveCapacity(n)
        var i = 0
        while i < n {
            let c = u[i]
            let next: UInt16 = i + 1 < n ? u[i + 1] : 0
            // Kurdish letters typed as base letter + combining mark (the keyboard's
            // "fix for non-joining Kurdish letters" setting)
            if c == 0x0644 && next == 0x0658 { out.append(0x06B5); i += 2; continue } // ل + ٘ -> ڵ
            if c == 0x06CC && next == 0x065A { out.append(0x06CE); i += 2; continue } // ی + ٚ -> ێ
            if c == 0x0648 && next == 0x065A { out.append(0x06C6); i += 2; continue } // و + ٚ -> ۆ
            switch c {
            case 0x064A, 0x0649, 0x06D0:         out.append(0x06CC) // ي ى ې -> ی
            case 0x0643, 0x06AA:                 out.append(0x06A9) // ك ڪ -> ک
            case 0x06D5, 0x06BE, 0x06C1:         out.append(0x0647) // ە ھ ہ -> ه
            case 0x0622, 0x0623, 0x0625, 0x0671: out.append(0x0627) // آ أ إ ٱ -> ا
            case 0x0624:                         out.append(0x0648) // ؤ -> و
            case 0x0629:                         out.append(0x0647) // ة -> ه
            case 0x06C7, 0x06CA:                 out.append(0x06C6) // ۇ ۊ -> ۆ
            case 0x200C, 0x200D, 0x0640:         break              // zwnj, zwj, tatweel
            case 0x2019, 0x02BC:                 out.append(0x0027) // ’ ʼ -> '
            default:
                let harakat = (c >= 0x064B && c <= 0x065F) || c == 0x0670
                if !harakat { out.append(toLowerUnit(c)) }
            }
            i += 1
        }
        return out
    }

    /// Java `Character.toLowerCase(char)`: simple, per-code-unit lower-case mapping.
    @inline(__always)
    static func toLowerUnit(_ c: UInt16) -> UInt16 {
        if c < 0x80 { return (c >= 0x41 && c <= 0x5A) ? c + 32 : c }
        if c >= 0x0590 && c <= 0x08FF { return c }          // Hebrew/Arabic/Syriac/...: caseless (fast path)
        if c >= 0xD800 && c <= 0xDFFF { return c }          // lone surrogate: unchanged, like Java
        guard let sc = Unicode.Scalar(UInt32(c)) else { return c }
        let p = sc.properties
        guard p.changesWhenLowercased else { return c }
        // the full mapping differs from the simple one only for U+0130 ("i̇"), whose first scalar is 'i'
        guard let first = p.lowercaseMapping.unicodeScalars.first, first.value <= 0xFFFF else { return c }
        return UInt16(first.value)
    }

    // MARK: - character classes

    public static func isArabicScript(_ c: UInt16) -> Bool {
        return (c >= 0x0600 && c <= 0x06FF) || (c >= 0x0750 && c <= 0x077F)
            || (c >= 0xFB50 && c <= 0xFDFF) || (c >= 0xFE70 && c <= 0xFEFF)
    }

    /// Characters that may appear inside a word (letters, apostrophe, ZWNJ, marks).
    /// Works on a UTF-16 code unit like Java: surrogate halves are never word characters.
    public static func isWordChar(_ c: UInt16) -> Bool {
        if c == ZWNJ || c == 0x200D || c == 0x0027 || c == 0x2019 || c == 0x0640 { return true }
        guard let sc = Unicode.Scalar(UInt32(c)) else { return false }
        switch sc.properties.generalCategory {
        case .uppercaseLetter, .lowercaseLetter, .titlecaseLetter, .modifierLetter, .otherLetter,
             .nonspacingMark, .spacingMark:
            return true
        default:
            return false
        }
    }

    /// Letters of Kurdish that do not exist in Persian: if a word has one, it is Kurdish.
    public static func hasKurdishOnlyLetter(_ s: String) -> Bool {
        for c in s.utf16 {
            switch c {
            case 0x06B5, 0x0695, 0x06CE, 0x06C6, 0x06D5,   // ڵ ڕ ێ ۆ ە
                 0x06A4, 0x06CA, 0x0658, 0x065A:           // ڤ ۊ ٘ ٚ
                return true
            default:
                continue
            }
        }
        return false
    }

    public static func hasLatinLetter(_ s: String) -> Bool {
        for c in s.utf16 where (c >= 0x61 && c <= 0x7A) || (c >= 0x41 && c <= 0x5A) {
            return true
        }
        return false
    }

    /// First UTF-16 unit upper-cased (Java `substring(0,1).toUpperCase(ROOT) + substring(1)`).
    public static func capitalize(_ w: String) -> String {
        guard let first = w.unicodeScalars.first else { return w }
        // Java would upper-case a lone high surrogate, i.e. leave it unchanged
        if first.value > 0xFFFF { return w }
        let rest = w.unicodeScalars.dropFirst()
        return String(first).uppercased() + String(String.UnicodeScalarView(rest))
    }
}
