import Foundation

/**
 Word prediction for English ("en"), Persian ("fa") and Central Kurdish / Sorani ("ckb").
 Port of `com.kurdikeyboard.predict.PredictionEngine` (same algorithm and scoring constants).

 Dictionaries (`en.words`, `fa.words`, `ckb.words` in the bundle) load on a background queue; until
 a language is loaded its dictionary suggestions are simply empty. Everything the user types is
 learned locally (`UserHistory`, one file per language: `<historyDirectory>/history_<lang>.txt`)
 and boosts later suggestions and next-word predictions.

 ## Public API
 ```
 PredictionEngine.get(historyDirectory: URL?, bundle: Bundle = .main) -> PredictionEngine   // shared instance
 PredictionEngine(historyDirectory: URL?, bundle: Bundle? = .main)    // bundle nil = no auto-loading (tests)
 static EN / FA / CKB                                                   // "en" "fa" "ckb"
 preload(_ lang)                         // start loading a dictionary in the background
 dictionary(_ lang) -> WordDictionary?   // nil while loading (and starts loading)
 onDictionaryLoaded: ((String) -> Void)? // called on the main queue when a dictionary finished loading
 static languageFor(_ keyboardLang, word:) -> String
 suggest(_ lang, prev:, typed:, max:) -> [String]
 learn(_ lang, prev:, word:)   forget(_ lang, word:)   isKnown(_ lang, word:) -> Bool
 saveAsync()   clearHistory()   trimMemory(keeping:)
 static applyCase(_ lang, typed:, word:)   static distance(_:_:_:)
 static trailingWordLength / leadingWordLength / previousWord(_:currentLength:)   // UTF-16 helpers
 SwipeDecoder(codes:rects:).decode(xs:ys:count:dict:engine:lang:prevWord:max:)
 ```
 All calls are meant to be made from the main thread (the engine is thread-safe; only loading
 and saving run on its background queue). `historyDirectory` should be `AppSettings.containerURL`
 (or a folder in it); writes fail silently without Full Access.

 ## How the keyboard should call it (same flow as the Android service `kurdikeyboard.java`)
 Let `kbLang` be the language of the alphabet shown (EN for qwerty, FA for Persian, CKB for
 Kurdish; symbol pages keep the last one) and `before = textDocumentProxy.documentContextBeforeInput ?? ""`.
 All lengths below are UTF-16 lengths (`String.utf16.count`), like Java.

 * **Keyboard appears / alphabet changes:** `engine.preload(kbLang)`.
 * **updateSuggestions** — after every text change (key, delete, cursor move, `textDidChange`),
   ideally debounced ~30 ms. If prediction is off or text is selected, show nothing. Otherwise:
   ```
   let curLen  = PredictionEngine.trailingWordLength(before)
   let current = <last curLen UTF-16 units of before>
   var prev    = PredictionEngine.previousWord(before, currentLength: curLen)
   let lang    = PredictionEngine.languageFor(kbLang, word: current.isEmpty ? prev : current)
   if current.isEmpty && (before.isEmpty || !before.last!.isWhitespace) { prev = nil } // next-word only after a space
   let words   = engine.suggest(lang, prev: prev, typed: current, max: slotCount)       // slotCount 3...6, default 4
   let literal = !current.isEmpty && words.first == current && !engine.isKnown(lang, word: current) ? 0 : -1
   ```
   Remember `lang` as the strip language. `literal` = index of the "keep what I typed" entry.
 * **pickSuggestion(word)** — the strip was tapped: delete the word around the cursor (the
   trailing word of `before` plus `leadingWordLength(after)`; note `deleteBackward()` deletes
   whole characters, so count `Character`s of those parts, not UTF-16 units), insert
   `word + " "` (auto-space, unless a space follows), then
   `engine.learn(stripLang, prev: previousWord(before, currentLength: curLen), word: word)`.
   If the strip shows swipe alternatives, replace the swiped word instead (prev = word before it).
 * **learnWordBeforeCursor** — before inserting a key whose code is not a word char
   (`!TextNormalizer.isWordChar(UInt16(code))`: space, punctuation, enter): if the trailing word
   is not empty, `engine.learn(PredictionEngine.languageFor(kbLang, word: w), prev: previousWord(before, currentLength: curLen), word: w)`.
 * **Long-press on a suggestion** that is not in the dictionary
   (`(engine.dictionary(lang)?.indexOfKey(TextNormalizer.key(word)) ?? -1) < 0`):
   `engine.forget(lang, word:)`, `engine.saveAsync()`, update suggestions.
 * **Keyboard disappears** (`viewWillDisappear`) / field finished: `engine.saveAsync()`.
 * **Memory warning:** `engine.trimMemory(keeping: kbLang)`.
 * **Swipe (glide) typing:** build `SwipeDecoder(codes: rects:)` from the letter keys of the
   layout shown (codes = primary + alternative character codes of each key, rects = key frames
   in keyboard-view points); rebuild when the layout or the keyboard width changes. Skip swipe if
   `!decoder.isUsable()`. On finger-up pass the touch path: `xs`/`ys` = touch x/y of every
   sampled point, in the same coordinate space as the rects (`count` = number of points, ≥ 2).
   ```
   guard let dict = engine.dictionary(kbLang) else { showDictionaryLoadingToast(); return }
   let words = decoder.decode(xs: xs, ys: ys, count: n, dict: dict, engine: engine,
                              lang: kbLang, prevWord: prev, max: 3)
   ```
   Insert `words[0]` (capitalized / upper-cased if shift / caps lock on English), preceded by a
   space if the cursor touches a word or a sentence punctuation, followed by an auto-space;
   `engine.learn(kbLang, prev: prev, word: words[0])` (uncapitalized), then show `words` on the
   strip as alternatives (picking one replaces the inserted word).
 */
public final class PredictionEngine {

    public static let EN = "en", FA = "fa", CKB = "ckb"

    private static var sInstance: PredictionEngine?
    private static let instanceLock = NSLock()

    /// The shared engine (created on first call; later arguments are ignored).
    public static func get(historyDirectory: URL?, bundle: Bundle = .main) -> PredictionEngine {
        instanceLock.lock(); defer { instanceLock.unlock() }
        if let e = sInstance { return e }
        let e = PredictionEngine(historyDirectory: historyDirectory, bundle: bundle)
        sInstance = e
        return e
    }

    private let bundle: Bundle?                 // nil in unit tests: dictionaries are supplied directly
    private let historyDirectory: URL?
    private let bg = DispatchQueue(label: "com.kurdikeyboard.predict", qos: .utility)
    private let dictLock = NSLock()
    private var dicts: [String: WordDictionary] = [:]
    private var loading: Set<String> = []
    private let histLock = NSLock()
    private var histories: [String: UserHistory] = [:]

    /// Called on the main queue with the language when a dictionary finished loading
    /// (e.g. to refresh the suggestion strip). Android just waited for the next key.
    public var onDictionaryLoaded: ((String) -> Void)?

    /// - Parameters:
    ///   - historyDirectory: folder for `history_<lang>.txt` (nil = history kept in memory only)
    ///   - bundle: where `<lang>.words` is found; nil = never load automatically (use `putDictionary`)
    public init(historyDirectory: URL?, bundle: Bundle? = .main) {
        self.historyDirectory = historyDirectory
        self.bundle = bundle
    }

    func putDictionary(_ d: WordDictionary) {
        dictLock.lock(); defer { dictLock.unlock() }
        dicts[d.lang] = d
    }

    private func loadedDictionary(_ lang: String) -> WordDictionary? {
        dictLock.lock(); defer { dictLock.unlock() }
        return dicts[lang]
    }

    /// Starts loading a language in the background (no-op if loaded or loading).
    public func preload(_ lang: String) {
        guard let bundle = bundle else { return }
        dictLock.lock()
        if dicts[lang] != nil || loading.contains(lang) { dictLock.unlock(); return }
        loading.insert(lang)
        dictLock.unlock()
        bg.async { [weak self] in
            guard let self = self else { return }
            var ok = false
            if let d = try? WordDictionary.load(lang: lang, bundle: bundle) {
                self.dictLock.lock()
                self.dicts[lang] = d
                self.dictLock.unlock()
                _ = self.history(lang)
                ok = true
            }
            self.dictLock.lock()
            self.loading.remove(lang)
            self.dictLock.unlock()
            if ok {
                DispatchQueue.main.async { [weak self] in self?.onDictionaryLoaded?(lang) }
            }
        }
    }

    /// The dictionary, or nil while it is still loading.
    public func dictionary(_ lang: String) -> WordDictionary? {
        let d = loadedDictionary(lang)
        if d == nil { preload(lang) }
        return d
    }

    /// Drops loaded dictionaries except `lang` (they reload on demand). For memory warnings.
    public func trimMemory(keeping lang: String?) {
        dictLock.lock(); defer { dictLock.unlock() }
        dicts = dicts.filter { $0.key == lang }
    }

    func history(_ lang: String) -> UserHistory {
        histLock.lock(); defer { histLock.unlock() }
        if let h = histories[lang] { return h }
        let url = historyDirectory?.appendingPathComponent("history_\(lang).txt", isDirectory: false)
        let h = UserHistory(fileURL: url)
        histories[lang] = h
        return h
    }

    /// Picks the dictionary language for a word typed while the keyboard is in `keyboardLang`.
    public static func languageFor(_ keyboardLang: String, word: String?) -> String {
        if let word = word, !word.isEmpty {
            if TextNormalizer.hasLatinLetter(word) { return EN }
            var arabic = false
            for c in word.utf16 where TextNormalizer.isArabicScript(c) { arabic = true; break }
            if arabic {
                if TextNormalizer.hasKurdishOnlyLetter(word) { return CKB }
                return keyboardLang == CKB ? CKB : FA
            }
        }
        return keyboardLang
    }

    // MARK: - learning

    /// strings Java's `equalsIgnoreCase("i")` / `("a")` accept
    private static let singleLetterWords: Set<String> = ["i", "I", "\u{130}", "\u{131}", "a", "A"]

    public func learn(_ lang: String, prev: String?, word: String?) {
        guard let word = word else { return }
        if word.utf16.count < 2 && word != "\u{648}" && !PredictionEngine.singleLetterWords.contains(word) { return }
        let w = lang == PredictionEngine.EN ? normalizeEnglishCase(word) : word
        history(lang).learn(prev: prev, word: w)
    }

    public func forget(_ lang: String, word: String) {
        history(lang).forget(lang == PredictionEngine.EN ? normalizeEnglishCase(word) : word)
    }

    public func clearHistory() {
        for l in [PredictionEngine.EN, PredictionEngine.FA, PredictionEngine.CKB] { history(l).clear() }
    }

    public func saveAsync() {
        bg.async { [weak self] in
            guard let self = self else { return }
            self.histLock.lock()
            let copy = Array(self.histories.values)
            self.histLock.unlock()
            for h in copy { h.save() }   // UserHistory locks itself; typing is not blocked
        }
    }

    /// true if the word is in the dictionary or typed by the user at least twice
    public func isKnown(_ lang: String, word: String) -> Bool {
        if let d = loadedDictionary(lang), d.indexOfKey(units: TextNormalizer.keyUnits(of: word)) >= 0 { return true }
        return history(lang).count(lang == PredictionEngine.EN ? normalizeEnglishCase(word) : word) >= 2
    }

    /// "Hello" stays "Hello" only if the dictionary has no lowercase form
    private func normalizeEnglishCase(_ w: String) -> String {
        let lower = w.lowercased()
        if lower == w { return w }
        if let d = loadedDictionary(PredictionEngine.EN), d.indexOfKey(units: Array(lower.utf16)) >= 0 { return lower }
        // sentence-initial capital: learn the lower-case word
        let u = Array(w.utf16)
        if u.count > 1 {
            let rest = String(decoding: u[1...], as: UTF16.self)
            if rest == rest.lowercased() { return lower }
        }
        return w
    }

    // MARK: - suggestions

    /**
     Suggestions for the word being typed.

     - Parameters:
       - prev: the word before the current one (may be nil)
       - typed: the part of the current word left of the cursor ("" → next-word prediction)
     - Returns: at most `max` words, best first. The typed word itself is included (as the first
       entry) when it is not a known word, so the user can keep it.
     */
    public func suggest(_ lang: String, prev: String?, typed: String?, max limit: Int) -> [String] {
        var out: [String] = []
        let dict = dictionary(lang)
        let hist = history(lang)

        guard let typed = typed, !typed.isEmpty else {
            guard let prev = prev, !prev.isEmpty else { return out }
            let next = hist.following(prev).sorted { a, b in a.value != b.value ? a.value > b.value : a.key < b.key }
            for e in next {
                if out.count >= limit { break }
                out.append(e.key)
            }
            return out
        }

        let key = TextNormalizer.keyUnits(of: typed)
        if key.isEmpty { return out }
        var cands: [String: Double] = [:]
        var nextCounts: [String: Int] = [:]
        if let prev = prev, !prev.isEmpty { nextCounts = hist.following(prev) }

        if let dict = dict {
            // 1. completions
            for pos in dict.prefixRange(units: key) {
                let i = dict.wordAtSorted(pos)
                let w = dict.word(i)
                var s = Double(dict.freq(i)) + PredictionEngine.userBoost(hist.count(w), nextCounts[w])
                let kLen = dict.keyLength(i)       // the key starts with `key`: equal iff same length
                if kLen == key.count { s += 35 }                                    // exactly what was typed
                else { s -= Double(Swift.min(30, 3 * (kLen - key.count))) }         // prefer shorter completions
                PredictionEngine.add(&cands, w, s)
            }
            // 2. corrections (one or two typos)
            if key.count >= 2 { corrections(dict, hist, key, nextCounts, &cands) }
        }

        // 3. words the user typed before
        for e in hist.allWords() {
            let k = e.key
            if !k.starts(with: key) { continue }
            let inDict = dict.map { $0.indexOfKey(units: k) >= 0 } ?? false
            if !inDict && e.count < 2 { continue }   // unknown words count after the 2nd use
            var s = 120 + PredictionEngine.userBoost(e.count, nextCounts[e.word])
            if k.count == key.count { s += 35 }
            PredictionEngine.add(&cands, e.word, s)
        }

        // best first (ties: alphabetical, Java's order came from HashMap iteration)
        let list = cands.sorted { a, b in a.value != b.value ? a.value > b.value : a.key < b.key }

        let known = isKnown(lang, word: typed)
        if !known { out.append(typed) }
        for c in list {
            if out.count >= limit { break }
            let w = PredictionEngine.applyCase(lang, typed: typed, word: c.key)
            if !out.contains(w) { out.append(w) }
        }
        return out
    }

    private static func userBoost(_ count: Int, _ bigram: Int?) -> Double {
        var s = 0.0
        if count > 0 { s += Swift.min(70.0, 25 * log(1 + Double(count)) / log(2.0)) }
        if let b = bigram, b > 0 { s += Swift.min(90.0, 40 * log(1 + Double(b)) / log(2.0)) }
        return s
    }

    private static func add(_ m: inout [String: Double], _ w: String, _ s: Double) {
        if let old = m[w] {
            if s > old { m[w] = s }
        } else {
            m[w] = s
        }
    }

    private func corrections(_ dict: WordDictionary, _ hist: UserHistory, _ key: [UInt16],
                             _ nextCounts: [String: Int], _ cands: inout [String: Double]) {
        let maxDist = key.count >= 6 ? 2 : 1
        let penalty: Double = key.count <= 3 ? 120 : key.count <= 5 ? 85 : 70
        // typos rarely hit the first letter: scan words starting with the same letter
        let r = dict.prefixRange(units: [key[0]])
        var found: [(word: Int, d: Int)] = []
        key.withUnsafeBufferPointer { keyBuf in
            dict.keyStorage.withUnsafeBufferPointer { kb in
                var pos = r.lowerBound
                var scanned = 0
                while pos < r.upperBound && scanned < 15000 {
                    defer { pos += 1; scanned += 1 }
                    let i = dict.wordAtSorted(pos)
                    let kr = dict.keyRange(i)
                    if abs(kr.count - keyBuf.count) > maxDist { continue }
                    let k = UnsafeBufferPointer(rebasing: kb[kr])
                    if k.starts(with: keyBuf) { continue }   // already a completion
                    let d = PredictionEngine.distance(keyBuf, k, maxDist)
                    if d > maxDist { continue }
                    found.append((word: i, d: d))
                }
            }
        }
        for f in found {
            let w = dict.word(f.word)
            let s = Double(dict.freq(f.word)) - penalty * Double(f.d)
                + PredictionEngine.userBoost(hist.count(w), nextCounts[w])
            PredictionEngine.add(&cands, w, s)
        }
    }

    /// Damerau-Levenshtein distance (on UTF-16 units) with early exit once it exceeds max.
    public static func distance(_ a: String, _ b: String, _ max: Int) -> Int {
        let ua = Array(a.utf16), ub = Array(b.utf16)
        return ua.withUnsafeBufferPointer { pa in
            ub.withUnsafeBufferPointer { pb in distance(pa, pb, max) }
        }
    }

    static func distance(_ a: UnsafeBufferPointer<UInt16>, _ b: UnsafeBufferPointer<UInt16>, _ maxD: Int) -> Int {
        let n = a.count, m = b.count
        if abs(n - m) > maxD { return maxD + 1 }
        var prev2 = [Int](repeating: 0, count: m + 1)
        var prev = [Int](repeating: 0, count: m + 1)
        var cur = [Int](repeating: 0, count: m + 1)
        for j in 0...m { prev[j] = j }
        var i = 1
        while i <= n {
            cur[0] = i
            var rowMin = cur[0]
            let ca = a[i - 1]
            var j = 1
            while j <= m {
                let cb = b[j - 1]
                let cost = ca == cb ? 0 : 1
                var v = Swift.min(Swift.min(prev[j] + 1, cur[j - 1] + 1), prev[j - 1] + cost)
                if i > 1 && j > 1 && ca == b[j - 2] && a[i - 2] == cb {
                    v = Swift.min(v, prev2[j - 2] + 1)
                }
                cur[j] = v
                if v < rowMin { rowMin = v }
                j += 1
            }
            if rowMin > maxD { return maxD + 1 }
            swap(&prev2, &prev)   // prev2 <- prev
            swap(&prev, &cur)     // prev <- cur, cur <- old prev2 (reused)
            i += 1
        }
        return prev[m]
    }

    /// Keeps the case the user started with: "Hel" → "Hello", "HEL" → "HELLO".
    public static func applyCase(_ lang: String, typed: String, word: String) -> String {
        guard lang == EN, let first = typed.utf16.first else { return word }
        let firstUpper = Unicode.Scalar(UInt32(first))?.properties.isUppercase ?? false
        let allUpper = typed.utf16.count > 1 && typed == typed.uppercased() && typed != typed.lowercased()
        if allUpper { return word.uppercased() }
        if firstUpper { return TextNormalizer.capitalize(word) }
        return word
    }
}

// MARK: - text helpers for the keyboard (ports of the private helpers of the Android service)

public extension PredictionEngine {

    /// UTF-16 length of the run of word characters at the end of `s`.
    static func trailingWordLength(_ s: String) -> Int {
        let u = Array(s.utf16)
        var i = u.count
        while i > 0 && TextNormalizer.isWordChar(u[i - 1]) { i -= 1 }
        return u.count - i
    }

    /// UTF-16 length of the run of word characters at the start of `s`.
    static func leadingWordLength(_ s: String) -> Int {
        var n = 0
        for c in s.utf16 {
            if !TextNormalizer.isWordChar(c) { break }
            n += 1
        }
        return n
    }

    /// The last `length` UTF-16 units of `s` (e.g. the word being typed).
    static func suffix(_ s: String, utf16Length length: Int) -> String {
        let u = Array(s.utf16)
        let l = Swift.max(0, Swift.min(length, u.count))
        return String(decoding: u[(u.count - l)...], as: UTF16.self)
    }

    /// The word before the current one, if only spaces separate them.
    /// `currentLength` = UTF-16 length of the current word at the end of `before`.
    static func previousWord(_ before: String, currentLength: Int) -> String? {
        let u = Array(before.utf16)
        let end = Swift.max(0, u.count - Swift.max(0, currentLength))
        var i = end
        while i > 0 && u[i - 1] == 0x20 { i -= 1 }
        if i == end && currentLength > 0 { return nil }  // no space between: not a separate word
        let wordEnd = i
        while i > 0 && TextNormalizer.isWordChar(u[i - 1]) { i -= 1 }
        if i == wordEnd { return nil }
        return String(decoding: u[i..<wordEnd], as: UTF16.self)
    }
}
