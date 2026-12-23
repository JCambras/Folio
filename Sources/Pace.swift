import Foundation

/// How quickly the listener's ElevenLabs voices read, measured from finished recordings.
/// Folio plans at 145 words a minute until it has heard them. Mac voices take their pace from
/// Folio, so they have nothing to teach it.
enum Pace {
    static let standard = 145.0
    static let store = "paces"
    /// Enough to follow a voice, few enough that a changed voice soon takes over.
    private static let memory = 3_000.0

    static func planned(_ voices: String?) -> Double { learned(voices) ?? standard }

    static func learned(_ voices: String?) -> Double? {
        guard let voices, let heard = all[voices], heard.count == 2, heard[0] >= 30, heard[1] > 0 else { return nil }
        return min(plausible.upperBound,max(plausible.lowerBound,heard[0] * 60 / heard[1]))
    }

    static func hear(words: Int, seconds: Double, voices: String?) {
        guard let voices, words >= 15, seconds > 0, plausible.contains(Double(words) * 60 / seconds) else { return }
        let past = all[voices].flatMap { $0.count == 2 ? $0 : nil } ?? [0,0]
        let total = [past[0] + Double(words),past[1] + seconds]
        let keep = min(1,memory / total[0])
        var next = all
        next[voices] = total.map { $0 * keep }
        UserDefaults.standard.set(next,forKey:store)
    }

    private static let plausible = 80.0...240.0
    private static var all: [String:[Double]] { UserDefaults.standard.dictionary(forKey:store) as? [String:[Double]] ?? [:] }
}
