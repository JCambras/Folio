import Foundation
import SwiftUI
import Security
import AVFoundation

// Keep the key out of project state, preferences and disk caches. macOS's login
// keychain works with both a locally signed build and a Developer ID release.
private enum ElevenKeychain {
    private static var query: [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: (Bundle.main.bundleIdentifier ?? "app.folio.studio") + ".elevenlabs",
         kSecAttrAccount as String: "Folio ElevenLabs API"]
    }

    static var present: Bool { SecItemCopyMatching(query as CFDictionary, nil) == errSecSuccess }

    static func read() throws -> String {
        var request = query
        request[kSecReturnData as String] = true
        request[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let result = SecItemCopyMatching(request as CFDictionary, &item)
        if result == errSecItemNotFound { throw FolioError("Connect ElevenLabs in Voice settings first.") }
        guard result == errSecSuccess, let data = item as? Data,
              let value = String(data: data, encoding: .utf8), !value.isEmpty else {
            throw FolioError("Folio couldn’t open your saved key. Unlock your login keychain or replace the key in Voice settings.")
        }
        return value
    }

    static func store(_ value: String) throws {
        let fields: [String: Any] = [kSecValueData as String: Data(value.utf8)]
        var status = SecItemUpdate(query as CFDictionary, fields as CFDictionary)
        if status == errSecItemNotFound {
            var item = query
            item[kSecAttrLabel as String] = "Folio · ElevenLabs"
            item[kSecValueData as String] = Data(value.utf8)
            status = SecItemAdd(item as CFDictionary, nil)
        }
        guard status == errSecSuccess else {
            throw FolioError("Keychain couldn’t save your key. Unlock your login keychain and allow access for Folio.")
        }
    }

    static func remove() throws {
        let code = SecItemDelete(query as CFDictionary)
        guard code == errSecSuccess || code == errSecItemNotFound else {
            throw FolioError("Keychain didn’t remove your key. Unlock it and try again.")
        }
    }
}

private final class DirectRequests: NSObject, URLSessionTaskDelegate {
    // An authenticated request should never be redirected or resubmitted.
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

private struct ElevenVoice: Decodable, Identifiable {
    let voice_id: String
    let name: String?
    let category: String?
    let preview_url: String?
    struct Labels: Decodable { let language: String? }
    let labels: Labels?
    let is_legacy: Bool?
    var id: String { voice_id }
    var display: String {
        let title = (name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return title.isEmpty ? "Voice " + id.suffix(5) : title
    }
    var preview: URL? {
        guard let value = preview_url, let url = URL(string: value), url.scheme == "https",
              url.user == nil, url.password == nil, let host = url.host?.lowercased(),
              host.hasSuffix(".elevenlabs.io") || host == "elevenlabs.io" ||
              host == "storage.googleapis.com" || host.hasSuffix(".storage.googleapis.com") ||
              host.hasSuffix(".cloudfront.net") || host.hasSuffix(".elevenlabs.com") else { return nil }
        return url
    }
    func preference(_ target: String) -> Int {
        let words = display.lowercased().split { !$0.isLetter && !$0.isNumber }
        let match = words.first.map(String.init) == target
        let language = labels?.language?.lowercased()
        return (match ? 100 : 0) + (category == "premade" ? 8 : 0)
            + (language == "en" || language == "english" ? 5 : 0) + (is_legacy == true ? 0 : 3)
    }
}

private struct ElevenVoicePage: Decodable {
    let voices: [ElevenVoice]
    let has_more: Bool
    let next_page_token: String?
}

enum Eleven {
    static var hasKey: Bool { ElevenKeychain.present }

    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.urlCredentialStorage = nil
        config.httpCookieStorage = nil
        config.httpShouldSetCookies = false
        config.requestCachePolicy = .reloadIgnoringLocalCacheData
        config.timeoutIntervalForRequest = 180
        config.timeoutIntervalForResource = 300
        return URLSession(configuration: config, delegate: DirectRequests(), delegateQueue: nil)
    }()

    static let model = "eleven_v4"
    /// ElevenLabs asks for no more than this in one dialogue, delivery notes included.
    static let dialogueLimit = 2_000

    static func estimatedCredits(_ lines: [SpokenLine], solo: Bool) -> Int {
        let count = lines.reduce(0) { $0 + $1.text.unicodeScalars.count }
        return count + (solo ? max(0,lines.count - 1) : 0)
    }

    private static func validID(_ id: String) -> Bool {
        !id.isEmpty && id.utf8.count <= 128 &&
        id.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "_" || $0 == "-") }
    }

    private static func request(_ path: String, key: String, query: [URLQueryItem]) throws -> URLRequest {
        try authenticated(destination(path, query:query), key:key)
    }

    private static func destination(_ path:String, query:[URLQueryItem]) throws -> URL {
        var components = URLComponents()
        components.scheme = "https"
        components.host = "api.elevenlabs.io"
        components.path = path
        components.queryItems = query
        guard let url = components.url else { throw FolioError("Folio couldn’t prepare the request.") }
        return url
    }

    private static func authenticated(_ url:URL, key:String) throws -> URLRequest {
        guard !key.isEmpty, key.utf8.count <= 1024, key.utf8.allSatisfy({ (33...126).contains($0) }) else {
            throw FolioError("Paste the API key alone, with no quotes, spaces or line breaks.")
        }
        var req = URLRequest(url: url)
        req.setValue(key, forHTTPHeaderField: "xi-api-key")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        return req
    }

    // Only the outbound URL and JSON cross the disclosure boundary.
    struct SpeechPreview {
        let destination: URL
        let body: Data
        var display: String {
            "POST " + destination.absoluteString + "\n" + String(decoding:body,as:UTF8.self)
        }
    }

    static func speechPreview(_ lines:[SpokenLine], voiceA:String, voiceB:String, solo:Bool) throws -> SpeechPreview {
        let turns = lines.filter { !$0.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
        guard !turns.isEmpty else { throw FolioError("This section has no spoken text. Edit it before recording.") }
        guard validID(voiceA), solo || validID(voiceB) else {
            throw FolioError("Choose the missing voice in Voice settings before recording.")
        }
        guard solo || voiceA != voiceB else { throw FolioError("Choose two different voices for the conversation.") }
        guard estimatedCredits(turns, solo: solo) <= (solo ? 10_000 : dialogueLimit) else {
            throw FolioError("This exchange is too long for one request. Split the section at a sentence break.")
        }
        let url = try destination(solo ? "/v1/text-to-speech/" + voiceA : "/v1/text-to-dialogue",
                                  query:[URLQueryItem(name:"output_format",value:"mp3_44100_128")])
        var payload: [String:Any] = ["model_id":model]
        if solo {
            payload["text"] = turns.map(\.text).joined(separator:"\n")
        } else {
            payload["inputs"] = turns.map { ["text":$0.text, "voice_id":$0.host == 0 ? voiceA : voiceB] }
        }
        let body = try JSONSerialization.data(withJSONObject:payload,options:[.sortedKeys,.prettyPrinted,.withoutEscapingSlashes])
        return SpeechPreview(destination:url,body:body)
    }

    static func speechRequest(_ lines: [SpokenLine], voiceA: String, voiceB: String, solo: Bool, key: String) throws -> URLRequest {
        let preview = try speechPreview(lines,voiceA:voiceA,voiceB:voiceB,solo:solo)
        var req = try authenticated(preview.destination,key:key)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("audio/mpeg", forHTTPHeaderField: "Accept")
        req.httpBody = preview.body
        return req
    }

    // Never forward server messages, URLs, keys or text from a failed request.
    static func serviceError(_ status: Int, data: Data, synthesis: Bool) -> FolioError {
        let envelope = try? JSONSerialization.jsonObject(with: data) as? [String:Any]
        let detail = envelope?["detail"] as? [String:Any]
        let code = (detail?["status"] as? String ?? detail?["code"] as? String ?? "").lowercased()
        if status == 402 || code.contains("quota") || code.contains("credit") {
            return FolioError("ElevenLabs reports insufficient credits. Check your balance and API key limit, or choose Mac voices.")
        }
        if status == 403 || code.contains("permission") {
            return FolioError(synthesis ? "ElevenLabs denied speech generation. Check synthesis permissions, voice access and your plan." : "ElevenLabs denied voice access. Enable Voices read access on this key, then try again.")
        }
        switch status {
        case 401: return FolioError("ElevenLabs rejected this API key. Check it in your account and replace it in Voice settings.")
        case 404: return FolioError("This voice is unavailable. Refresh your voices and choose a replacement.")
        case 429: return FolioError("ElevenLabs is limiting requests. Wait a moment, then check your account before resuming.")
        case 400, 422: return FolioError(synthesis ? "ElevenLabs couldn’t use this text or voice. Try a different voice or a shorter passage." : "ElevenLabs couldn’t list voices. Refresh the list or check your API access.")
        default: return FolioError("ElevenLabs did not complete this request (HTTP \(status))." + (synthesis ? " Check your usage before resuming." : " Try refreshing later."))
        }
    }

    private static func send(_ request: URLRequest, synthesis: Bool) async throws -> Data {
        try Task.checkCancellation()
        let data: Data
        let response: URLResponse
        do { (data,response) = try await session.data(for: request) }
        catch {
            if Task.isCancelled || (error as? URLError)?.code == .cancelled { throw CancellationError() }
            throw FolioError(synthesis ? "The connection ended before Folio received the recording. Check your ElevenLabs usage before resuming." : "Couldn’t reach ElevenLabs. Check your connection and try again.")
        }
        guard let http = response as? HTTPURLResponse else { throw FolioError("Unexpected response from ElevenLabs.") }
        guard http.statusCode == 200 else { throw serviceError(http.statusCode, data:data, synthesis:synthesis) }
        return data
    }

    static func render(_ lines: [SpokenLine], voiceA: String, voiceB: String, solo: Bool, to url: URL) async throws {
        try Task.checkCancellation()
        let req = try speechRequest(lines, voiceA:voiceA, voiceB:voiceB, solo:solo, key:ElevenKeychain.read())
        let data = try await send(req, synthesis:true)
        guard data.count > 64, data.starts(with:[0x49,0x44,0x33]) ||
              (data[0] == 0xff && data[1] & 0xe0 == 0xe0) else {
            throw FolioError("The recording did not contain usable MP3 audio. Check your ElevenLabs usage before resuming.")
        }
        // Preserve a completed paid response even if cancellation was requested during the final write.
        do { try data.write(to:url, options:.atomic) }
        catch { throw FolioError("The recording arrived but could not be saved. Check free space and your ElevenLabs history before recording again.") }
    }

    fileprivate static func voices(key: String) async throws -> [ElevenVoice] {
        var token: String?
        var seen = Set<String>()
        var catalog = [String:ElevenVoice]()
        repeat {
            var query = [URLQueryItem(name:"page_size",value:"100"),
                         URLQueryItem(name:"include_custom_rates",value:"false"),
                         URLQueryItem(name:"include_total_count",value:"false")]
            if let token { query.append(URLQueryItem(name:"next_page_token",value:token)) }
            var req = try request("/v2/voices", key:key, query:query)
            req.timeoutInterval = 25
            let data = try await send(req,synthesis:false)
            let page: ElevenVoicePage
            do { page = try JSONDecoder().decode(ElevenVoicePage.self,from:data) }
            catch { throw FolioError("The format of the ElevenLabs voice list was unexpected. Please try again later.") }
            for voice in page.voices where validID(voice.id) { catalog[voice.id] = voice }
            if !page.has_more { break }
            guard let next = page.next_page_token, !next.isEmpty, seen.insert(next).inserted, seen.count < 200 else {
                throw FolioError("The voice list was incomplete. Try refreshing it.")
            }
            token = next
        } while token != nil
        guard !catalog.isEmpty else { throw FolioError("No standard-rate voices are available. Add a voice to your ElevenLabs account first.") }
        return catalog.values.sorted { $0.display.localizedStandardCompare($1.display) == .orderedAscending }
    }

    fileprivate static func sample(_ url: URL) async throws -> Data {
        // Pre-recorded samples never receive an API key or an episode script.
        var req = URLRequest(url:url)
        req.timeoutInterval = 20
        return try await send(req,synthesis:false)
    }
}

private typealias ElevenState<T> = SwiftUI.State<T>

struct VoiceSettings: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @AppStorage("voiceA") private var firstID = ""
    @AppStorage("voiceB") private var secondID = ""
    @AppStorage("voiceALabel") private var firstLabel = ""
    @AppStorage("voiceBLabel") private var secondLabel = ""
    @AppStorage("creditCap") private var cap = 0
    @AppStorage("useEleven") private var useCloud = false

    @ElevenState private var cloudTab = false
    @ElevenState private var connected = false
    @ElevenState private var typedKey = ""
    @ElevenState private var voices: [ElevenVoice] = []
    @ElevenState private var testing = false
    @ElevenState private var feedback = ""
    @ElevenState private var failure = false
    @ElevenState private var confirmingRemoval = false
    @ElevenState private var pending: Task<Void,Never>?
    @ElevenState private var preview: Task<Void,Never>?
    @ElevenState private var playingID = ""
    @ElevenState private var player: AVAudioPlayer?
    @ElevenState private var allowance = ""

    private var vermilion: Color { .ember }
    private var paper: Color { .paper }
    private var ink: Color { .ink }
    private var candidate: String { typedKey.trimmingCharacters(in:.whitespacesAndNewlines) }

    var body: some View {
        VStack(alignment:.leading, spacing:18) {
            HStack(alignment:.center) {
                Text("Voice settings").folioHeading(32)
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction).buttonStyle(InkButton(small: true))
                    .disabled(testing || (cloudTab && !candidate.isEmpty))
            }
            Picker("Voice provider", selection:Binding(get:{cloudTab},set:{ selectProvider($0) })) {
                Text("On this Mac").tag(false)
                Text("ElevenLabs").tag(true)
            }
            .labelsHidden().pickerStyle(.segmented).controlSize(.large).disabled(testing)
            ScrollView {
                VStack(alignment:.leading, spacing:16) {
                    if cloudTab {
                        keyPanel
                        if connected {
                            voicesPanel
                            allowancePanel
                        }
                    } else {
                        localPanel
                    }
                }.frame(maxWidth:.infinity,alignment:.leading).padding(.horizontal,2)
            }.scrollIndicators(.automatic)
        }
        .padding(26).frame(width:610,height:610).foregroundStyle(ink).background(paper)
        .onAppear {
            connected = Eleven.hasKey
            cloudTab = useCloud
            allowance = String(max(0,cap))
            if !connected { useCloud = false }
            if cloudTab && connected { connect() }
        }
        .onDisappear { pending?.cancel(); stopSample(); typedKey = "" }
        .alert("Remove the saved key from this Mac?",isPresented:$confirmingRemoval) {
            Button("Cancel", role:.cancel) {}
            Button("Remove key",role:.destructive) { remove() }
        } message: {
            Text("Folio will switch to Mac voices. Your episodes and ElevenLabs account will stay intact.")
        }
    }

    private var localPanel: some View {
        VStack(alignment:.leading,spacing:18) {
            Image(systemName:"waveform.circle.fill").font(.system(size:48)).foregroundStyle(vermilion).accessibilityHidden(true)
            Text("Offline narration").font(.system(size:24,weight:.medium,design:.serif))
            Text("Use the speech voices installed on this Mac. No key or voice credits are needed. Your episode script stays here.")
                .fixedSize(horizontal:false,vertical:true)
            Divider()
            Text(connected ? "Your ElevenLabs key is saved in Keychain. ElevenLabs requires an internet connection." :
                    "ElevenLabs needs an internet connection and an API key.")
                .foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            Button(connected ? "Use ElevenLabs" : "Connect ElevenLabs") { selectProvider(true) }
                .buttonStyle(.bordered).controlSize(.large)
        }.padding(22).frame(maxWidth:.infinity,alignment:.leading)
            .background(ink.opacity(0.045),in:RoundedRectangle(cornerRadius:18))
    }

    private var keyPanel: some View {
        VStack(alignment:.leading,spacing:9) {
            HStack {
                Label(connected ? "Saved in Keychain" : "Connect ElevenLabs",systemImage:connected ? "checkmark.shield" : "key")
                    .font(.headline)
                Spacer()
                if let url = URL(string:"https://elevenlabs.io/app/api/api-keys") {
                    Link("Manage API keys ↗", destination:url).foregroundStyle(vermilion)
                }
            }
            HStack {
                SecureField(connected ? "Paste a replacement key" : "Paste your ElevenLabs API key",text:$typedKey)
                    .controlSize(.large).disabled(testing)
                    .onSubmit { if !candidate.isEmpty && !testing { connect() } }
                if !typedKey.isEmpty && !testing {
                    Button { typedKey = ""; feedback = "" } label: { Image(systemName:"xmark.circle.fill") }
                        .buttonStyle(.plain).accessibilityLabel("Clear unsaved key")
                }
                if testing {
                    ProgressView().controlSize(.small)
                    Button("Cancel") { pending?.cancel() }
                } else {
                    Button(connected && candidate.isEmpty ? "Test & refresh" : "Test & save") { connect() }
                        .controlSize(.large).buttonStyle(.borderedProminent).tint(vermilion)
                        .disabled(!connected && candidate.isEmpty)
                    if connected {
                        Button { confirmingRemoval = true } label:{Image(systemName:"trash")}
                            .help("Remove saved key").accessibilityLabel("Remove saved key")
                    }
                }
            }
            if !feedback.isEmpty {
                Label(feedback,systemImage:failure ? "exclamationmark.circle" : "info.circle")
                    .font(.callout).foregroundStyle(failure ? vermilion : ink)
                    .fixedSize(horizontal:false,vertical:true).textSelection(.enabled)
            }
            if !connected || !candidate.isEmpty {
                Text("Allow voice list access and speech generation. Testing only reads available voices. Saving enables ElevenLabs for new recordings.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            }
            if !connected {
                Text("Only the finished script and selected voice IDs go to ElevenLabs for speech. Original pages, videos and style references stay on your Mac.")
                    .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            }
        }
    }

    private var voicesPanel: some View {
        VStack(alignment:.leading,spacing:9) {
            Divider()
            HStack {
                Text("Your cast").font(.headline)
                Spacer()
                Text("Standard-rate voices").font(.caption).foregroundStyle(.secondary)
            }
            row(first:true)
            row(first:false)
            Text("Solo narration uses the first voice. Preview buttons play existing samples without generating new audio. Only your script and voice IDs are sent for recording.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
        }
    }

    private func row(first: Bool) -> some View {
        let identifier = first ? firstID : secondID
        let saved = first ? firstLabel : secondLabel
        let title = first ? "Host one" : "Host two"
        let clip = voices.first { $0.id == identifier }?.preview
        let playing = playingID == identifier && !identifier.isEmpty
        return HStack(spacing:12) {
            Text(title).font(.callout.weight(.medium)).frame(width:72,alignment:.leading)
            Picker(title,selection:Binding(get:{first ? firstID : secondID},set:{newID in
                guard let choice = voices.first(where:{$0.id == newID}) else { return }
                stopSample()
                if first {
                    if secondID == choice.id { secondID = firstID; secondLabel = firstLabel }
                    firstID = choice.id; firstLabel = choice.display
                } else {
                    if firstID == choice.id { firstID = secondID; firstLabel = secondLabel }
                    secondID = choice.id; secondLabel = choice.display
                }
            })) {
                if !voices.contains(where:{ $0.id == identifier }) {
                    Text(saved.isEmpty ? "Select voice" : saved).tag(identifier)
                }
                ForEach(voices) { voice in
                    Text(voice.display + "  ·  " + voice.id.suffix(4)).tag(voice.id)
                }
            }
            .labelsHidden().lineLimit(1).disabled(voices.isEmpty || testing)
            Button {
                if playing { stopSample() }
                else if let clip { playSample(clip, id:identifier) }
            } label: {
                Image(systemName:playing ? "stop.fill" : "play.fill").frame(width:16)
            }
            .accessibilityLabel(playing ? "Stop preview" : "Preview \(title)")
            .disabled(clip == nil || testing)
            .help(clip == nil ? "No pre-recorded sample is available" : "Play this voice’s existing sample")
        }
    }

    private var allowancePanel: some View {
        VStack(alignment:.leading,spacing:9) {
            Divider()
            HStack {
                Text("Episode allowance").font(.headline)
                Spacer()
                TextField("0",text:$allowance).frame(width:95).multilineTextAlignment(.trailing)
                    .accessibilityLabel("Estimated credits per episode")
                    .onChange(of:allowance) { _,text in
                        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard clean.count <= 8, clean.utf8.allSatisfy({ (48...57).contains($0) }) else {
                            allowance = "0"
                            cap = 0
                            return
                        }
                        cap = Int(clean) ?? 0
                    }
                Text("credits").foregroundStyle(.secondary)
            }
            Text(cap > 0 ? "Pause if the episode would exceed \(cap.formatted()) estimated credits. Enter 0 to ask every time without a limit." :
                    "Ask before each paid recording. Enter a limit above zero to approve smaller estimates automatically.")
                .font(.callout).fixedSize(horizontal:false,vertical:true)
            Text("We estimate one credit per character, including the short delivery notes Folio adds for expression. Your plan’s actual charge may vary. Set a hard key quota in ElevenLabs for a firm limit.")
                .font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
        }
    }

    private func selectProvider(_ cloud: Bool) {
        stopSample()
        feedback = ""
        cloudTab = cloud
        useCloud = cloud && connected
        if !cloud { typedKey = "" }
        if cloud && connected && voices.isEmpty { connect() }
    }

    private func connect() {
        guard !testing else { return }
        stopSample()
        testing = true
        failure = false
        feedback = "Checking voice access…"
        let replacement = candidate
        pending = Task { @MainActor in
            defer { testing = false }
            do {
                let key = try replacement.isEmpty ? ElevenKeychain.read() : replacement
                let list = try await Eleven.voices(key:key)
                try Task.checkCancellation()
                if !replacement.isEmpty {
                    try ElevenKeychain.store(key)
                    // A new account must not inherit a previously granted allowance.
                    cap = 0; allowance = "0"
                }
                typedKey = ""
                connected = true
                voices = list
                let reserved = list.first(where:{$0.id == secondID}) ?? list.first(where:{$0.preference("annika") >= 100})
                let candidates = list.count > 1 ? list.filter { $0.id != reserved?.id } : list
                let first = list.first(where:{$0.id == firstID}) ?? candidates.max(by:{$0.preference("adam") < $1.preference("adam")})
                let others = list.filter { $0.id != first?.id }
                let second = others.first(where:{$0.id == secondID}) ?? others.max(by:{$0.preference("annika") < $1.preference("annika")})
                let switched = (!firstID.isEmpty && firstID != first?.id) || (!secondID.isEmpty && secondID != second?.id)
                firstID = first?.id ?? ""; firstLabel = first?.display ?? ""
                secondID = second?.id ?? ""; secondLabel = second?.display ?? ""
                if switched { cap = 0; allowance = "0" }
                useCloud = true
                if second == nil { feedback = "One voice found. Choose solo narration or add a second voice to your account." }
                else if switched { feedback = "A saved voice was unavailable. Review the new pair before recording." }
                else { feedback = "\(list.count) voices found. You can change the pair below." }
            } catch is CancellationError { feedback = "Voice check cancelled." }
            catch {
                guard !Task.isCancelled else { return }
                failure = true
                feedback = (error as? FolioError)?.message ?? "Couldn’t read your voice library. Check your connection."
            }
        }
    }

    private func remove() {
        stopSample()
        do {
            try ElevenKeychain.remove()
            connected = false; useCloud = false
            firstID = ""; secondID = ""; firstLabel = ""; secondLabel = ""
            cap = 0; allowance = "0"
            typedKey = ""; voices = []; failure = false
            feedback = "Key removed. Mac voices are active."
        } catch { failure = true; feedback = error.localizedDescription }
    }

    private func stopSample() {
        preview?.cancel(); preview = nil
        player?.stop(); player = nil; playingID = ""
    }

    private func playSample(_ url:URL,id:String) {
        stopSample()
        playingID = id
        preview = Task { @MainActor in
            do {
                let bytes = try await Eleven.sample(url)
                try Task.checkCancellation()
                let audio = try AVAudioPlayer(data:bytes)
                guard audio.play() else { throw FolioError("Playback unavailable.") }
                player = audio
                while audio.isPlaying { try await Task.sleep(for:.milliseconds(180)) }
            } catch {
                guard !Task.isCancelled else { return }
                failure = true
                feedback = "The pre-recorded sample couldn’t play. Try another voice or refresh the list."
            }
            if !Task.isCancelled { player = nil; playingID = "" }
        }
    }
}
