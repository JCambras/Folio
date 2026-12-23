// Appended to an ephemeral, offline copy of Eleven.swift by check.sh.

final class VoiceFixtureURLProtocol: URLProtocol {
    static var cancelAfterWrite = false
    static func afterWrite() {
        if cancelAfterWrite { withUnsafeCurrentTask { $0?.cancel() } }
    }
    static var responseCode=200
    static var seen: [URLRequest] = []
    static var bytes=Data([255,251]+Array(repeating:1,count:126))
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() {
        Self.seen.append(request)
        let url=request.url!
        precondition(url.host == "api.elevenlabs.io" || url.host == "storage.googleapis.com")
        var data=Self.bytes
        if url.path == "/v2/voices" {
            precondition(url.query!.contains("include_custom_rates=false"))
            if url.query!.contains("next_page_token=") {
                data=Data(#"{"voices":[{"voice_id":"voiceB","name":"Annika - Warm","category":"premade","preview_url":"https://storage.googleapis.com/a.mp3"},{"voice_id":"voiceA","name":"Adam - Smooth"}],"has_more":false}"#.utf8)
            } else {
                data=Data(#"{"voices":[{"voice_id":"voiceA","name":"Adam - Smooth","is_legacy":false}],"has_more":true,"next_page_token":"page2"}"#.utf8)
            }
        }
        if Self.responseCode != 200 {
            data=Data(#"{"detail":{"status":"unknown_error","message":"PRIVATE_DONOTLOG"}}"#.utf8)
        }
        let resp = HTTPURLResponse(url:url,statusCode:Self.responseCode,httpVersion:nil,headerFields:["Content-Type":"audio/mpeg"])!
        client!.urlProtocol(self,didReceive:resp,cacheStoragePolicy:.notAllowed)
        client!.urlProtocol(self,didLoad:data)
        client!.urlProtocolDidFinishLoading(self)
    }
}

struct ElevenFixtures {
 static func main() async throws {
    let key = "dummy-test"
    let lines = [SpokenLine(host:0,text:"Hi."), SpokenLine(host:1,text:"This is my question?")]
    let request = try Eleven.speechRequest(lines, voiceA:"abc", voiceB:"def", solo:false,key:key)
    precondition(request.url!.host == "api.elevenlabs.io")
    precondition(request.url!.path == "/v1/text-to-dialogue")
    precondition(request.url!.query! == "output_format=mp3_44100_128")
    precondition(request.value(forHTTPHeaderField:"xi-api-key") == key)
    precondition(!request.url!.absoluteString.contains(key))
    precondition(!String(decoding:request.httpBody!,as:UTF8.self).contains(key))
    let body = try JSONSerialization.jsonObject(with: request.httpBody!) as! [String:Any]
    precondition(body["model_id"] as? String == "eleven_v4")
    let turns=body["inputs"] as! [[String:String]]
    precondition(turns.map{$0["voice_id"]!} == ["abc","def"])
    precondition(turns.map{$0["text"]!} == lines.map(\.text))
    precondition(Eleven.estimatedCredits(lines,solo:false)==23)
    let solo = try Eleven.speechRequest(lines,voiceA:"abc",voiceB:"",solo:true,key:key)
    precondition(solo.url!.path == "/v1/text-to-speech/abc")
    let text = try JSONSerialization.jsonObject(with:solo.httpBody!) as! [String:String]
    precondition(text["model_id"]=="eleven_v4")
    precondition(text["text"]=="Hi.\nThis is my question?")
    precondition(Eleven.estimatedCredits(lines,solo:true)==24)
    print("PASS dialogue, solo, correct voices, estimated credit counts, no key in URL or body")
    for (input,a,b,k) in [([], "abc", "def",key), (lines, "a/b", "def",key), (lines,"abc","abc",key), (lines,"","def",key), (lines,"abc","def","line\nbreak"),([SpokenLine(host:0,text:String(repeating:"A",count:2001))],"abc","def",key)] {
        do {
            _ = try Eleven.speechRequest(input,voiceA:a,voiceB:b,solo:false,key:k)
            fatalError("should throw")
        } catch is FolioError {}
    }
    print("PASS validation of bad voices, empty text, long requests, unsafe headers")
    let catalog = try await Eleven.voices(key:key)
    precondition(catalog.count==2 && VoiceFixtureURLProtocol.seen.count==2)
    precondition(catalog.first!.display=="Adam - Smooth")
    precondition(catalog.last!.preference("annika") > catalog.first!.preference("annika"))
    _ = try await Eleven.sample(catalog.last!.preview!)
    precondition(VoiceFixtureURLProtocol.seen.last!.value(forHTTPHeaderField:"xi-api-key")==nil)
    print("PASS paged voice retrieval, duplicate filtering, voice choice, key-free sample request")
    let url = FolioPaths.root.appendingPathComponent("http-mock.mp3")
    try? FileManager.default.removeItem(at:url)
    try await Eleven.render(lines,voiceA:"abc",voiceB:"def",solo:false,to:url)
    let preview = try Eleven.speechPreview(lines,voiceA:"abc",voiceB:"def",solo:false)
    let intercepted = VoiceFixtureURLProtocol.seen.last!
    precondition(intercepted.url == preview.destination)
    if let stream = intercepted.httpBodyStream {
        stream.open()
        defer { stream.close() }
        var bytes = Data()
        var buffer = [UInt8](repeating:0,count:4096)
        while true {
            let count = stream.read(&buffer,maxLength:4096)
            precondition(count >= 0)
            if count == 0 { break }
            bytes.append(contentsOf:buffer.prefix(count))
        }
        precondition(bytes == preview.body)
    } else {
        precondition(intercepted.httpBody == preview.body)
    }
    precondition(!preview.display.contains(key) && preview.display.contains("abc") && preview.display.contains("def"))
    precondition(preview.display.contains("This is my question?"))
    let narration = try Eleven.speechPreview(lines,voiceA:"abc",voiceB:"unused",solo:true)
    precondition(narration.destination == solo.url && narration.body == solo.httpBody)
    precondition(narration.display.contains("/text-to-speech/abc") && !narration.display.contains("unused"))
    print("PASS credential-free narration preview matches intercepted request")
    let got=try Data(contentsOf:url)
    precondition(got==VoiceFixtureURLProtocol.bytes)
    try FileManager.default.removeItem(at:url)
    var expectedCount=VoiceFixtureURLProtocol.seen.count
    for code in [400,401,402,403,404,422,429,500,502,503] {
        VoiceFixtureURLProtocol.responseCode=code
        do {
            try await Eleven.render(lines,voiceA:"abc",voiceB:"def",solo:false,to:url)
            fatalError("HTTP failure accepted")
        } catch let error as FolioError {
            precondition(!error.message.contains("DONOTLOG"))
            precondition(!FileManager.default.fileExists(atPath:url.path))
        }
        expectedCount+=1
        precondition(VoiceFixtureURLProtocol.seen.count == expectedCount)
    }
    print("PASS single submit, atomic save, 10 HTTP error scenarios without leaked detail or retries")
    VoiceFixtureURLProtocol.responseCode=200
    VoiceFixtureURLProtocol.bytes=Data("bad".utf8)
    do {
        try await Eleven.render(lines,voiceA:"abc",voiceB:"def",solo:true,to:url)
        fatalError("bad audio accepted")
    } catch is FolioError {}
    precondition(!FileManager.default.fileExists(atPath:url.path))
    let error=Eleven.serviceError(401,data:Data(#"{"detail":{"status":"quota_exceeded","message":"PRIVATE"}}"#.utf8),synthesis:true)
    precondition(error.message.contains("credits"))
    print("PASS malformed recording rejected and insufficient credits identified")
 }
}
