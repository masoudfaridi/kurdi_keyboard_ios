import Foundation

/// Ready sentences: a title and a value, e.g. "بانک ملی" -> "6037 9912 ...".
/// Same idea as Android ReadySentenceStore: one ".txp" file per sentence, named after the title.
public enum ReadySentenceStore {

    public struct Item: Identifiable, Equatable {
        public var id: String { file.lastPathComponent }
        public let title: String
        public let value: String
        public let file: URL
    }

    public static var dir: URL {
        let d = AppSettings.containerURL.appendingPathComponent("ReadySentences", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    /// newest first
    public static func list() -> [Item] {
        sortedFiles(dir).reversed().compactMap { f in
            guard f.pathExtension == "txp" else { return nil }
            let name = f.deletingPathExtension().lastPathComponent
            return Item(title: fromFileName(name), value: (try? String(contentsOf: f, encoding: .utf8)) ?? "", file: f)
        }
    }

    @discardableResult
    public static func save(title: String, value: String, replacing: URL? = nil) -> Bool {
        let f = dir.appendingPathComponent(toFileName(title) + ".txp")
        do {
            try value.write(to: f, atomically: true, encoding: .utf8)
            if let r = replacing, r.standardizedFileURL != f.standardizedFileURL { try? FileManager.default.removeItem(at: r) }
            return true
        } catch { return false }
    }

    public static func exists(title: String) -> Bool {
        FileManager.default.fileExists(atPath: dir.appendingPathComponent(toFileName(title) + ".txp").path)
    }

    public static func delete(_ item: Item) { try? FileManager.default.removeItem(at: item.file) }

    private static let swaps: [(Character, Character)] = [
        ("/", "\u{2215}"), ("\\", "\u{29F5}"), (":", "\u{A789}"), ("*", "\u{2217}"), ("?", "\u{FF1F}"),
        ("\"", "\u{201D}"), ("<", "\u{2039}"), (">", "\u{203A}"), ("|", "\u{2223}")]

    static func toFileName(_ title: String) -> String {
        var t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { t = "—" }
        var out = String(t.map { c in swaps.first(where: { $0.0 == c })?.1 ?? c })
        out = out.replacingOccurrences(of: "\n", with: " ")
        return out
    }

    static func fromFileName(_ name: String) -> String {
        String(name.map { c in swaps.first(where: { $0.1 == c && $0.0 != "\"" })?.0 ?? c })
    }
}

/// Clipboard history. iOS lets a keyboard read the pasteboard only while it is open and has
/// Full Access, so the keyboard calls `ClipStore.capture(...)` whenever it appears / the
/// pasteboard changeCount changes. Newest 200 kept.
public enum ClipStore {

    public struct Item: Identifiable, Equatable {
        public var id: String { file.lastPathComponent }
        public let date: Date
        public let shamsiDate: String
        public let text: String
        public let file: URL
    }

    public static var dir: URL {
        let d = AppSettings.containerURL.appendingPathComponent("ClipboardCache", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    private static var lastSaved: String?

    public static func capture(_ text: String?) {
        guard let s = text, !s.isEmpty, s != lastSaved else { return }
        if let newest = list().first, newest.text == s { lastSaved = s; return }
        lastSaved = s
        let now = Date()
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = "yyyy-M-d-H-m-s-SSS"
        let file = dir.appendingPathComponent(f.string(from: now) + ".txp")
        let body = "\(now.timeIntervalSince1970)\n\(shamsi(now))\n\(s)"
        try? body.write(to: file, atomically: true, encoding: .utf8)
        let all = sortedFiles(dir)
        if all.count > 200 { all.prefix(all.count - 200).forEach { try? FileManager.default.removeItem(at: $0) } }
    }

    /// newest first
    public static func list() -> [Item] {
        sortedFiles(dir).reversed().compactMap { f in
            guard let raw = try? String(contentsOf: f, encoding: .utf8) else { return nil }
            let parts = raw.split(separator: "\n", maxSplits: 2, omittingEmptySubsequences: false)
            guard parts.count == 3 else { return nil }
            let date = Double(parts[0]).map { Date(timeIntervalSince1970: $0) } ?? modDate(f)
            return Item(date: date, shamsiDate: String(parts[1]), text: String(parts[2]), file: f)
        }
    }

    public static func delete(_ item: Item) { try? FileManager.default.removeItem(at: item.file) }
    public static func clear() { sortedFiles(dir).forEach { try? FileManager.default.removeItem(at: $0) } }

    public static func shamsi(_ d: Date) -> String {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .persian)
        f.locale = Locale(identifier: "fa_IR")
        f.dateFormat = "yyyy/MM/dd HH:mm"
        return f.string(from: d)
    }
}

/// Files of a folder, oldest first.
func sortedFiles(_ folder: URL) -> [URL] {
    let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
    return files.sorted { a, b in
        let da = modDate(a), db = modDate(b)
        return da != db ? da < db : a.lastPathComponent < b.lastPathComponent
    }
}

func modDate(_ u: URL) -> Date {
    (try? u.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
}
