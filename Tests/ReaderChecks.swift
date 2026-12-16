// Run from the repo root with swiftc Sources/{Models,ReaderIndex}.swift Tests/ReaderChecks.swift -o /tmp/folio-reader && /tmp/folio-reader
import Foundation

@main
enum ReaderChecks {
    static func main() {
        let marks: [Double] = [0, 27.8, 63.6]
        precondition(ReaderIndex.chapter(at: 27.79, marks: marks, count: 3) == 0)
        precondition(ReaderIndex.chapter(at: 27.8, marks: marks, count: 3) == 1)
        precondition(ReaderIndex.chapter(at: 95, marks: marks, count: 3) == 2)
        precondition(ReaderIndex.chapter(at: 95, marks: marks, count: 2) == 1)
        precondition(ReaderIndex.chapter(at: 0, marks: [], count: 0) == 0)
        let lines = [SpokenLine(host: 0, text: "Two words."), SpokenLine(host: 1, text: "Four across\na break.")]
        let section = SectionDraft(title: "A chapter", lines: lines, source: "Book · p. 1 | Receipts")
        let pieces = ["Book · p. 1", "Book · p. 10", "Receipts"].map { SourcePiece(label: $0, text: "Test") }
        precondition(ReaderIndex.references(for: section, in: pieces) == [pieces[0], pieces[2]])
        precondition(ReaderIndex.turnStarts(lines, from: 30, to: 60) == [30, 40])
        precondition(ReaderIndex.turnStarts(lines, from: 30, to: 10) == [30, 30])
        precondition(ReaderIndex.turnStarts([], from: 30, to: 60).isEmpty)
        let quiz = ReaderIndex.question("Who? When?\nAnswer — Janet. Yesterday.")
        precondition(quiz.prompt == "Who? When?" && quiz.answer == "Janet. Yesterday.")
        let sample = ReaderIndex.question("Total? $150.")
        precondition(sample.prompt == "Total?" && sample.answer == "$150.")
        precondition(ReaderIndex.question("Think of another example.").answer == nil)
        print("PASS: reader chapter boundaries, exact source references, turn estimates and quiz reveals.")
    }
}
