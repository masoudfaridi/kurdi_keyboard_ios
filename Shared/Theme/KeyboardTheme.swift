import UIKit

/// Keyboard themes, drawn entirely in code (no images): a palette plus a key style.
/// Port of `KeyboardTheme.java` (same field names, ids, Persian names and colors).
///
/// The 2017 themes were Photoshop bitmaps; a user who had chosen an old theme is moved to the
/// closest new one (`ThemeCatalog.forId` understands the old ids).
public final class KeyboardTheme {

    public let id: String
    public let name: String          // shown in the theme list (Persian)
    public let bg: ARGB              // keyboard + tools row background
    public let key: ARGB             // letter keys
    public let keyPressed: ARGB
    public let fn: ARGB              // function keys (shift, delete, 123, emoji ...)
    public let fnPressed: ARGB
    public let text: ARGB            // labels and icons
    public let hint: ARGB            // small hints (long-press letters, number-row icons)
    public let accent: ARGB          // Enter key, active shift
    public let onAccent: ARGB        // icon on the Enter key
    public let shadow: ARGB          // 0 = no shadow
    public let stroke: ARGB          // 0 = no outline
    public let radiusDp: CGFloat     // key corner radius
    public let borderless: Bool      // keys without a shape, labels only
    /// extra effects of a "pro" theme (gradients, glow, 3D keys ...); nil for a plain theme
    public let pro: Pro?

    init(id: String, name: String, bg: ARGB, key: ARGB, keyPressed: ARGB, fn: ARGB, fnPressed: ARGB,
         text: ARGB, hint: ARGB, accent: ARGB, onAccent: ARGB, shadow: ARGB, stroke: ARGB,
         radiusDp: CGFloat, borderless: Bool, pro: Pro?) {
        self.id = id
        self.name = name
        self.bg = bg
        self.key = key
        self.keyPressed = keyPressed
        self.fn = fn
        self.fnPressed = fnPressed
        self.text = text
        self.hint = hint
        self.accent = accent
        self.onAccent = onAccent
        self.shadow = shadow
        self.stroke = stroke
        self.radiusDp = radiusDp
        self.borderless = borderless
        self.pro = pro
    }

    public var isDark: Bool {
        if let p = pro { return p.dark }
        return KeyboardTheme.luminance(bg) < 0.5
    }

    public var isPro: Bool { return pro != nil }

    public static func luminance(_ c: ARGB) -> Double {
        return ColorMath.luminance(c)
    }

    // ------------------------------------------------------------------ pro themes

    /// Effects of a pro theme. All drawn in code by `ProPainter`.
    public final class Pro {
        public internal(set) var dark = false
        public internal(set) var bg: [ARGB] = [0]          // background gradient, top to bottom (or diagonal)
        public internal(set) var diagonal = false
        public internal(set) var blobColor: [ARGB] = []     // soft round glows on the background
        public internal(set) var blobX: [CGFloat] = []      // fractions of the size
        public internal(set) var blobY: [CGFloat] = []
        public internal(set) var blobR: [CGFloat] = []
        public internal(set) var stars: ARGB = 0            // color of small sparkles, 0 = none
        public internal(set) var keyTop: ARGB = 0           // key gradient
        public internal(set) var keyBottom: ARGB = 0
        public internal(set) var fnTop: ARGB = 0            // function keys gradient
        public internal(set) var fnBottom: ARGB = 0
        public internal(set) var edge: ARGB = 0             // 3D: the side of the key under it, 0 = flat
        public internal(set) var line: ARGB = 0             // outline color, 0 = none
        public internal(set) var lineDp: CGFloat = 0
        public internal(set) var glow: ARGB = 0             // neon glow of outline and edge, 0 = none
        public internal(set) var glowDp: CGFloat = 0
        public internal(set) var rainbow = false            // outlines change color across the keyboard
        public internal(set) var labelGlow = false          // labels glow
        public internal(set) var sheen: ARGB = 0            // light reflection on the upper half, 0 = none
        public internal(set) var shape: Int = 0             // ProPainter.SHAPE_*
        public internal(set) var cut: CGFloat = 0           // size of the corner cut (fraction), 0 = shape's own
        public internal(set) var keycap = false             // mechanical keycap: body and raised top face
        public internal(set) var glass = false              // glass highlight and rim
        public internal(set) var plate: ARGB = 1            // backing plate under see-through keys (1 = AUTO)
        public internal(set) var fx: Int = 0                // ProPainter.FX_*
        public internal(set) var fxColor: ARGB = 0
        public internal(set) var art: Int = 0               // ProPainter.ART_*
        public internal(set) var artColor: ARGB = 0
        public internal(set) var artColor2: ARGB = 0

        static let AUTO: ARGB = 1 // plate: decided in done() (a real color always has alpha)

        public init() {}
    }
}

/// The theme catalogue (port of the static part of KeyboardTheme.java).
public enum ThemeCatalog {

    public static let defaultId = "light"

    private static let store: (list: [KeyboardTheme], map: [String: KeyboardTheme]) = {
        let b = Builder()
        b.buildPlain()
        b.buildPro()
        return (b.list, b.map)
    }()

    /// All themes, in the order of the theme list (plain first, then pro).
    public static var all: [KeyboardTheme] { return store.list }

    /// Themes of one section of the theme list: light or dark.
    public static func section(dark: Bool) -> [KeyboardTheme] {
        return store.list.filter { !$0.isPro && $0.isDark == dark }
    }

    /// Themes of one section of the "pro" theme list: the newest ("future", ids fx_*) first.
    public static func proSection(dark: Bool) -> [KeyboardTheme] {
        let pro = store.list.filter { $0.isPro && $0.isDark == dark }
        return pro.filter { $0.id.hasPrefix("fx_") } + pro.filter { !$0.id.hasPrefix("fx_") }
    }

    /// The theme for a stored preference value; old (2017) theme ids map to the closest new theme.
    public static func forId(_ id: String?) -> KeyboardTheme {
        if let id = id, let t = store.map[id] { return t }
        if let t = store.map[legacy(id)] { return t }
        return store.map[defaultId] ?? store.list[0]
    }

    static func legacy(_ id: String?) -> String {
        guard let id = id else { return defaultId }
        switch id {
        case "35": return "light"
        case "36": return "dark"
        case "1", "1x", "1xx", "4", "23": return "classic"
        case "2", "2x", "2xx": return "glass"
        case "3", "3x", "3xx", "12", "13": return "rose"
        case "5", "5x", "5xx", "9x", "9xx": return "teal"
        case "6", "6x", "6xx": return "ice"
        case "7", "7x", "7xx": return "wood"
        case "8", "8x", "8xx": return "ocean"
        case "10", "10x", "10xx": return "chocolate"
        case "11", "11x", "11xx": return "paper"
        case "14", "15": return "candy"
        case "16": return "purple"
        case "17", "18": return "diamond"
        case "19": return "paper"
        case "20": return "noir"
        case "21": return "graphite"
        case "22": return "candy"
        case "24", "25", "26", "27", "28": return "light"
        case "29", "30", "31", "32", "33", "34": return "dark"
        default: return defaultId
        }
    }

    // ------------------------------------------------------------------ builder

    fileprivate final class Builder {
        var list: [KeyboardTheme] = []
        var map: [String: KeyboardTheme] = [:]

        func put(_ t: KeyboardTheme) {
            if let i = list.firstIndex(where: { $0.id == t.id }) { list[i] = t } else { list.append(t) }
            map[t.id] = t
        }

        func add(_ id: String, _ name: String, _ bg: ARGB, _ key: ARGB, _ keyPressed: ARGB, _ fn: ARGB,
                 _ fnPressed: ARGB, _ text: ARGB, _ hint: ARGB, _ accent: ARGB, _ onAccent: ARGB,
                 _ shadow: ARGB, _ stroke: ARGB, _ radius: CGFloat, _ borderless: Bool) {
            put(KeyboardTheme(id: id, name: name, bg: bg, key: key, keyPressed: keyPressed, fn: fn,
                              fnPressed: fnPressed, text: text, hint: hint, accent: accent, onAccent: onAccent,
                              shadow: shadow, stroke: stroke, radiusDp: radius, borderless: borderless, pro: nil))
        }

        fileprivate func pro(_ id: String, _ name: String, _ dark: Bool) -> P {
            return P(self, id, name, dark)
        }

        func buildPlain() {
            let b = self
            let W: ARGB = 0xFFFFFFFF
            // ---------------------------------------------------------------- light (24), then dark (24)
            //   id            name                 bg          key         pressed     fn          fnPressed   text        hint        accent      onAccent  shadow      stroke      r    borderless
        b.add("light",      "روشن",              0xFFE6EAF0, 0xFFFFFFFF, 0xFFD6DEE8, 0xFFCED6E0, 0xFFB9C3CF, 0xFF1A2433, 0xFF7B8594, 0xFF2F6FED, W, 0xFFB4BDC8, 0,          7,   false)
        b.add("classic",    "کلاسیک خاکستری",    0xFFC9CDD3, 0xFFF7F8F9, 0xFFDDE1E6, 0xFFAEB4BC, 0xFF9AA1AA, 0xFF111111, 0xFF5E6670, 0xFF3D7BF7, W, 0xFF8E959E, 0,          5,   false)
        b.add("paper",      "کاغذی",             0xFFF5F5F4, 0xFFFFFFFF, 0xFFE7E5E4, 0xFFE7E5E4, 0xFFD6D3D1, 0xFF1C1917, 0xFF78716C, 0xFF57534E, W, 0xFFD6D3D1, 0,          6,   false)
        b.add("minimal",    "مینیمال",           0xFFFAFAFA, 0xFFFAFAFA, 0xFFE5E7EB, 0xFFFAFAFA, 0xFFE5E7EB, 0xFF111827, 0xFF9CA3AF, 0xFF111827, W, 0,          0,          10,  true)
        b.add("cloud",      "ابری",              0xFFF1F5F9, 0xFFFFFFFF, 0xFFE2E8F0, 0xFFF1F5F9, 0xFFE2E8F0, 0xFF0F172A, 0xFF94A3B8, 0xFF0EA5E9, W, 0,          0xFFCBD5E1, 10,  false)
        b.add("silver",     "نقره‌ای",           0xFFD9DDE3, 0xFFF4F5F7, 0xFFDADDE2, 0xFFC3C8D0, 0xFFAEB4BE, 0xFF1F2937, 0xFF6B7280, 0xFF4B5563, W, 0xFFA1A8B2, 0,          4,   false)
        b.add("sky",        "آسمانی",            0xFFDBEAFE, 0xFFFFFFFF, 0xFFBFDBFE, 0xFFBFDBFE, 0xFF93C5FD, 0xFF1E3A8A, 0xFF5B7BB8, 0xFF2563EB, W, 0xFFA9C4EE, 0,          9,   false)
        b.add("ice",        "یخی",               0xFFE0F2FE, 0xFFFFFFFF, 0xFFE0F2FE, 0xFFBAE6FD, 0xFF93D2F5, 0xFF0C4A6E, 0xFF4B86A8, 0xFF0284C7, W, 0xFFA5D3EE, 0,          8,   false)
        b.add("diamond",    "الماس",             0xFFECFEFF, 0xFFFFFFFF, 0xFFCFFAFE, 0xFFE0F7FA, 0xFFB9EEF4, 0xFF155E75, 0xFF4F8C9C, 0xFF06B6D4, W, 0,          0xFF67E8F9, 8,   false)
        b.add("aqua",       "فیروزه‌ای",         0xFFD5F5F6, 0xFFFFFFFF, 0xFFB9EEF0, 0xFFA5E8EC, 0xFF7FDCE2, 0xFF0E4F55, 0xFF4A8E93, 0xFF0FA3B1, W, 0xFF9ED9DD, 0,          16,  false)
        b.add("teal",       "سبز-آبی",           0xFFCCFBF1, 0xFFFFFFFF, 0xFFDDFBF4, 0xFF99F6E4, 0xFF6EE7D2, 0xFF134E4A, 0xFF3F7F79, 0xFF0D9488, W, 0xFF8EE0CF, 0,          8,   false)
        b.add("mint",       "نعنایی",            0xFFECFDF5, 0xFFFFFFFF, 0xFFD1FAE5, 0xFFA7F3D0, 0xFF7EE6BA, 0xFF064E3B, 0xFF4A8A72, 0xFF10B981, W, 0xFFB5E8D2, 0,          18,  false)
        b.add("sage",       "مریم‌گلی",          0xFFE7EDE4, 0xFFF8FAF6, 0xFFD9E3D3, 0xFFCBD7C4, 0xFFB5C5AC, 0xFF2F3E2A, 0xFF6F8166, 0xFF5E8C4A, W, 0xFFBAC8B2, 0,          8,   false)
        b.add("lemon",      "لیمویی",            0xFFFEF9C3, 0xFFFFFFF5, 0xFFFEF08A, 0xFFFDE68A, 0xFFFCD34D, 0xFF713F12, 0xFFA3862E, 0xFFCA8A04, W, 0xFFEBDD8F, 0,          12,  false)
        b.add("sand",       "طلایی",             0xFFFEF3C7, 0xFFFFFBEB, 0xFFFDE68A, 0xFFFDE68A, 0xFFFCD34D, 0xFF78350F, 0xFFA16A2E, 0xFFD97706, W, 0xFFF1D58A, 0,          8,   false)
        b.add("cream",      "کرم",               0xFFF3EBDD, 0xFFFFFBF3, 0xFFEADFCB, 0xFFE3D5BE, 0xFFD4C2A5, 0xFF4A3B28, 0xFF8C7A62, 0xFFB07D3E, W, 0xFFD6C8B0, 0,          8,   false)
        b.add("peach",      "هلویی",             0xFFFFE4D6, 0xFFFFF7F2, 0xFFFFD5C2, 0xFFFFD0B8, 0xFFFDB797, 0xFF7A2E12, 0xFFB0705A, 0xFFF97316, W, 0xFFF2C0A8, 0,          10,  false)
        b.add("sunset",     "غروب",              0xFFFFEDD5, 0xFFFFFFFF, 0xFFFFE4C7, 0xFFFED7AA, 0xFFFDBA74, 0xFF7C2D12, 0xFFB0603A, 0xFFEA580C, W, 0xFFF5C9A0, 0,          8,   false)
        b.add("coral",      "مرجانی",            0xFFFFE8E3, 0xFFFFFFFF, 0xFFFFD3C9, 0xFFFFC9BC, 0xFFFFAE9C, 0xFF7F1D1D, 0xFFB9655A, 0xFFFF6B57, W, 0xFFF3BDB1, 0,          9,   false)
        b.add("blossom",    "شکوفه",             0xFFFFF1F2, 0xFFFFFFFF, 0xFFFFE4E6, 0xFFFECDD3, 0xFFFDA4AF, 0xFF881337, 0xFFB4637A, 0xFFF43F5E, W, 0xFFF6C3CB, 0,          12,  false)
        b.add("rose",       "صورتی",             0xFFFCE7F3, 0xFFFFFFFF, 0xFFFDF2F8, 0xFFFBCFE8, 0xFFF5A8D1, 0xFF831843, 0xFFB45A8A, 0xFFDB2777, W, 0xFFF3B5D5, 0,          8,   false)
        b.add("candy",      "صورتی فانتزی",      0xFFFDF2F8, 0xFFFBCFE8, 0xFFF9A8D4, 0xFFF9A8D4, 0xFFF472B6, 0xFF9D174D, 0xFFBE5A8C, 0xFFEC4899, W, 0xFFF0A3C8, 0,          20,  false)
        b.add("lavender",   "یاسی",              0xFFF5F3FF, 0xFFFFFFFF, 0xFFEDE9FE, 0xFFDDD6FE, 0xFFC4B5FD, 0xFF3B0764, 0xFF7C6A9C, 0xFF8B5CF6, W, 0xFFD5CCF5, 0,          8,   false)
        b.add("violet",     "بنفشه",             0xFFEDE7F6, 0xFFFFFFFF, 0xFFE1D5F5, 0xFFD1C4E9, 0xFFB39DDB, 0xFF311B92, 0xFF7E6BB0, 0xFF7C4DFF, W, 0xFFC9BCE3, 0,          14,  false)
        // ---------------------------------------------------------------- dark (24)
        b.add("dark",       "تیره",              0xFF15191E, 0xFF2C333C, 0xFF3D4651, 0xFF20262D, 0xFF323A44, 0xFFF2F4F7, 0xFF8E99A8, 0xFF2F6FED, W, 0xFF0B0E11, 0,          7,   false)
        b.add("amoled",     "مشکی مطلق",         0xFF000000, 0xFF161616, 0xFF2A2A2A, 0xFF0D0D0D, 0xFF222222, 0xFFFFFFFF, 0xFF8A8A8A, 0xFF3B82F6, W, 0,          0,          8,   false)
        b.add("graphite",   "خاکستری تیره",      0xFF374151, 0xFF4B5563, 0xFF5B6574, 0xFF3F4753, 0xFF4F5865, 0xFFF9FAFB, 0xFFB0B7C3, 0xFF60A5FA, W, 0xFF222831, 0,          8,   false)
        b.add("slate",      "سنگی",              0xFF1C2127, 0xFF2D343C, 0xFF3B444E, 0xFF252B32, 0xFF333B44, 0xFFE5E9EE, 0xFF8B96A3, 0xFF14B8A6, W, 0xFF0E1114, 0,          10,  false)
        b.add("midnight",   "شب آبی",            0xFF0F172A, 0xFF1E293B, 0xFF334155, 0xFF172033, 0xFF283548, 0xFFE2E8F0, 0xFF8291A8, 0xFF38BDF8, 0xFF0F172A, 0xFF060B16, 0, 8, false)
        b.add("navy",       "سرمه‌ای",           0xFF0A1931, 0xFF152A4A, 0xFF1E3A64, 0xFF0F213D, 0xFF1A3158, 0xFFE8EEF8, 0xFF8DA2C4, 0xFF4F8CFF, W, 0xFF050D1C, 0,          8,   false)
        b.add("glass",      "شیشه‌ای",           0xFF1E3A5F, 0x33FFFFFF, 0x55FFFFFF, 0x1FFFFFFF, 0x40FFFFFF, 0xFFFFFFFF, 0xB3FFFFFF, 0xFF60A5FA, W, 0,          0x4DFFFFFF, 9,   false)
        b.add("ocean",      "اقیانوس",           0xFF0B3954, 0xFF145374, 0xFF1D6B94, 0xFF0E4565, 0xFF185C82, 0xFFE6F4FA, 0xFF8FC1D9, 0xFF00B4D8, W, 0xFF062638, 0,          8,   false)
        b.add("aurora",     "شفق قطبی",          0xFF0B1D2A, 0xFF12313F, 0xFF1A4252, 0xFF0E2633, 0xFF163746, 0xFFE0FBF6, 0xFF7FC8C0, 0xFF5EEAD4, 0xFF0B1D2A, 0xFF06121A, 0, 12, false)
        b.add("neon",       "نئون",              0xFF0A0A12, 0xFF141420, 0xFF23233A, 0xFF0F0F18, 0xFF1C1C2C, 0xFFE0FFFF, 0xFF6FD6E0, 0xFF00E5F0, 0xFF0A0A12, 0, 0x6600F0FF, 8, false)
        b.add("forest",     "جنگل",              0xFF052E16, 0xFF14532D, 0xFF1C6B3B, 0xFF0F3F22, 0xFF185C33, 0xFFDCFCE7, 0xFF86C79C, 0xFF22C55E, 0xFF052E16, 0xFF021A0C, 0, 8, false)
        b.add("emerald",    "زمردی",             0xFF022C22, 0xFF064E3B, 0xFF065F46, 0xFF053B2E, 0xFF06513F, 0xFFD1FAE5, 0xFF7CC4A8, 0xFF34D399, 0xFF022C22, 0xFF01170F, 0, 14, false)
        b.add("olive",      "زیتونی",            0xFF1F2416, 0xFF343C25, 0xFF434D30, 0xFF293020, 0xFF384129, 0xFFEEF2DD, 0xFFA3AD86, 0xFFA3C14A, 0xFF1F2416, 0xFF0F1209, 0, 8, false)
        b.add("goldnight",  "طلایی شب",          0xFF141414, 0xFF242220, 0xFF34302B, 0xFF1B1A18, 0xFF2A2723, 0xFFF5E6C4, 0xFFB8A47A, 0xFFD4AF37, 0xFF141414, 0, 0x33D4AF37, 6, false)
        b.add("wood",       "چوبی",              0xFF5C3B23, 0xFF8B5E3C, 0xFF9E6E49, 0xFF6F4A2E, 0xFF7E5636, 0xFFFFF3E6, 0xFFE0C2A2, 0xFFE8A050, 0xFF3B2414, 0xFF3A2414, 0, 6, false)
        b.add("chocolate",  "شکلاتی",            0xFF2B1D16, 0xFF44302A, 0xFF56403A, 0xFF36251F, 0xFF473229, 0xFFF5E6DA, 0xFFB89C88, 0xFFC08457, W, 0xFF180F0B, 0,          8,   false)
        b.add("coffee",     "قهوه",              0xFF1E1611, 0xFF3A2C22, 0xFF4A3A2E, 0xFF2B2019, 0xFF3A2C22, 0xFFF2E6D8, 0xFFA8927C, 0xFFD4A373, 0xFF1E1611, 0xFF0E0A07, 0, 12, false)
        b.add("ember",      "اخگر",              0xFF1A0F0A, 0xFF2E1A10, 0xFF452717, 0xFF23140C, 0xFF371F12, 0xFFFFEDD5, 0xFFD19A6A, 0xFFFB923C, 0xFF1A0F0A, 0xFF0C0604, 0, 8, false)
        b.add("crimson",    "قرمز شب",           0xFF1F0A0D, 0xFF3B1219, 0xFF521A24, 0xFF2C0E13, 0xFF40141C, 0xFFFFE4E6, 0xFFC28A93, 0xFFF43F5E, W, 0xFF100406, 0,          8,   false)
        b.add("wine",       "شرابی",             0xFF2A0A17, 0xFF4A1428, 0xFF5E1B34, 0xFF3A0F20, 0xFF4D1629, 0xFFFCE7F0, 0xFFC58AA2, 0xFFE0457B, W, 0xFF160309, 0,          10,  false)
        b.add("cyber",      "سایبری",            0xFF12061A, 0xFF1F0D2B, 0xFF32143F, 0xFF18091F, 0xFF2A1035, 0xFFFFE3F6, 0xFFD07CB8, 0xFFFF2DAA, W, 0,          0x55FF2DAA, 8,   false)
        b.add("noir",       "مشکی-بنفش",         0xFF0B0B10, 0xFF1C1A24, 0xFF2A2735, 0xFF14121B, 0xFF221F2C, 0xFFEDE9FE, 0xFF8C84A6, 0xFF8B5CF6, W, 0,          0x338B5CF6, 8,   false)
        b.add("purple",     "ارغوانی",           0xFF2E1065, 0xFF4C1D95, 0xFF5B21B6, 0xFF3B0F7A, 0xFF4A1A92, 0xFFF5F3FF, 0xFFB5A4E0, 0xFFA78BFA, 0xFF2E1065, 0xFF1C0840, 0, 8, false)
        b.add("galaxy",     "کهکشان",            0xFF140F2E, 0xFF241B4D, 0xFF33276A, 0xFF1B143D, 0xFF2A2058, 0xFFEEE8FF, 0xFF9E92D0, 0xFFC084FC, 0xFF140F2E, 0xFF0A0718, 0, 12, false)
        }

        func buildPro() {
            let b = self
            // Pro theme keys are never plain rectangles or ovals (2.6): hexagons, cut corners, leaves,
            // tickets, slanted, notched and drop shapes.
            let CHAMFER = ProPainter.SHAPE_CHAMFER, HEX = ProPainter.SHAPE_HEX, TECH = ProPainter.SHAPE_TECH,
                LEAF = ProPainter.SHAPE_LEAF, TICKET = ProPainter.SHAPE_TICKET, SLANT = ProPainter.SHAPE_SLANT,
                NOTCH = ProPainter.SHAPE_NOTCH, DROP = ProPainter.SHAPE_DROP
        // ---------------------------------------------------------------- pro, dark
        b.pro("pro_neon_cyan", "نئون فیروزه‌ای", true).bg(0xFF000000, 0xFF01141A)
                .blob(0x4400D9FF, 0.15, 0.05, 0.7).blob(0x2200FFD5, 0.9, 1, 0.6).stars(0x9900E5FF)
                .shape(HEX).keys(0xF5030708, 0xF5020405).line(0xFF19E6F0, 1.4).glow(0xFF00E5FF, 5)
                .text(0xFF8FF8FF, 0xAA19E6F0).labelGlow().accent(0xFF00C8D7).radius(9).done()
        b.pro("pro_blue_fire", "شعله آبی", true).bg(0xFF020617, 0xFF000208)
                .blob(0x662563EB, 0.05, 0.95, 0.55).blob(0x553B82F6, 0.95, 0.9, 0.5).blob(0x331D4ED8, 0.5, 0, 0.6)
                .stars(0x8860A5FA).shape(TECH).keys(0xFF0B1022, 0xFF03050D).edge(0xFF1D4ED8).glow(0xFF3B82F6, 6)
                .line(0xFF3B82F6, 1).text(0xFFFFFFFF, 0xFF93C5FD).accent(0xFF3B82F6).radius(8).done()
        b.pro("pro_purple_3d", "بنفش سه‌بعدی", true).bg(0xFF1E1B4B, 0xFF2E1065).diagonal()
                .blob(0x447C3AED, 0.1, 0.1, 0.6).blob(0x33DB2777, 0.95, 0.2, 0.4)
                .shape(CHAMFER, 0.2).keys(0xFF2A2660, 0xFF1C1940).edge(0xFFA855F7).glow(0xFFC084FC, 5).sheen(0x14FFFFFF)
                .text(0xFFFFFFFF, 0xFFC4B5FD).accent(0xFFA855F7).radius(10).done()
        b.pro("pro_butterfly", "پروانه نئونی", true).bg(0xFF0A0418, 0xFF12052A)
                .blob(0x66C026D3, 0.0, 0.5, 0.45).blob(0x552563EB, 1, 0.5, 0.45).blob(0x33F43F5E, 0.5, 0, 0.5)
                .stars(0x99F0ABFC).shape(LEAF).keys(0xFF3B0A57, 0xFF14063A).line(0xFFE879F9, 1.3).glow(0xFFD946EF, 5)
                .sheen(0x1AFFFFFF).text(0xFFFFFFFF, 0xFFF0ABFC).accent(0xFFD946EF).radius(9).done()
        b.pro("pro_rainbow", "رنگین‌کمان نئونی", true).bg(0xFF05050A, 0xFF0B0B14)
                .blob(0x55F43F5E, 0.05, 0.1, 0.45).blob(0x553B82F6, 0.95, 0.15, 0.45).blob(0x5522C55E, 0.5, 1, 0.5)
                .shape(TICKET).keys(0xF510101A, 0xF508080F).line(0xFFFFFFFF, 1.4).glow(0xFFFFFFFF, 5).rainbow()
                .text(0xFFFFFFFF, 0xCCFFFFFF).accent(0xFFEC4899).radius(9).done()
        b.pro("pro_neon_pink", "نئون صورتی", true).bg(0xFF0A0007, 0xFF14000E)
                .blob(0x44FF2DAA, 0.85, 0.05, 0.6).blob(0x228B5CF6, 0.1, 1, 0.6).stars(0x88FF7AD1)
                .shape(SLANT).keys(0xF5080006, 0xF5050004).line(0xFFFF4FC1, 1.4).glow(0xFFFF2DAA, 5)
                .text(0xFFFFC2EA, 0xAAFF4FC1).labelGlow().accent(0xFFFF2DAA).radius(9).done()
        b.pro("pro_matrix", "نئون سبز", true).bg(0xFF000000, 0xFF001407)
                .blob(0x3322FF66, 0.5, 0, 0.7).stars(0x8822FF66)
                .shape(NOTCH).keys(0xF5010603, 0xF5000301).line(0xFF22FF66, 1.3).glow(0xFF00FF55, 5)
                .text(0xFFA8FFC4, 0xAA22FF66).labelGlow().accent(0xFF22FF66).radius(7).done()
        b.pro("pro_gold", "طلایی لوکس", true).bg(0xFF0B0A08, 0xFF16130C)
                .blob(0x33D4AF37, 0.5, 0, 0.7).stars(0x77F5D27A)
                .shape(TICKET).keys(0xFF1C1912, 0xFF0D0C09).line(0xFFD4AF37, 1.2).glow(0xFFE6C15A, 4).sheen(0x12FFE7A0)
                .text(0xFFF5D27A, 0xAAD4AF37).accent(0xFFD4AF37).radius(8).done()
        b.pro("pro_galaxy", "کهکشان پرستاره", true).bg(0xFF0B0620, 0xFF1A0B3A, 0xFF07041A)
                .blob(0x55A855F7, 0.2, 0.3, 0.5).blob(0x443B82F6, 0.85, 0.7, 0.5).blob(0x33EC4899, 0.6, 0.1, 0.35)
                .stars(0xCCFFFFFF).shape(CHAMFER, 0.16).keys(0x33FFFFFF, 0x1AFFFFFF).line(0x55FFFFFF, 1).sheen(0x14FFFFFF)
                .text(0xFFFFFFFF, 0xB3E9D5FF).accent(0xFFC084FC).radius(10).done()
        b.pro("pro_lava", "گدازه", true).bg(0xFF120303, 0xFF1F0602)
                .blob(0x66EF4444, 0.1, 1, 0.55).blob(0x55F97316, 0.9, 1, 0.55).stars(0x88FDBA74)
                .shape(HEX).keys(0xFF240A06, 0xFF120403).edge(0xFFEA580C).glow(0xFFF97316, 6).line(0xFFFB923C, 1)
                .text(0xFFFFEDD5, 0xFFFDBA74).accent(0xFFF97316).radius(8).done()
        b.pro("pro_ocean_glow", "اقیانوس درخشان", true).bg(0xFF021526, 0xFF03304A).diagonal()
                .blob(0x5506B6D4, 0.15, 0.9, 0.6).blob(0x333B82F6, 0.9, 0.1, 0.5)
                .shape(LEAF).keys(0x40FFFFFF, 0x14FFFFFF).line(0x6667E8F9, 1).glow(0xFF22D3EE, 3).sheen(0x1AFFFFFF)
                .text(0xFFFFFFFF, 0xCCA5F3FC).accent(0xFF22D3EE).radius(11).done()
        b.pro("pro_synthwave", "غروب نئونی", true).bg(0xFF1A0B2E, 0xFF3B0D4F, 0xFF7A1F4F)
                .blob(0x66FB923C, 0.5, 1, 0.5).blob(0x44EC4899, 0.5, 0.6, 0.6).stars(0x99FFFFFF)
                .shape(SLANT).keys(0xF0200B35, 0xF0140622).line(0xFFFF6AD5, 1.3).glow(0xFFFF2DAA, 5)
                .text(0xFFFFFFFF, 0xFFFFB3E6).labelGlow().accent(0xFFFB923C).radius(8).done()

        // ---------------------------------------------------------------- pro, light
        b.pro("pro_pastel_rainbow", "رنگین‌کمان پاستلی", false).bg(0xFFFFFFFF, 0xFFF5F3FF)
                .blob(0x55FDA4AF, 0.05, 0.1, 0.45).blob(0x5593C5FD, 0.95, 0.2, 0.45).blob(0x5586EFAC, 0.5, 1, 0.5)
                .shape(TICKET).keys(0xFFFFFFFF, 0xFFF8FAFC).line(0xFF94A3B8, 1.3).rainbow().edge(0x22000000)
                .text(0xFF334155, 0xFF64748B).accent(0xFF8B5CF6).radius(10).done()
        b.pro("pro_glass_sky", "شیشه آسمانی", false).bg(0xFF7DD3FC, 0xFFE0F2FE).diagonal()
                .blob(0x66FFFFFF, 0.2, 0.2, 0.5).blob(0x4438BDF8, 0.9, 0.9, 0.5)
                .shape(LEAF).keys(0x8CFFFFFF, 0x59FFFFFF).line(0xCCFFFFFF, 1.2).sheen(0x33FFFFFF)
                .text(0xFF0C4A6E, 0xFF0369A1).accent(0xFF0284C7).radius(12).done()
        b.pro("pro_candy_3d", "آبنبات سه‌بعدی", false).bg(0xFFFCE7F3, 0xFFFBCFE8)
                .shape(DROP).keys(0xFFFFFFFF, 0xFFFFF1F8).edge(0xFFF472B6).sheen(0x0F000000)
                .text(0xFF9D174D, 0xFFDB2777).accent(0xFFEC4899).radius(12).done()
        b.pro("pro_mint_3d", "نعنایی سه‌بعدی", false).bg(0xFFD1FAE5, 0xFFA7F3D0)
                .shape(HEX).keys(0xFFFFFFFF, 0xFFF0FDF4).edge(0xFF34D399).text(0xFF065F46, 0xFF059669)
                .accent(0xFF10B981).radius(12).done()
        b.pro("pro_sunrise", "طلوع", false).bg(0xFFFDBA74, 0xFFF9A8D4).diagonal()
                .blob(0x66FFFFFF, 0.8, 0.1, 0.5)
                .shape(SLANT).keys(0x99FFFFFF, 0x66FFFFFF).line(0xCCFFFFFF, 1.2).sheen(0x33FFFFFF)
                .text(0xFF7C2D12, 0xFF9A3412).accent(0xFFEA580C).radius(12).done()
        b.pro("pro_lavender_dream", "رویای یاسی", false).bg(0xFFEDE9FE, 0xFFDDD6FE)
                .blob(0x55F0ABFC, 0.1, 0.9, 0.5).blob(0x5593C5FD, 0.9, 0.1, 0.5)
                .shape(LEAF).keys(0xFFFFFFFF, 0xFFF5F3FF).edge(0xFFA78BFA).sheen(0x0A000000)
                .text(0xFF4C1D95, 0xFF7C3AED).accent(0xFF8B5CF6).radius(11).done()
        b.pro("pro_white_gold", "سفید طلایی", false).bg(0xFFFFFBF0, 0xFFF5EBD3)
                .stars(0x99D4AF37).shape(CHAMFER).keys(0xFFFFFFFF, 0xFFFFFCF5).line(0xFFD4AF37, 1.2).glow(0x88E6C15A, 3)
                .text(0xFF5C4813, 0xFFA8892E).accent(0xFFC9A227).radius(9).done()
        b.pro("pro_aurora_light", "شفق روشن", false).bg(0xFFCCFBF1, 0xFFE9D5FF).diagonal()
                .blob(0x6667E8F9, 0.1, 0.2, 0.5).blob(0x55F0ABFC, 0.9, 0.8, 0.5)
                .shape(TECH).keys(0x99FFFFFF, 0x66FFFFFF).line(0xCCFFFFFF, 1.2).sheen(0x26FFFFFF)
                .text(0xFF134E4A, 0xFF6B21A8).accent(0xFF14B8A6).radius(12).done()
        b.pro("pro_ice_crystal", "کریستال یخی", false).bg(0xFFE0F7FF, 0xFFBAE6FD)
                .stars(0xCCFFFFFF).blob(0x66FFFFFF, 0.5, 0, 0.6)
                .shape(HEX).keys(0xB3FFFFFF, 0x80FFFFFF).line(0xFF67E8F9, 1.3).glow(0xAA22D3EE, 4).sheen(0x33FFFFFF)
                .text(0xFF0E4F6E, 0xFF0891B2).accent(0xFF06B6D4).radius(10).done()
        b.pro("pro_rose_gold", "رزگلد", false).bg(0xFFFBE4DD, 0xFFF3C9C0)
                .stars(0x99FFFFFF).shape(TICKET).keys(0xFFFFF7F5, 0xFFFDEDE9).line(0xFFD8A39A, 1.2).edge(0xFFE0A899)
                .text(0xFF7F3B33, 0xFFB76E64).accent(0xFFC9776A).radius(10).done()
        b.pro("pro_lemon_3d", "لیمویی سه‌بعدی", false).bg(0xFFFEF9C3, 0xFFFDE68A)
                .shape(SLANT).keys(0xFFFFFFFF, 0xFFFFFDF0).edge(0xFFFACC15).text(0xFF713F12, 0xFFA16207)
                .accent(0xFFCA8A04).radius(12).done()
        b.pro("pro_sky_3d", "آبی سه‌بعدی", false).bg(0xFFDBEAFE, 0xFFBFDBFE)
                .shape(CHAMFER, 0.2).keys(0xFFFFFFFF, 0xFFF8FBFF).edge(0xFF60A5FA).sheen(0x0A000000)
                .text(0xFF1E3A8A, 0xFF2563EB).accent(0xFF2563EB).radius(12).done()

        // ---------------------------------------------------------------- future, dark
        b.pro("fx_keycap_midnight", "کی‌کپ نیمه‌شب", true).bg(0xFF16161F, 0xFF0A0A10)
                .blob(0x221D4ED8, 0.5, 0, 0.7)
                .keycap().shape(CHAMFER, 0.2).keys(0xFF26262F, 0xFF14141A).edge(0xFF4A4A57)
                .text(0xFF8FD3FF, 0xFF6BA8D9).accent(0xFF3B6BFF).radius(7).done()
        b.pro("fx_hud", "رابط آینده", true).bg(0xFF0C2136, 0xFF06111C)
                .art(ProPainter.ART_HEX, 0x2632D7FF, 0).blob(0x3300C8FF, 0.5, 0.1, 0.6)
                .shape(CHAMFER).keys(0xFF0F2C44, 0xFF0A2135).line(0xFF3BE3FF, 1.3).glow(0xFF00D5FF, 3)
                .fx(ProPainter.FX_INNER_GLOW, 0xFF3BE3FF)
                .text(0xFF8AF2FF, 0xAA3BE3FF).accent(0xFF00D5FF).done()
        b.pro("fx_heartbeat", "ضربان قلب نئونی", true).bg(0xFF000716, 0xFF00030B)
                .blob(0x441E40FF, 0.5, 0.45, 0.55).stars(0xAA7FB2FF)
                .art(ProPainter.ART_HEARTBEAT, 0xFF2F7BFF, 0xFF66AAFF)
                .shape(CHAMFER).keys(0xD9000816, 0xD900040C).line(0xFF3D8BFF, 1.3).glow(0xFF2F6BFF, 5)
                .text(0xFFE8F1FF, 0xCC7FB2FF).labelGlow().accent(0xFF3D8BFF).done()
        b.pro("fx_blue_inferno", "دوزخ آبی", true).bg(0xFF020518, 0xFF000208)
                .art(ProPainter.ART_FLAMES, 0xFF1E5BFF, 0xFF8DBBFF).stars(0x8860A5FA)
                .shape(TECH).keys(0xFF060A18, 0xFF02040A).line(0xFF3B74FF, 1).glow(0xFF2F6BFF, 4)
                .fx(ProPainter.FX_FLAME, 0xFF2F7BFF)
                .text(0xFFFFFFFF, 0xFF9DC2FF).accent(0xFF3B74FF).radius(9).done()
        // redesigned in 2.6: obsidian keys with a red underglow on carbon
        b.pro("fx_crimson_gloss", "قرمز براق", true).bg(0xFF151518, 0xFF060607)
                .blob(0x55E11D2E, 0.5, 1.1, 0.6).blob(0x26E11D2E, 1, -0.1, 0.45)
                .art(ProPainter.ART_CARBON, 0x12FFFFFF, 0)
                .shape(SLANT).keys(0xFF2B2B30, 0xFF0D0D0F).edge(0xFF9F1220).glow(0xFFFF2A3D, 4)
                .line(0xFF46464E, 0.8).sheen(0x1FFFFFFF)
                .text(0xFFFFFFFF, 0xFFFF7A84).accent(0xFFFF2A3D).radius(7).done()
        b.pro("fx_emerald_glint", "زمرد درخشان", true).bg(0xFF06380F, 0xFF021A07)
                .blob(0x5522C55E, 0.2, 0.2, 0.5).blob(0x4484CC16, 0.9, 0.9, 0.5)
                .art(ProPainter.ART_SPARKLE, 0xFF9DFF6B, 0)
                .shape(CHAMFER, 0.18).keys(0xFF14501A, 0xFF051F08).line(0xFF5EF06E, 1.2).glow(0xFF22FF44, 3)
                .sheen(0x2EFFFFFF).text(0xFFE1FFD6, 0xFF9AE6A6).accent(0xFF4ADE5A).radius(8).done()
        b.pro("fx_synth_city", "شهر آینده", true).bg(0xFF0D0221, 0xFF26074D, 0xFF3A0A4F)
                .art(ProPainter.ART_GRID, 0xFFFF2BD6, 0xFFFFD319).stars(0xAAFFFFFF)
                .shape(CHAMFER).keys(0xE61A0638, 0xE60D0221).line(0xFF00F0FF, 1.2).glow(0xFF00F0FF, 4)
                .text(0xFFE6FDFF, 0xCC7DF9FF).labelGlow().accent(0xFFFF2BD6).done()
        b.pro("fx_circuit", "مدار الکترونیکی", true).bg(0xFF04130F, 0xFF010705)
                .art(ProPainter.ART_CIRCUIT, 0x6632FFB4, 0).blob(0x2200FFA2, 0.5, 0.5, 0.6)
                .shape(NOTCH).keys(0xF0072219, 0xF003100C).line(0xFF2BFFB0, 1.1).glow(0xFF00FFA2, 3)
                .fx(ProPainter.FX_INNER_GLOW, 0xFF2BFFB0)
                .text(0xFFA6FFE4, 0xAA2BFFB0).accent(0xFF2BFFB0).radius(4).done()
        b.pro("fx_keycap_neon", "کی‌کپ رنگین‌کمان", true).bg(0xFF09090D, 0xFF000000)
                .keycap().shape(TECH).keys(0xFF22222B, 0xFF14141A).line(0xFFFFFFFF, 1).glow(0xFFFFFFFF, 4).rainbow()
                .text(0xFFFFFFFF, 0xCCFFFFFF).accent(0xFFEC4899).radius(7).done()
        b.pro("fx_ocean_waves", "امواج آینده", true).bg(0xFF031427, 0xFF062A44)
                .art(ProPainter.ART_WAVES, 0xFF22D3EE, 0xFF6366F1).stars(0x99BAE6FD)
                .shape(LEAF).glass().keys(0x38FFFFFF, 0x10FFFFFF).line(0x99FFFFFF, 1.1)
                .text(0xFFFFFFFF, 0xCCBAE6FD).accent(0xFF22D3EE).done()
        // ---------------------------------------------------------------- future, light
        b.pro("fx_bubble_galaxy", "قطره کهکشانی", false).bg(0xFF8EC5FF, 0xFFC4A8FF, 0xFFF7B8E8).diagonal()
                .blob(0x88FFFFFF, 0.5, 0.45, 0.45).stars(0xEEFFFFFF)
                .shape(DROP).glass().keys(0xA6FFFFFF, 0x59FFFFFF).line(0xE6FFFFFF, 1.2)
                .text(0xFF2A1F5C, 0xFF5B4B9A).accent(0xFF8B5CF6).done()
        b.pro("fx_keycap_cream", "کی‌کپ کرم", false).bg(0xFFE9E4DA, 0xFFD6CFC0)
                .keycap().shape(HEX).keys(0xFFFFFDF8, 0xFFF0EBE1)
                .text(0xFF3D3529, 0xFF8C7F6A).accent(0xFFE07B39).radius(7).done()
        b.pro("fx_holo_pearl", "مروارید هولوگرام", false).bg(0xFFF5F3FF, 0xFFE0F2FE, 0xFFFCE7F3).diagonal()
                .art(ProPainter.ART_HEX, 0x448B5CF6, 0).stars(0xCCFFFFFF)
                .shape(HEX).glass().keys(0xCCFFFFFF, 0x99FFFFFF).line(0xFFFFFFFF, 1.3).rainbow()
                .text(0xFF3B2F63, 0xFF7C6FA8).accent(0xFF8B5CF6).done()
        b.pro("fx_hud_light", "رابط روشن", false).bg(0xFFEAF6FF, 0xFFD3EAFE)
                .art(ProPainter.ART_CIRCUIT, 0x400EA5E9, 0)
                .shape(CHAMFER).keys(0xFFFFFFFF, 0xFFEFF8FF).line(0xFF0EA5E9, 1.2).glow(0x660EA5E9, 3)
                .fx(ProPainter.FX_INNER_GLOW, 0xFF0EA5E9)
                .text(0xFF075985, 0xFF0284C7).accent(0xFF0284C7).done()
        }
    }

    /// builder of one pro theme (KeyboardTheme.P)
    fileprivate final class P {
        let owner: Builder
        let id: String, name: String
        let x = KeyboardTheme.Pro()
        var textV: ARGB = 0xFFFFFFFF, hintV: ARGB = 0xB3FFFFFF, accentV: ARGB = 0xFF3B82F6, pressedV: ARGB = 0x40FFFFFF
        var radiusV: CGFloat = 8

        init(_ owner: Builder, _ id: String, _ name: String, _ dark: Bool) {
            self.owner = owner
            self.id = id
            self.name = name
            x.dark = dark
            if !dark { textV = 0xFF1F2937; hintV = 0xFF6B7280; pressedV = 0x22000000 }
        }

        func bg(_ c: ARGB...) -> P { x.bg = c; return self }
        func diagonal() -> P { x.diagonal = true; return self }
        func blob(_ color: ARGB, _ fx: CGFloat, _ fy: CGFloat, _ fr: CGFloat) -> P {
            x.blobColor.append(color)
            x.blobX.append(fx)
            x.blobY.append(fy)
            x.blobR.append(fr)
            return self
        }
        func stars(_ c: ARGB) -> P { x.stars = c; return self }
        func keys(_ top: ARGB, _ bottom: ARGB) -> P { x.keyTop = top; x.keyBottom = bottom; return self }
        func edge(_ c: ARGB) -> P { x.edge = c; return self }
        func line(_ c: ARGB, _ dp: CGFloat) -> P { x.line = c; x.lineDp = dp; return self }
        func glow(_ c: ARGB, _ dp: CGFloat) -> P { x.glow = c; x.glowDp = dp; return self }
        func rainbow() -> P { x.rainbow = true; return self }
        func labelGlow() -> P { x.labelGlow = true; return self }
        func sheen(_ c: ARGB) -> P { x.sheen = c; return self }
        func shape(_ sh: Int) -> P { x.shape = sh; return self }
        func shape(_ sh: Int, _ cut: CGFloat) -> P { x.shape = sh; x.cut = cut; return self }
        func keycap() -> P { x.keycap = true; return self }
        func glass() -> P { x.glass = true; return self }
        func plate(_ c: ARGB) -> P { x.plate = c; return self }
        func fx(_ f: Int, _ color: ARGB) -> P { x.fx = f; x.fxColor = color; return self }
        func art(_ a: Int, _ color: ARGB, _ color2: ARGB) -> P {
            x.art = a; x.artColor = color; x.artColor2 = color2; return self
        }
        func text(_ t: ARGB, _ h: ARGB) -> P { textV = t; hintV = h; return self }
        func accent(_ a: ARGB) -> P { accentV = a; return self }
        func pressed(_ c: ARGB) -> P { pressedV = c; return self }
        func radius(_ r: CGFloat) -> P { radiusV = r; return self }

        func done() {
            // 2.6: the function keys differ only a little from the letter keys
            let shift: ARGB = x.dark ? 0x10FFFFFF : 0x0C000000
            x.fnTop = ColorMath.over(x.keyTop, shift)
            x.fnBottom = ColorMath.over(x.keyBottom, shift)
            // the artwork stays behind the keys: a backing plate under see-through keys
            if x.plate == KeyboardTheme.Pro.AUTO { x.plate = x.art != ProPainter.ART_NONE ? plateColor() : 0 }
            // Enter is only lightly tinted (ProPainter); its icon carries the accent color
            let on: ARGB = x.dark ? ColorMath.mix(accentV | 0xFF000000, 0xFFFFFFFF, 0.3)
                : ColorMath.mix(accentV | 0xFF000000, 0xFF000000, 0.12)
            let key: ARGB = x.keyBottom != 0 ? x.keyBottom : x.bg[0]
            let fn: ARGB = x.fnBottom != 0 ? x.fnBottom : key
            let pressedKey = ColorMath.over(key, pressedV)
            let stroke: ARGB = x.line != 0 ? x.line : 0
            owner.put(KeyboardTheme(id: id, name: name, bg: x.bg[0], key: key, keyPressed: pressedKey, fn: fn,
                                    fnPressed: ColorMath.over(fn, pressedV), text: textV, hint: hintV, accent: accentV,
                                    onAccent: on, shadow: 0, stroke: stroke, radiusDp: radiusV, borderless: false,
                                    pro: x))
        }

        /// the darkest (light themes: lightest) background color, nearly opaque
        private func plateColor() -> ARGB {
            var best = x.bg[0]
            var bl = ColorMath.luminance(best)
            for c in x.bg {
                let l = ColorMath.luminance(c)
                if (x.dark ? l < bl : l > bl) { best = c; bl = l }
            }
            return (best & 0x00FFFFFF) | 0xDE000000
        }
    }
}
