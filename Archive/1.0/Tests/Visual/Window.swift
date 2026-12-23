import AppKit
import Foundation

@main
@MainActor
final class VisualCheck: NSObject, NSApplicationDelegate {
    private var window: NSWindow!
    private var display: NSTextView!
    private var report = ""
    private let output = Bundle.main.bundleURL.deletingLastPathComponent().appendingPathComponent("FolioVisionCheck.log")
    static func main() {
        let app = NSApplication.shared
        let delegate = VisualCheck()
        app.setActivationPolicy(.regular)
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool { true }
    func applicationDidFinishLaunching(_ notification: Notification) {
        window = NSWindow(contentRect:NSRect(x:0,y:0,width:790,height:620),styleMask:[.titled,.closable,.resizable,.miniaturizable],backing:.buffered,defer:false)
        window.title = "Folio Vision Check · Running"
        let scroller = NSScrollView(frame:window.contentView!.bounds)
        scroller.hasVerticalScroller = true
        scroller.autoresizingMask = [.width,.height]
        display = NSTextView(frame:scroller.bounds)
        display.isEditable=false
        display.isSelectable=true
        display.textContainerInset=NSSize(width:20,height:16)
        display.font = .monospacedSystemFont(ofSize:14,weight:.regular)
        display.textContainer?.widthTracksTextView=true
        display.autoresizingMask=[.width]
        display.isVerticallyResizable=true
        scroller.documentView=display
        window.contentView=scroller
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps:true)
        push("Folio · Local visual checks")
        push("Synthetic fixtures only. Looking for soup, evaporates and tea.")
        Task { await runChecks() }
    }
    private func push(_ message:String) {
        report += message + "\n"
        display.string = report
        display.scrollToEndOfDocument(nil)
        try? report.write(to:output,atomically:true,encoding:.utf8)
    }
    private func runChecks() async {
        var passes=0
        for name in ["slide.mp4","normal.png","rotated.png"] {
            let path = Bundle.main.resourceURL!.appendingPathComponent(name)
            push("\nReading \(name)…")
            do {
                let pieces=try await Importer.read(path,progress:{_ in})
                let combined=pieces.map(\.text).joined(separator:" ").lowercased()
                let hits=["soup","evaporates","tea"].filter{ combined.contains($0) }.count
                let pass = hits == 3
                if pass { passes+=1 }
                push("\(pass ? "PASS":"CHECK") · \(name) · \(hits)/3 expected terms")
                for p in pieces {
                    push("\(p.label) — \(p.text.prefix(360))")
                    if !p.warning.isEmpty {push("Warning: \(p.warning)")}
                }
            } catch { push("FAIL · \(name) · \(error.localizedDescription)") }
        }
        let final="Complete · \(passes) of 3 passed"
        push("\n"+final)
        window.title="Folio Vision Check · "+final
        push("Closing automatically in ten seconds.")
        try? await Task.sleep(nanoseconds: 10_000_000_000)
        NSApp.terminate(nil)
    }
}
