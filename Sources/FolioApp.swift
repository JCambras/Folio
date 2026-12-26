import AppKit
import SwiftUI
import Foundation

@main
enum Main {
    @MainActor static func main() async{
        if CommandLine.arguments.contains("--verify") {
            do{try await verify();print("PASS: Folio launched, processed files and mixed the bundled lesson.")}
            catch{FileHandle.standardError.write(Data(("Verification failed: "+String(describing:error)+"\n").utf8));exit(1)}
        }else{
            FolioApp.main()
        }
    }
    static func verify()async throws {
        let root=FileManager.default.temporaryDirectory.appendingPathComponent("FolioCheck-"+UUID().uuidString)
        try FileManager.default.createDirectory(at:root,withIntermediateDirectories:true)
        defer {try? FileManager.default.removeItem(at:root)}
        guard MediaTool.url != nil else{throw FolioError("Missing media tools.")}
        let files=(0..<3).compactMap{Bundle.main.url(forResource:"demo-\($0)",withExtension:"mp3")}
        guard files.count==3,Bundle.main.url(forResource:"Folio",withExtension:"icns") != nil else{throw FolioError("Missing sample or icon.")}
        guard Mona.isAvailable else{throw FolioError("Missing typeface.")}
        var demo=Episode.demo
        let text=root.appendingPathComponent("Test.txt")
        try demo.pieces[0].text.write(to:text,atomically:true,encoding:.utf8)
        let pieces=try await Importer.read(text){_ in }
        guard !pieces.isEmpty,requestedSeconds("18:30")==1110,requestedSeconds("0")==nil else{throw FolioError("Material or timing check failed.")}
        let output=root.appendingPathComponent("Original.mp3")
        let times=try await FolioAudio.mix(files,to:output,speed:1)
        demo.duration=try FolioAudio.duration(output)
        let envelope = await FolioAudio.waveform(output, duration: demo.duration)
        guard envelope.count > 300, (envelope.max() ?? 0) - (envelope.min() ?? 0) > 0.1 else {
            throw FolioError("Could not read the waveform of the sample.")
        }
        let encoder=JSONEncoder()
        let roundtrip=try JSONDecoder().decode(Episode.self,from:encoder.encode(demo))
        guard times.count==3,(87...98).contains(roundtrip.duration),roundtrip.transcript(true).contains("median") else{throw FolioError("Incomplete mix.")}
        print("Original lesson — "+stamp(demo.duration)+" in "+String(times.count)+" chapters")
        if let dir=ProcessInfo.processInfo.environment["FOLIO_VERIFY_OUTPUT"]{
            try FileManager.default.copyItem(at:output,to:URL(fileURLWithPath:dir).appendingPathComponent("Folio-Sample.mp3"))
        }
    }
}
final class Lifecycle:NSObject,NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification:Notification){
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps:true)
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool{true}
}
struct FolioApp:App{
    @NSApplicationDelegateAdaptor(Lifecycle.self) var delegate
    @StateObject private var vm=Studio()
    var body:some Scene{
        Window("Folio",id:"studio"){
            RootView(vm:vm)
        }.defaultSize(width:1110,height:738).windowStyle(.hiddenTitleBar)
        .commands{
            CommandGroup(replacing:.newItem){
                Button("New Episode"){vm.home()}.keyboardShortcut("n").disabled(vm.active || vm.panel != nil)
                Button("Add Files…"){vm.home();vm.browse()}.keyboardShortcut("o").disabled(vm.active || vm.panel != nil)
                Button("Paste Source"){vm.paste()}.keyboardShortcut("v",modifiers:[.command,.shift]).disabled(vm.page != .create || vm.active || vm.panel != nil)
            }
            CommandGroup(replacing:.appSettings){
                Button("Voice Settings…"){vm.openVoices()}.keyboardShortcut(",").disabled(vm.active || vm.panel != nil)
            }
            CommandMenu("Studio"){
                Button("Host Studio…"){vm.shows()}.keyboardShortcut("p",modifiers:[.command,.shift]).disabled(vm.active || vm.panel != nil)
                Button("Episode Preferences…"){vm.panel = .options}.disabled(vm.active || vm.panel != nil)
                Button("Play Sample"){vm.sample()}.disabled(vm.active || vm.panel != nil)
            }
        }
    }
}
