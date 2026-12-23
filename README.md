<p align="center"><img src="Design/Folio.png" width="112" alt="Folio’s sunset and sound wave icon"></p>

# Folio for Mac

**Anything you want to learn. In the time you have.**

![Folio Studio in dark mode with the sample episode.](Design/Studio.png)

Drop in book pages, a lecture or your notes, choose a duration and press Return. Folio reads the sources, drafts a conversation or solo lesson, and records it with Mac voices or your ElevenLabs account. Start with **Play sample** to hear a 92-second lesson about six lunch bills and one very expensive order of oysters.

- **Make the hosts your own.** Give Host Studio up to ten podcast transcripts. Choose what you like about each one and audition two original hosts. Your episode gets its facts from separate material.
- **Go deeper.** Finish a short episode and ask for more. The next part skips what you’ve heard and starts with a harder question.
- **Listen actively.** Jump between chapters, check the source of a claim, or choose **Explain that differently** to hear another example and come back to your place.
- **Keep the result.** Save an MP3, a transcript or a listening guide with recall questions. Reopen drafts and make another cut from the same sources.

**Before your next meeting**, turn a project brief into a five-minute episode with Mac voices. Check the guide for skipped pages, then use **New cut → Same material → 1 minute** for a refresher. The longer recording keeps its place. Use fictional notes when demonstrating Folio to a colleague.

**Open-source contributors** can run the [offline release demo](docs/release-demo.md), [report a reproducible problem](docs/pilot.md#contributor-feedback) or review the proposed [14-day pilot](docs/pilot.md). Recruitment has not started.

Have an idea for Folio? Join the conversation in [Backlog ideas](https://github.com/JCambras/Folio/issues/1).

## Three ways to start in the 1.4 beta

**Studio** opens first. Drop in a photo, page-turn video, PDF, recording or notes and choose a length. Direct import and shelf scanning sit beside the clock so neither route requires a setup wizard.

**Bookshelf** is a local library. Drop a shelf photo there or choose **Scan shelf** in Studio. Check the suggested titles and authors before saving. If a spine is missing, use **Add book**. Choose a book to see its episodes or start a new one. A title identifies the book. Supply the pages, a video or your notes for the hosts to use.

**Ask Folio** is optional. Begin with a question, then bring it into Studio with your book, host choices and target time. Review the chapter list before recording. Remove a chapter to shorten the script, or audition the opening. A new cut keeps the previous episode.

**Go deeper.** When an episode ends, Folio offers a longer second part from the same sources. Choose another length under **New cut**. Folio compares the script you heard with your pages, leaves out what was covered, even in different words, and tells you when there’s nothing new left. Review the chapters before recording. The comparison is approximate, so a rare idea may be repeated or skipped.

**Source review.** Hold each page still for a few seconds when filming. Folio samples the video and flags unreadable intervals it detects. Check the sequence and replace or type missing material. Skipped intervals appear in Sources, the transcript and listening guide. The scanner can miss a page turned between samples.

**Timing.** Fit my time checks the encoded audio and keeps an overlong mix as a draft. With ElevenLabs, Folio measures the opening and asks before recording the rest if the episode won’t fit. It also learns how quickly your chosen voices read and writes the next script to match. Take your time permits up to 20% extra, capped at three minutes. A short source can yield a shorter lesson. Before sending, inspect the destination and spoken text, including any quoted source material. Permission to send is separate from a spending allowance. If delivery is interrupted, check your ElevenLabs history before retrying. A second attempt could cost more.

### Studio features and the 1.3 preview

- **Start with a question.** Drop in a PDF, picture, movie or notes. Check the thumbnail, page count, duration or word count. Type what you want to understand right under the source. For example, “Why can a higher average make most people look richer than they are?”
- **Try five covers in place.** Click a landscape below the cover to see your title on it. Look for the lit windows on Night train and the lighthouse on Harbor. Existing episodes keep their original artwork.
- **Keep listening.** Switch to Studio or Episodes while a recording is playing. The mini-player keeps the waveform, the chapter and your place. Click the cover to expand it again.

**Try it without installing.** Open [Design/Preview.html](Design/Preview.html) from a local checkout. Click **Try a book**, give the lesson a question and switch covers. Press **Play sample** on the empty Studio screen to hear the three recorded chapters. Click any line of dialogue to hear it again. The preview uses example audio and never uploads your sources. Use the Mac app to record new episodes.

To share the preview as one offline file, run `python3 Tools/preview.py`. It embeds the three clips in `build/Folio-1.3-Preview.html`.

### Studio tour

Once a file is ready, its thumbnail appears next to the title. Click the mint panel to review your sources or the plus button to add another.

![A new episode with the Fir cover and one source ready in light mode.](Design/Loaded.png)

Select **Edit cover** to choose from five landscapes and give your episode a title. Leave the title blank for an automatic one. The artwork follows the episode from Studio to the player and library. **Export → Save MP3** embeds the cover and host byline. **Save cover image** produces a 1200 × 1200 PNG.

| Host Studio | Episodes |
| --- | --- |
| ![Two editable host cards and a short audition](Design/Hosts.png) | ![Browse illustrated episodes with the mini-player open](Design/Episodes.png) |
| Try ten example transcripts, change either role, then choose **Hear your hosts**. Mac voices perform a short, original example at no credit cost. | Pick up where you left off or press ⌘F to search by episode, host or chapter. |

![Folio’s audio player and transcript in light mode](Design/Reader.png)

Drag the waveform or click a host icon to revisit a passage. Chapter starts use measured audio times. Speaker positions are estimates based on word counts. Use **Sources** to read the underlying material, or **Guide** to quiz yourself. Drag the divider to size the reader, double-click to reset, or press ⇧⌘R to hide it.

## Install or build

**Try the Mac build.** Sign in to GitHub and open a [successful Mac studio run](https://github.com/JCambras/Folio/actions/workflows/studio.yml?query=is%3Asuccess). Under **Artifacts**, download **Folio-Mac**. Unzip it, open the disk image and drag Folio to Applications. These builds are ad hoc signed and Apple has not notarized them. macOS may ask for approval or block them. You can also build locally with the steps below.

Use an Apple silicon Mac running macOS 26 or later. Build with Swift and a macOS 26 or newer SDK. The macOS 26 build reads text in images and sampled video frames using Vision. Optional descriptions of diagrams require the macOS 27 SDK, a compatible OS and an available on-device model. Enable Apple Intelligence for original dialogue. The app can fall back to a guided reading. English transcription may require an optional speech asset download from Apple.

```sh
git clone https://github.com/JCambras/Folio.git
cd Folio
bash Tools/setup-ffmpeg.sh
bash build.sh
open build/Folio.app
```

The setup script downloads the [Apple silicon imageio-ffmpeg 0.6.0 wheel](https://pypi.org/project/imageio-ffmpeg/0.6.0/#files), checks its published SHA-256 digest, and extracts a standalone media helper into the ignored Assets/ffmpeg path. It checks the executable against a second pinned digest. The repository contains no FFmpeg binary. To build offline, pass an absolute path to the matching wheel or the matching original FFmpeg helper as the script's first argument.

Read the [quick start](Folio-Quick-Start.html) locally. To inspect the interface tests, open the Folio-Scenes archive from a successful Mac studio run.

## Test and package

Run the [listening benchmark](docs/listening-review.md) alongside the release demonstration. Automated checks exercise the scorer only.

```sh
bash Tests/check.sh
bash Tests/creation.sh
bash Tests/captures.sh
bash Tests/Scenes/render.sh
bash package.sh
```

The build verifies the app signature and mixes the original lesson. The package script creates and checks build/Folio.dmg. No paid service is required for these tests. If you have Node.js, run `node Design/test.cjs` for the interactive preview. See [Tools/Sample](Tools/Sample) for the optional local speech tooling.

Local builds use ad hoc signing and have no Apple notarization. Review signing, notarization and third-party redistribution requirements before sharing a binary. Set FOLIO_BUILD and FOLIO_CACHE to choose alternate build and Swift module cache directories. The executable accepts --verify for a smoke test that leaves the episode library untouched.

## Privacy and feedback

Keep API keys in **Voices → ElevenLabs** inside the app. Never paste a key, private transcript, personal recording or exported project into a public issue. When reporting a problem, include your macOS version, steps to reproduce and a small synthetic example. The repository does not include credentials or personal audio.

## Where things live

- FolioApp.swift starts the app and implements the launch check. Home, SourceWell and Panels implement the studio and its controls. NowPlaying keeps the transport visible when you leave the player. Jacket and Landscape draw and export the covers. Shelf handles library search and progress. Listen, Waveform, ReaderPane and ReaderIndex implement the player, reader and script editor.
- Importer.swift handles photographs, OCR, PDFs, Word documents, captions, sampled video frames and English speech. Choose whether to download missing Apple speech assets. A subtitle track is preferred over retranscribing speech. A cropped slide, a fleeting visual, a diagram or an unfamiliar accent can produce incomplete input.
- Personas.swift analyzes up to ten reference transcripts. It scores each separately, matches speakers within each transcript and lets the listener pick which traits to use. An optional on-device pass classifies selected excerpts. The A/B audition uses a fixed teaching example and Mac voices. Keep references is off initially. Custom directions and notes may become part of a saved writing brief.
- Writer.swift selects evidence independently of the persona. It uses the local Apple model for dialogue and editing, with a guided reading when necessary. For many calculation-heavy passages it keeps complete statements from the source in order. Source links are at chapter level. They help with review and do not guarantee the accuracy of every generated sentence. A chapter can draw on selected passages from several pages. Recheck names, numbers, uncertain interpretations and important claims.
- Production.swift caches each segment by script, voice and format. Studio.swift coordinates the recorder, draft recovery and player. New cuts preserve the original episode. The player estimates the most recent exchange from chapter time and word count. The alternative explanation uses a Mac voice. A cached explanation can play again locally.
- Direction.swift adds short delivery notes, such as `[curious]`, to ElevenLabs requests. It works from sentence openings, punctuation and chapter content. Chapters about loss or violence get a quieter reading. Notes stay out of the saved script, captions, guide, exports and Mac voices.
- Pace.swift remembers how quickly your ElevenLabs voices read. Later scripts are written to that pace. If a paid episode is on course to exceed its limit, Folio asks before sending the next part.
- Eleven.swift keeps the API key in the login Keychain. Connecting fetches the voice list. Preview buttons play provider samples. Cloud generation uses Eleven v4. It sends speech text, delivery notes and voice IDs, including any original passages used for a guided reading. Local documents and style files stay on the Mac. No key is included. Set the per-episode allowance to zero for individual approvals. The allowance uses estimates that count delivery notes. Segments recorded with an earlier ElevenLabs model are recorded again, and charged again, if you regenerate that episode. A failed request may have reached the provider. Check account usage before approving an uncertain retry.
- AudioEngine.swift renders speech, joins segments, adjusts levels, optionally adds a four-note closing motif and measures playback time. FFmpeg runs as a separate executable. See Assets/Credits.txt and the accompanying license and build files. The FFmpeg notices describe the helper installed by the setup tool.
- Folio stores project files, the source text used for the episode, cached audio and saved shows under ~/Library/Application Support/Folio. Preferences belong to com.cambras.folio.studio. Moving an episode to Trash removes its project from the in-app library.

## Test coverage

Tests/creation.sh checks encoded time limits, page identity, saved books and interrupted recording requests. Tests/captures.sh uses a generated bookshelf image and a silent movie to check Vision and page review without a camera.

Tests/check.sh isolates all generated files from the user's projects, forces deterministic reading mode and simulates cloud requests with an in-memory URL protocol. It checks voice selection, dialogue and solo requests, delivery notes, reading pace, length warnings, character estimates, error handling, speaker assignment, outliers, duplicate detection, saved shows, privacy, captions, spoken calculations, cancellation and actual MP3 mixing. Run the visual suite separately from a logged-in Mac desktop, using Tests/Visual/build.command and opening the resulting FolioVisionCheck.app. It creates a log beside the test bundle and quits automatically.

Tests/LongCut.swift is an additional two-stage integration test for pre-rendered speech. Compile it with Sources/Models.swift, Direction.swift, Pace.swift, Production.swift, Eleven.swift, Writer.swift and AudioEngine.swift. Place the locally installed FFmpeg executable beside the test binary. Set FOLIO_READING_MODE=1 and FOLIO_TEST_ROOT to a new absolute scratch directory. Run once to write two episode plans and voices.json. Render one WAV for each queued utterance at its target path or provide the assembled WAV for each indicated block. Run the same binary with --mix to assemble the two episodes. This procedure can use any offline speech renderer.

### Interface checks

Run `bash Tests/Scenes/render.sh` for the core screens. For the complete matrix, run the following from the project root.

```sh
bash Tests/Scenes/render.sh build/scenes studio ask bookshelf loaded hosts host-start reader player library options cover guide chapters sources script working welcome docked browsing
```

This renders synthetic episodes at 800 × 628 and 1110 × 738 in both color schemes without taking over your desktop. The 736 × 628 Host Studio sheet is shown before and after importing ten fictional transcripts. It also checks PDF thumbnails, duration and word counts, returning to a docked player, cover retention, undo, seek boundaries, printed image dimensions, MP3 tags and exported duration. The app uses SwiftUI and AppKit for these interfaces. It has no additional package manager requirement.

## Historical verification notes from development

- Played the original 92-second lesson, entered a custom time, created a new Mac-voice recording, reopened the app, verified saved playback and returned from an alternate explanation at the identical playback position. A custom-length test before the calculation revision displayed 45 seconds for a 45-second request. A separate script test covers the revised arithmetic.
- The native visual suite found the three expected words in the original photo, a rotated photo and an MP4 slide without audio. A separate 30-second narrated MP4 yielded its spoken text and the slide-only detail that table seven ordered oysters. The OCR missed two letters of an uppercase heading. The script test verifies that timestamps stay in the source reference.
- The offline suite checked ten mixed references and ten episodes with rotating guests. It checked a renamed duplicate, a long outlier, an unlabeled speaker, sponsor removal, separate profiles and retention settings.
- Two previously generated reading scripts from the same 50 synthetic pages were voiced locally with Kokoro and mixed using the final production code. The four-chapter cut measured 299.964 seconds. The fourteen-chapter cut measured 1,199.778 seconds. The longer cut included page one's reverse calculation. A 10% discount takes $1,100 to $990. Raising that by 10% adds $99, leaving $1,089. Restoring the original $110 discount in dollars recovers the price. The shorter script omitted the $1,089 result. The deterministic tests also exercise the current writer independently of these recordings.
- No paid synthesis was attempted. Real account permissions, provider billing and voice compatibility remain unverified. AirDrop to another device, locked-screen controls, all accessibility configurations, fresh speech-model installation and every possible video or page layout have not been verified. Recordings can miss their target and Folio displays the measured length. There is no guarantee of exact duration or error-free source interpretation.
