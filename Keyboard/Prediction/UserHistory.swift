import Foundation

/// Words and word pairs the user has typed, for one language. Stored in a local file (it never
/// leaves the device). Used to boost suggestions and for next-word prediction.
///
/// Port of `com.kurdikeyboard.predict.UserHistory`. Same file format
/// (`w\tword\tcount` and `b\tprevKey\tword\tcount` lines, UTF-8) and the same limits.
/// Thread-safe (every method locks, like Java's `synchronized`). File errors are ignored:
/// without Full Access the keyboard may not be able to read/write the App Group container,
/// in which case the history simply lives in memory.
///
/// Internally the word pairs are kept as `prevKey -> (word -> count)` instead of Java's flat
/// `prevKey SEP word` map, so `following(_:)` is a lookup instead of a scan; the result is the same.
public final class UserHistory {

    private static let MAX_WORDS = 20000
    private static let MAX_BIGRAMS = 30000
    private static let MAX_COUNT = 100000

    private struct Entry {
        var count: Int
        let key: [UInt16]     // TextNormalizer key, cached (Java recomputed it on every keystroke)
    }

    public let fileURL: URL?
    private let lock = NSLock()
    private var words: [String: Entry] = [:]              // spelling -> count
    private var bigrams: [String: [String: Int]] = [:]    // prevKey -> spelling -> count
    private var bigramCount = 0
    private var dirty = false

    /// `fileURL` nil = memory only. The engine passes `<dir>/history_<lang>.txt`.
    public init(fileURL: URL?) {
        self.fileURL = fileURL
        load()
    }

    private func load() {
        guard let url = fileURL, let data = try? Data(contentsOf: url) else { return }
        let text = String(decoding: data, as: UTF8.self)
        lock.lock(); defer { lock.unlock() }
        for line in text.split(whereSeparator: { $0 == "\n" || $0 == "\r" || $0 == "\r\n" }) {
            // Java String.split("\t"): trailing empty strings are removed
            var p = line.split(separator: "\t", omittingEmptySubsequences: false)
            while let last = p.last, last.isEmpty { p.removeLast() }
            if p.count == 3 && p[0] == "w" {
                guard let c = Int32(String(p[2])) else { continue }
                let w = String(p[1])
                words[w] = Entry(count: Int(c), key: TextNormalizer.keyUnits(of: w))
            } else if p.count == 4 && p[0] == "b" {
                guard let c = Int32(String(p[3])) else { continue }
                let pk = String(p[1]), w = String(p[2])
                if bigrams[pk, default: [:]].updateValue(Int(c), forKey: w) == nil { bigramCount += 1 }
            }
        }
    }

    public func learn(prev: String?, word: String?) {
        guard let word = word, !word.isEmpty else { return }
        lock.lock(); defer { lock.unlock() }
        if var e = words[word] {
            e.count = Swift.min(e.count + 1, UserHistory.MAX_COUNT)
            words[word] = e
        } else {
            words[word] = Entry(count: 1, key: TextNormalizer.keyUnits(of: word))
        }
        if let prev = prev, !prev.isEmpty {
            let pk = TextNormalizer.key(prev)
            if let b = bigrams[pk]?[word] {
                bigrams[pk]![word] = Swift.min(b + 1, UserHistory.MAX_COUNT)
            } else {
                bigrams[pk, default: [:]][word] = 1
                bigramCount += 1
            }
        }
        dirty = true
        if words.count > UserHistory.MAX_WORDS { pruneWords(UserHistory.MAX_WORDS * 3 / 4) }
        if bigramCount > UserHistory.MAX_BIGRAMS { pruneBigrams(UserHistory.MAX_BIGRAMS * 3 / 4) }
    }

    public func forget(_ word: String) {
        lock.lock(); defer { lock.unlock() }
        words.removeValue(forKey: word)
        for pk in Array(bigrams.keys) {
            if bigrams[pk]?.removeValue(forKey: word) != nil {
                bigramCount -= 1
                if bigrams[pk]?.isEmpty == true { bigrams.removeValue(forKey: pk) }
            }
        }
        dirty = true
    }

    public func count(_ word: String) -> Int {
        lock.lock(); defer { lock.unlock() }
        return words[word]?.count ?? 0
    }

    /// a snapshot of all learned words with their keys and counts
    func allWords() -> [(word: String, key: [UInt16], count: Int)] {
        lock.lock(); defer { lock.unlock() }
        var out: [(word: String, key: [UInt16], count: Int)] = []
        out.reserveCapacity(words.count)
        for (w, e) in words { out.append((word: w, key: e.key, count: e.count)) }
        return out
    }

    /// words that followed prev, with their counts (unsorted)
    public func following(_ prev: String) -> [String: Int] {
        let pk = TextNormalizer.key(prev)
        lock.lock(); defer { lock.unlock() }
        return bigrams[pk] ?? [:]
    }

    // keeps the `keep` most used entries (ties: alphabetical, so the result is deterministic)
    private func pruneWords(_ keep: Int) {
        let l = words.sorted { a, b in a.value.count != b.value.count ? a.value.count > b.value.count : a.key < b.key }
        words.removeAll(keepingCapacity: true)
        for e in l.prefix(keep) { words[e.key] = e.value }
    }

    private func pruneBigrams(_ keep: Int) {
        var flat: [(pk: String, w: String, c: Int)] = []
        flat.reserveCapacity(bigramCount)
        for (pk, m) in bigrams { for (w, c) in m { flat.append((pk: pk, w: w, c: c)) } }
        flat.sort { a, b in
            if a.c != b.c { return a.c > b.c }
            if a.pk != b.pk { return a.pk < b.pk }
            return a.w < b.w
        }
        bigrams.removeAll(keepingCapacity: true)
        bigramCount = 0
        for e in flat.prefix(keep) {
            bigrams[e.pk, default: [:]][e.w] = e.c
            bigramCount += 1
        }
    }

    public func save() {
        lock.lock(); defer { lock.unlock() }
        saveLocked()
    }

    /// must be called with `lock` held. Errors are ignored (no Full Access, disk full, ...).
    private func saveLocked() {
        guard dirty, let url = fileURL else { return }
        var s = ""
        s.reserveCapacity((words.count + bigramCount) * 16)
        for (w, e) in words {
            s += "w\t"; s += w; s += "\t"; s += String(e.count); s += "\n"
        }
        for (pk, m) in bigrams {
            for (w, c) in m {
                s += "b\t"; s += pk; s += "\t"; s += w; s += "\t"; s += String(c); s += "\n"
            }
        }
        do {
            try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(),
                                                     withIntermediateDirectories: true)
            try Data(s.utf8).write(to: url, options: .atomic)   // temp file + rename, like Java
            dirty = false
        } catch {
            // ignored: keep `dirty` so a later save can retry
        }
    }

    public func clear() {
        lock.lock(); defer { lock.unlock() }
        words.removeAll()
        bigrams.removeAll()
        bigramCount = 0
        dirty = true
        saveLocked()
    }
}
