import Foundation

/// Read-only word list loaded from `<lang>.words` ("word\tfreq", freq 1..255, most frequent
/// first). Words are indexed by their normalized key so prefix lookups are a binary search.
///
/// Port of `com.kurdikeyboard.predict.WordDictionary`. Storage is compact (keyboard extensions
/// have a tight memory limit): all words live in one UTF-8 byte buffer, all keys in one UTF-16
/// buffer, plus `Int32` offset / frequency / sort-order arrays. No per-word objects and no hash
/// map: the Java `exact` HashMap is replaced by a binary search over the key-sorted order, which
/// returns the same index (the smallest = most frequent word with that key).
///
/// Keys are compared by UTF-16 code units, exactly like Java `String.compareTo`.
public final class WordDictionary {

    public let lang: String
    /// number of words
    public let count: Int

    private let wordBytes: [UInt8]       // UTF-8 of all words, concatenated
    private let wordOffsets: [Int32]     // count + 1
    let keyStorage: [UInt16]             // UTF-16 of all keys, concatenated
    private let keyOffsets: [Int32]      // count + 1
    private let freqs: [Int32]
    /// indices of words, sorted by key (ties: by index)
    private let sorted: [Int32]

    // MARK: - construction

    private init(lang: String, wordBytes: [UInt8], wordOffsets: [Int32],
                 keyStorage: [UInt16], keyOffsets: [Int32], freqs: [Int32]) {
        self.lang = lang
        self.count = freqs.count
        self.wordBytes = wordBytes
        self.wordOffsets = wordOffsets
        self.keyStorage = keyStorage
        self.keyOffsets = keyOffsets
        self.freqs = freqs
        self.sorted = WordDictionary.sortByKey(keyStorage, keyOffsets, freqs.count)
    }

    /// Same as the Java constructor: words in file order (most frequent first) and their frequencies.
    public convenience init(lang: String, words: [String], freqs: [Int]) {
        var b = Builder()
        for i in 0..<Swift.min(words.count, freqs.count) {
            b.add(words[i], Int32(clamping: freqs[i]))
        }
        self.init(lang: lang, wordBytes: b.wordBytes, wordOffsets: b.wordOffsets,
                  keyStorage: b.keyStorage, keyOffsets: b.keyOffsets, freqs: b.freqs)
    }

    private struct Builder {
        var wordBytes: [UInt8] = []
        var wordOffsets: [Int32] = [0]
        var keyStorage: [UInt16] = []
        var keyOffsets: [Int32] = [0]
        var freqs: [Int32] = []

        mutating func add(_ word: String, _ freq: Int32) {
            wordBytes.append(contentsOf: word.utf8)
            wordOffsets.append(Int32(wordBytes.count))
            keyStorage.append(contentsOf: TextNormalizer.keyUnits(Array(word.utf16)))
            keyOffsets.append(Int32(keyStorage.count))
            freqs.append(freq)
        }
    }

    /// Loads `<lang>.words` from a bundle (flat resource name, e.g. "ckb.words").
    public static func load(lang: String, bundle: Bundle = .main) throws -> WordDictionary {
        guard let url = bundle.url(forResource: lang, withExtension: "words") else {
            throw CocoaError(.fileNoSuchFile, userInfo: [NSFilePathErrorKey: "\(lang).words"])
        }
        return try load(lang: lang, url: url)
    }

    public static func load(lang: String, url: URL) throws -> WordDictionary {
        let data = try Data(contentsOf: url, options: .mappedIfSafe)
        return load(lang: lang, data: data)
    }

    /// Parses the file like Java's `BufferedReader.readLine()` loop: lines end at \n, \r or \r\n;
    /// lines without a tab, or starting with a tab, are skipped; a bad number counts as 1.
    public static func load(lang: String, data: Data) -> WordDictionary {
        var b = Builder()
        b.wordBytes.reserveCapacity(data.count)
        b.keyStorage.reserveCapacity(data.count / 2)
        data.withUnsafeBytes { (raw: UnsafeRawBufferPointer) in
            let n = raw.count
            var s = 0
            while s < n {
                var e = s
                while e < n && raw[e] != 0x0A && raw[e] != 0x0D { e += 1 }
                defer { s = e + 1 }
                var t = s
                while t < e && raw[t] != 0x09 { t += 1 }
                if t >= e || t == s { continue }           // no tab, or tab at 0
                let word = String(decoding: raw[s..<t], as: UTF8.self)
                var a = t + 1, z = e                        // String.trim(): chars <= ' '
                while a < z && raw[a] <= 0x20 { a += 1 }
                while z > a && raw[z - 1] <= 0x20 { z -= 1 }
                b.add(word, parseInt(raw, a, z) ?? 1)
            }
        }
        return WordDictionary(lang: lang, wordBytes: b.wordBytes, wordOffsets: b.wordOffsets,
                              keyStorage: b.keyStorage, keyOffsets: b.keyOffsets, freqs: b.freqs)
    }

    /// Integer.parseInt for ASCII digits with optional sign; nil on error / Int32 overflow.
    private static func parseInt(_ raw: UnsafeRawBufferPointer, _ from: Int, _ to: Int) -> Int32? {
        var i = from
        if i >= to { return nil }
        var negative = false
        if raw[i] == 0x2D || raw[i] == 0x2B {               // '-' '+'
            negative = raw[i] == 0x2D
            i += 1
            if i >= to { return nil }
        }
        var v: Int64 = 0
        while i < to {
            let c = raw[i]
            if c < 0x30 || c > 0x39 { return nil }
            v = v * 10 + Int64(c - 0x30)
            if v > Int64(Int32.max) + 1 { return nil }
            i += 1
        }
        if negative { v = -v }
        if v > Int64(Int32.max) || v < Int64(Int32.min) { return nil }
        return Int32(v)
    }

    private static func sortByKey(_ keys: [UInt16], _ offsets: [Int32], _ n: Int) -> [Int32] {
        var idx = Array(0..<Int32(n))
        keys.withUnsafeBufferPointer { kb in
            offsets.withUnsafeBufferPointer { ob in
                idx.sort { a, b in
                    let ka = UnsafeBufferPointer(rebasing: kb[Int(ob[Int(a)])..<Int(ob[Int(a) + 1])])
                    let kbb = UnsafeBufferPointer(rebasing: kb[Int(ob[Int(b)])..<Int(ob[Int(b) + 1])])
                    let c = compareUnits(ka, kbb)
                    return c != 0 ? c < 0 : a < b
                }
            }
        }
        return idx
    }

    /// Java String.compareTo on UTF-16 code units (only the sign is meaningful).
    @inline(__always)
    static func compareUnits(_ a: UnsafeBufferPointer<UInt16>, _ b: UnsafeBufferPointer<UInt16>) -> Int {
        let m = Swift.min(a.count, b.count)
        var i = 0
        while i < m {
            let x = a[i], y = b[i]
            if x != y { return Int(x) - Int(y) }
            i += 1
        }
        return a.count - b.count
    }

    // MARK: - lookups

    public func size() -> Int { return count }

    /// index of the most frequent word with this exact key, or -1
    public func indexOfKey(_ key: String) -> Int {
        return indexOfKey(units: Array(key.utf16))
    }

    func indexOfKey(units key: [UInt16]) -> Int {
        return keyStorage.withUnsafeBufferPointer { kb -> Int in
            key.withUnsafeBufferPointer { k -> Int in
                let pos = lowerBound(kb, k)
                if pos >= count { return -1 }
                let i = Int(sorted[pos])
                let found = UnsafeBufferPointer(rebasing: kb[keyRange(i)])
                return WordDictionary.compareUnits(found, k) == 0 ? i : -1
            }
        }
    }

    public func word(_ i: Int) -> String {
        return String(decoding: wordBytes[Int(wordOffsets[i])..<Int(wordOffsets[i + 1])], as: UTF8.self)
    }

    public func keyOf(_ i: Int) -> String {
        return String(decoding: keyStorage[keyRange(i)], as: UTF16.self)
    }

    /// range of word `i`'s key inside `keyStorage`
    @inline(__always)
    func keyRange(_ i: Int) -> Range<Int> {
        return Int(keyOffsets[i])..<Int(keyOffsets[i + 1])
    }

    /// UTF-16 length of word `i`'s key
    @inline(__always)
    func keyLength(_ i: Int) -> Int {
        return Int(keyOffsets[i + 1] - keyOffsets[i])
    }

    public func freq(_ i: Int) -> Int { return Int(freqs[i]) }

    /// [from, to) range, in sorted order, of keys starting with prefix
    /// (Java returned `int[]{from, to}`).
    public func prefixRange(_ prefix: String) -> Range<Int> {
        return prefixRange(units: Array(prefix.utf16))
    }

    func prefixRange(units prefix: [UInt16]) -> Range<Int> {
        let upper = prefix + [0xFFFF]
        return keyStorage.withUnsafeBufferPointer { kb -> Range<Int> in
            let lo = prefix.withUnsafeBufferPointer { lowerBound(kb, $0) }
            let hi = upper.withUnsafeBufferPointer { lowerBound(kb, $0) }
            return lo..<Swift.max(lo, hi)
        }
    }

    /// word index at a position of the sorted order
    @inline(__always)
    public func wordAtSorted(_ pos: Int) -> Int { return Int(sorted[pos]) }

    private func lowerBound(_ kb: UnsafeBufferPointer<UInt16>, _ k: UnsafeBufferPointer<UInt16>) -> Int {
        var lo = 0, hi = count
        while lo < hi {
            let mid = (lo + hi) >> 1
            let mk = UnsafeBufferPointer(rebasing: kb[keyRange(Int(sorted[mid]))])
            if WordDictionary.compareUnits(mk, k) < 0 { lo = mid + 1 } else { hi = mid }
        }
        return lo
    }
}
