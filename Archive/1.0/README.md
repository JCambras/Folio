# Folio for Mac

Folio is a native SwiftUI podcast studio for a personal Apple silicon Mac running macOS 26 or later. Open Folio-Quick-Start.html for the one-page setup guide. The disk image includes everything needed for playback and MP3 creation. No developer tools are needed to use the app.

## Build the application

Use an Apple silicon Mac with Swift and the macOS 27 SDK, as shipped with the corresponding Xcode or Apple Command Line Tools. The optional image descriptions use a macOS 27 API behind an availability check. Run these commands inside the extracted Folio folder.

```sh
bash build.sh
bash Tests/check.sh
bash package.sh
```

The build stages in a private temporary folder, signs the executable and helper ad hoc, verifies both, and mixes the original lesson. The package script creates and verifies build/Folio.dmg. Set FOLIO_BUILD for a different output directory. Set FOLIO_CACHE to reuse a private compiler module cache. To test an installed bundle without creating an episode, run its Contents/MacOS/Folio executable with --verify. Set FOLIO_VERIFY_OUTPUT to an empty directory to keep the mixed sample MP3.

These are personal builds with a local ad hoc signature. A Developer ID signing identity was unavailable. The disk image has no Apple notarization, so macOS may prevent a downloaded copy from opening. The Finder metadata added to an app folder by synced storage can affect strict signature checks. Strict verification runs in a clean directory before packaging. Use a Developer ID identity and complete notarization before wider distribution.

## Where things live

- FolioApp.swift starts the app and implements the launch check. Home, Panels, Listen and Landscape implement the studio, controls, playback, original covers and script editor.
- Importer.swift handles photographs, OCR, PDFs, Word documents, captions, sampled video frames and English speech. Choose whether to download missing Apple speech assets. A subtitle track is preferred over retranscribing speech. A cropped slide, a fleeting visual, a diagram or an unfamiliar accent can produce incomplete input.
- Personas.swift analyzes up to ten reference transcripts. It scores each separately, matches speakers within each transcript and lets the listener pick which traits to use. An optional on-device pass classifies selected excerpts. The A/B audition uses a fixed teaching example and Mac voices. Keep references is off initially. Custom directions and notes may become part of a saved writing brief.
- Writer.swift selects evidence independently of the persona. It uses the local Apple model for dialogue and editing, with a guided reading when necessary. For many calculation-heavy passages it keeps complete statements from the source in order. Source links are at chapter level. They help with review and do not guarantee the accuracy of every generated sentence. A chapter can draw on selected passages from several pages. Recheck names, numbers, uncertain interpretations and important claims.
- Production.swift caches each segment by script, voice and format. Studio.swift coordinates the recorder, draft recovery and player. New cuts preserve the original episode. The player estimates the most recent exchange from chapter time and word count. The alternative explanation uses a Mac voice. A cached explanation can play again locally.
- Eleven.swift keeps the API key in the login Keychain. Connecting fetches the voice list. Preview buttons play provider samples. Cloud generation sends speech text and voice IDs, including any original passages used for a guided reading. Local documents and style files stay on the Mac. No key is included. Set the per-episode allowance to zero for individual approvals. The allowance uses estimates. A failed request may have reached the provider. Check account usage before approving an uncertain retry.
- AudioEngine.swift renders speech, joins segments, adjusts levels, optionally adds a four-note closing motif and measures playback time. FFmpeg runs as a separate executable. See Assets/Credits.txt and the accompanying license and build files. The supplied binary is for personal use here. Review corresponding source and license requirements before distributing a fork.
- Folio stores project files, the source text used for the episode, cached audio and saved shows under ~/Library/Application Support/Folio. Preferences belong to com.cambras.folio.studio. Moving an episode to Trash removes its project from the in-app library.

## Test coverage

Tests/check.sh isolates all generated files from the user's projects, forces deterministic reading mode and simulates cloud requests with an in-memory URL protocol. It checks voice selection, dialogue and solo requests, character estimates, error handling, speaker assignment, outliers, duplicate detection, saved shows, privacy, captions, spoken calculations, cancellation and actual MP3 mixing. Run the visual suite separately from a logged-in Mac desktop, using Tests/Visual/build.command and opening the resulting FolioVisionCheck.app. It creates a log beside the test bundle and quits automatically.

Tests/LongCut.swift is an additional two-stage integration test for pre-rendered speech. Compile it with Sources/Models.swift, Production.swift, Eleven.swift, Writer.swift and AudioEngine.swift. Place the bundled FFmpeg executable beside the test binary. Set FOLIO_READING_MODE=1 and FOLIO_TEST_ROOT to a new absolute scratch directory. Run once to write two episode plans and voices.json. Render one WAV for each queued utterance at its target path or provide the assembled WAV for each indicated block. Run the same binary with --mix to assemble the two episodes. This procedure can use any offline speech renderer.

## Release checks

- Played the original 92-second lesson, entered a custom time, created a new Mac-voice recording, reopened the app, verified saved playback and returned from an alternate explanation at the identical playback position. The final custom-length test before the calculation revision displayed 45 seconds for a 45-second request. A separate script test covers the revised arithmetic.
- The native visual suite found the three expected words in the original photo, a rotated photo and an MP4 slide without audio. A separate 30-second narrated MP4 yielded its spoken text and the slide-only detail that table seven ordered oysters. The OCR missed two letters of an uppercase heading. The script test verifies that timestamps stay in the source reference.
- The offline suite checked ten mixed references and ten episodes with rotating guests. It checked a renamed duplicate, a long outlier, an unlabeled speaker, sponsor removal, separate profiles and retention settings.
- Two previously generated reading scripts from the same 50 synthetic pages were voiced locally with Kokoro and mixed using the final production code. The four-chapter cut measured 299.964 seconds. The fourteen-chapter cut measured 1,199.778 seconds. The longer cut included page one's reverse calculation. A 10% discount takes $1,100 to $990. Raising that by 10% adds $99, leaving $1,089. Restoring the original $110 discount in dollars recovers the price. The shorter script omitted the $1,089 result. The deterministic tests also exercise the current writer independently of these recordings.
- No paid synthesis was attempted. Real account permissions, provider billing and voice compatibility remain unverified. AirDrop to another device, locked-screen controls, all accessibility configurations, fresh speech-model installation and every possible video or page layout have not been verified. Recordings can miss their target and Folio displays the measured length. There is no guarantee of exact duration or error-free source interpretation.
