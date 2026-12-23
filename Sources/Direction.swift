import Foundation

/// Short delivery notes for Eleven v4, such as [curious]. Producer adds them to the paid
/// request alone. The saved script, transcript, guide and Mac voices never contain them.
/// A note depends only on its own exchange and chapter, so editing one chapter
/// leaves the paid audio for the others in place.
enum Direction {
    enum Mood { case lively, measured, grave }
    private enum Moment { case opening, reply, question, jolt, exclaim, reveal, turn, agree, imagine, realize, lift, settle }

    static func mood(of lines: [SpokenLine], style: String) -> Mood {
        let words = lines.flatMap { $0.text.lowercased().split { !$0.isLetter } }
        let losses = Set(griefs.filter { stem in words.contains { $0.hasPrefix(stem) } })
        if losses.count > 1 { return .grave }
        return style.lowercased().contains("executive") ? .measured : .lively
    }

    static func perform(_ lines: [SpokenLine], mood: Mood, opensEpisode: Bool, solo: Bool) -> [SpokenLine] {
        var room = Eleven.dialogueLimit - Eleven.estimatedCredits(lines,solo:solo)
        var used = [Moment:Int]()
        var heard = Set<Int>()
        var held: Moment?
        var plainLines = 0

        return lines.map { line in
            // A square bracket from the source would be performed as a note.
            let text = line.text.replacingOccurrences(of:"[",with:"(").replacingOccurrences(of:"]",with:")")
            let parts = sentences(text)
            var moments = parts.enumerated().map { moment($0.element,startsLine:$0.offset == 0) }
            if !moments.isEmpty, opensEpisode, heard.insert(line.host).inserted {
                if heard.count == 1 { moments[0] = .opening }
                else if moments[0] == nil { moments[0] = .reply }
            }
            if !moments.contains(where:{ $0 != nil }) {
                if plainLines > 1 { moments[0] = .lift }
            }
            plainLines = moments.contains { $0 != nil } ? 0 : plainLines + 1

            // A note lasts until the next one. Two hosts start fresh each turn.
            // A solo script is one passage, so each new line returns to a steady tone.
            if !solo { held = nil }
            var performed = ""
            for (index,part) in parts.enumerated() {
                var next = moments[index]
                if next == nil, let held, held != .settle,
                   held == .question || held == .jolt || (solo && index == 0) { next = .settle }
                if let next, next != held {
                    let options = notes(next,mood)
                    if !options.isEmpty {
                        let note = "[" + options[used[next,default:0] % options.count] + "] "
                        if note.count <= room {
                            performed += note
                            room -= note.count
                            used[next,default:0] += 1
                            held = next
                        }
                    }
                }
                performed += part
            }
            return SpokenLine(host:line.host,text:performed)
        }
    }

    static func spokenWords(_ performed: String) -> Int {
        performed.split { $0.isWhitespace }.filter { !($0.hasPrefix("[") && $0.hasSuffix("]")) }.count
    }

    private static func moment(_ sentence: String, startsLine: Bool) -> Moment? {
        let trimmed = sentence.trimmingCharacters(in:.whitespacesAndNewlines)
        let ending = trimmed.reversed().prefix { stops.contains($0) || closers.contains($0) }
        let words = trimmed.split { $0.isWhitespace }
        if ending.contains("?") || ending.contains("？") { return words.count < 4 ? .jolt : .question }
        if ending.contains("!") || ending.contains("！") { return .exclaim }
        guard let first = words.first else { return nil }
        let word = first.lowercased().filter(\.isLetter)
        if reveals.contains(word) { return .reveal }
        if turns.contains(word) { return .turn }
        if imagines.contains(word) { return .imagine }
        guard startsLine else { return nil }
        if agreements.contains(word), first.last.map({ !$0.isLetter }) == true { return .agree }
        return word == "so" ? .realize : nil
    }

    private static func notes(_ moment: Moment, _ mood: Mood) -> [String] {
        switch (mood,moment) {
        case (.lively,.opening): ["excited"]
        case (.lively,.reply): ["eagerly"]
        case (.lively,.question): ["curious","intrigued"]
        case (.lively,.jolt): ["surprised"]
        case (.lively,.exclaim): ["excited","delighted"]
        case (.lively,.reveal): ["amazed","incredulous"]
        case (.lively,.turn): ["knowingly","thoughtfully"]
        case (.lively,.agree): ["enthusiastically"]
        case (.lively,.imagine): ["mischievously","invitingly"]
        case (.lively,.realize): ["realizing","warmly"]
        case (.lively,.lift): ["animated","warmly"]
        case (.lively,.settle): ["confidently","warmly"]

        case (.measured,.opening), (.measured,.settle): ["confidently"]
        case (.measured,.question), (.measured,.jolt): ["curious","thoughtfully"]
        case (.measured,.exclaim): ["energetically"]
        case (.measured,.reveal), (.measured,.turn): ["thoughtfully"]
        case (.measured,.reply), (.measured,.agree), (.measured,.lift): ["warmly"]
        case (.measured,_): []

        case (.grave,.opening): ["seriously"]
        case (.grave,.question), (.grave,.jolt), (.grave,.lift): ["gently","quietly"]
        case (.grave,.exclaim): ["earnestly"]
        case (.grave,.reveal), (.grave,.reply): ["quietly"]
        case (.grave,.settle): ["calmly"]
        case (.grave,_): []
        }
    }

    /// Joined together, the pieces are the original text. A small fixed rule keeps the result,
    /// and therefore paid audio, the same after a macOS update.
    private static func sentences(_ text: String) -> [String] {
        var pieces = [String](), start = text.startIndex, i = start
        while i < text.endIndex {
            guard stops.contains(text[i]) else { i = text.index(after:i); continue }
            let stop = i
            while i < text.endIndex, stops.contains(text[i]) || closers.contains(text[i]) { i = text.index(after:i) }
            let end = i
            while i < text.endIndex, text[i].isWhitespace { i = text.index(after:i) }
            guard i < text.endIndex else { break }
            guard end < i || "。！？".contains(text[stop]), !text[i].isLowercase else { continue }
            if text[stop] == "." {
                let last = text[start..<stop].split { $0.isWhitespace || closers.contains($0) || openers.contains($0) }.last ?? ""
                if last.count == 1 && last.first!.isLetter || last.contains(".") || titles.contains(last.lowercased()) { continue }
            }
            pieces.append(String(text[start..<i]))
            start = i
        }
        if start < text.endIndex { pieces.append(String(text[start...])) }
        return pieces
    }

    private static let stops: Set<Character> = [".","!","?","…","。","！","？"]
    private static let closers: Set<Character> = ["\"","”","’","'",")","»"]
    private static let openers: Set<Character> = ["\"","“","‘","'","(","«"]
    private static let titles: Set<String> = ["dr","mr","mrs","ms","prof","st","sr","jr","rev","gen","sen","rep","gov","capt","lt","col","vs","etc","no","fig","vol","ch","pp"]
    private static let reveals: Set<String> = ["suddenly","surprisingly","incredibly","remarkably","astonishingly","amazingly","nobody"]
    private static let turns: Set<String> = ["but","however","yet","except","instead"]
    private static let imagines: Set<String> = ["imagine","picture","suppose"]
    private static let agreements: Set<String> = ["exactly","right","yes","absolutely","precisely","true"]
    /// Two different signs of loss or violence in a chapter call for a quieter reading.
    private static let griefs = ["death","dead","died","dies","dying","kill","murder","genocid","massacr","suicid","cancer","grief","griev","mourn","funeral","bereav","tragic","traged","atrocit","holocaust","enslav","slaver","famine","starv","victim","casualt","abuse","assault","tortur","lynch","terroris"]
}
