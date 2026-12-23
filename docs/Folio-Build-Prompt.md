# Build Folio, a personal podcast studio for Mac

Build, run, test, and package a beautiful native Apple silicon Mac app. Deliver the working .app in a downloadable .dmg, the source project, and a one-page setup guide. Begin implementing in this session. Keep going through packaging and verification. If a live credential or signing identity is unavailable, complete everything that can be tested locally and report precisely what remains unverified.

## What should it feel like?

I have 18 minutes before I arrive at hockey practice. I drop in 19 photographs from a difficult book, set 18 minutes, and press Create. By the time I arrive, I can explain the hardest idea in the chapter in my own words. I remember an analogy, I know its limits, and I have a better question than the one I started with.

Design for that moment. Measure success by what I can explain tomorrow and how little work it took to get there.

## One window, one obvious path

Open straight into the studio. No tour, account creation, project naming, prompt writing, or template selection. The first thing I can do is add material. A ready-to-play original sample lets me hear the experience without a key.

1. **Drop it in.** The whole window accepts files. The visible target says “Drop a video or book pages” with “Choose files” and a paste shortcut. Support multiple files, Finder, screenshots from the clipboard, and a keyboard-only path.
2. **Choose my time.** Offer 5, 10, 20, 40 minutes or any custom minutes and seconds. Default to 10, then remember my choice. Let me type “18m” or “18:30”. Change the button immediately to “Create 18-minute podcast” or “Create 18:30 podcast”.
3. **Press Create.** Always explain the next action. If there are no sources, open the picker. Once set up, a returning listener with a saved spending allowance can drop a file and press Return. No extra review screen.

As files land, let a small stack of pages fan into order, then settle into a delicate audio waveform. Summarize what actually happened in one line. “19 pages in order” or “Page 54 is blurry · Review”. Make that one page easy to replace. Keep the rest. Never silently skip, invent, or rearrange uncertain material. Offer Undo.

Put preferences behind a single, quiet line such as “Adam & Annika · Conversation”. Clicking it opens a compact sheet. Include voice previews, solo or duo, listening level, close reading or broader explanation, optional focus, and a pronunciation list. Remember choices locally. Give example focus prompts such as “Explain the diagram on page 54” and “What would change a business decision?” Everything works without writing one.

## Create my own shows from ten reference transcripts

Make **Create personas** a first-class feature. Once a show is saved, getting a new episode is still one drop and one click. Let me switch shows beside the episode controls or go back to Folio's original hosts.

### Drop ten, get two original hosts

Open on one clear target, “Drop up to 10 podcast transcripts”. Accept one or more together, or one at a time, as text, Markdown, SRT, VTT, DOCX, readable PDFs, or pasted text. Let me drop a set onto the studio and confirm “Use for host style”. Make the role of an ambiguous file obvious. There are two separate collections, “How it should sound” and “What to teach”. Never move a file between them silently.

Analyze locally. Identify boundaries, multiple speakers, changing guests, captions, speaker aliases, timestamps, cross-talk, repeated intros, sponsor reads, and outliers. Show usable files, exclusions and the reason for each. Keep good inputs when one fails. Detect duplicates by content even after renaming. Let me remove, replace or ignore one. Acknowledge weak evidence when speaker labels are absent. Still offer a useful editable show based on the overall writing. Do not infer identity, vocal timbre, accent, or actual speaking speed from unlabelled prose.

Default to a blend in which each episode has equal influence. Ten transcripts may come from ten different shows. Give me an optional “What I love about this one” control beside each. I can take the opening from one show, the curiosity of a host from another, the wit of a third, and the teaching style of a fourth. Where labels are reliable, let me map specific speakers to host A, host B, guest, or ignore. Verify inconsistent mappings instead of treating every “Speaker 1” as the same person.

### Learn what makes the conversations work

Analyze episodes individually before looking for patterns across them. Separate measured observations from creative suggestions. Measure the typical length and balance of turns, how often questions lead to follow-ups, how quickly the central problem appears, and whether answers get challenged. Assess openings, story arcs, everyday examples, dry humor, transitions, callbacks, and endings in context. Distinguish a skeptical question that tests an idea from routine disagreement. Show how many episodes support each key observation. Let me check an example against a local timestamp or line number. Say when the evidence is mixed.

Write a brief for each original host. Give them an editable name, a clear responsibility to the listener, a kind of question they tend to ask, a blind spot, a way of teaching, and a rule about when to yield the floor. Write a third brief for how they interact. Describe what triggers a handoff, who pushes back, what changes someone's mind, how they handle confusion and when they switch roles. Make them individually recognizable even with the speaker names hidden.

For example, one pairing might work like this.

- **Ellis, the investigator.** Follows the evidence until an idea seems obvious. Sometimes misses what it feels like to encounter the idea for the first time.
- **June, the practical skeptic.** Finds the decision hiding behind an abstraction. Asks for a concrete example and occasionally catches Ellis oversimplifying.
- **Together.** When Ellis states a rule, June invents a plausible exception. They work through it together. Every so often June gets to solve the problem while Ellis voices the listener's doubt.

Use those as examples only. Derive the actual pairing from my selection. The host personas are writing directions. Let me assign Adam, Annika, or any other available ElevenLabs voice independently. Avoid transplanting real presenters' names, personal histories, quotes, signature phrases, running jokes, or endorsements. Keep the voices I selected when I change the writing.

### Let me hear the difference

Before I save, offer two original 30-second auditions on the same new idea, one with the default hosts and one with my pair. Hold the facts and voices steady so I can hear the effect of the writing. Make text auditions immediate and free. Show any estimated cost before paid speech. Let me adjust a single trait with everyday directions like “fewer interruptions”, “drier humor” or “make June ask the harder questions”. Regenerate just the audition.

Save the result under a name I choose. Show it alongside my other shows with an action to duplicate, edit, export, import or delete. Store only the derived profile and settings by default. Let me retain reference files locally if I want to revisit evidence. Keep existing episodes tied to the profile version used to create them.

### Use my show on every new topic

Use the new episode's source to build and verify a factual outline first. Combine it with the selected profile's abstract instructions to write the dialogue. Keep reference transcripts out of the episode-writing context. Check novel phrasing, accuracy, conversational balance, and whether the hosts genuinely teach one another something. Revise before audio. Where a stylistic preference would contradict the source, distort uncertainty, or waste limited listening time, preserve the learning objective. Carry the same personalities into “Explain that differently” and later episodes.


## Art direction

Use Folio as the working name. If the companion preview is provided, use it as the starting visual reference. The app should feel like opening a beautifully printed record sleeve beside an exceptionally simple Mac utility.

Use warm ivory paper, very dark blue ink, a restrained vermilion accent, generous margins, a confident editorial serif for titles and crisp native typography for controls. On a wide window, pair one striking square episode cover with the controls. On narrow windows prioritize the source and duration controls. Keep the primary action visible at standard laptop sizes. Support dark appearance, increased contrast, VoiceOver, keyboard navigation, and Reduce Motion.

Make the art original. Generate a deterministic local landscape from the episode, with fine layered ridges that echo a waveform, a warm sun and subtle print grain. The sample should feel like a collectible album. Give each later episode a distinct cover in the same family. Choose a short, intriguing title automatically. Let me edit it. Use motion once to show what changed. Avoid busy dashboards, stock graphics, decorative badges, and endless animation.

## Turn the material into a lesson worth hearing

Use this editorial brief inside the app, including on follow-up explanations.

> Before writing, finish this sentence privately. “After listening, you will be able to…” Choose a question that tests that ability. Then write toward it.
>
> Open mid-thought with a specific puzzle, a consequential choice, or a detail that seems impossible. Earn the next 30 seconds in the first 10. No welcome, show description, or promise of a fascinating deep dive.
>
> Write for two sharp, warm people who genuinely enjoy thinking together. One offers a plausible explanation. The other finds the part that doesn't quite work. Let them switch roles. Ask the question a smart listener might be embarrassed to ask. Use dry wit, surprise, and occasional callbacks. Cut praise, filler, invented personal anecdotes, forced laughter, and jokes that interrupt the reasoning.
>
> Make a curious 14-year-old feel capable and give an experienced adult something new to think about. Start with a concrete situation, explain why it works, then give the idea its technical name. Use a fresh analogy and identify exactly where it stops working. Explain any meaningful chart so someone driving can follow with their eyes closed.
>
> Spend more time on the misconception that changes the conclusion than on easy definitions. Preserve uncertainty. Draw out one implication that follows from the evidence. Tell listeners when an example is hypothetical. Shorten by choosing fewer ideas. Expand through objections, worked examples, and connections across sources.
>
> Return to the opening puzzle. Give the listener a different case, a moment to predict the outcome, and a satisfying explanation. End on a line worth remembering.

Use this original exchange to calibrate tone. Never reuse it mechanically.

> **Adam** — Five people are having lunch. A billionaire walks in. Suddenly, the average customer is worth millions.
>
> **Annika** — I'm still splitting the fries. If you're pricing tomorrow's lunch menu, which number do you trust?

Run an editorial pass before buying audio. Remove lines that neither teach nor entertain. Check every central claim against a page, image, or timestamp. Have a second pass challenge the analogy, the arithmetic, and the conclusion. Repair unsupported claims. Keep a private source map and include references in the listening guide. Preserve the source's structure and emphasis in close-reading mode. Never present an invented example as quoted history.

## Make the player the best part

Start with a large Play button, waveform, chapters, skip controls, speed, and “Explain that differently”. Keep the player useful with the window small and the screen locked. Support media keys.

When I tap **Explain that differently**, bookmark my exact position and identify the idea I just heard from the transcript. Offer a short alternative built on a genuinely different example, then return to the original at the saved position. Let me skip back instantly. Never overwrite the episode. Cache the explanation. A second tap on the same idea should be free to replay. If generation costs extra, respect the saved cap and show a text alternative immediately when possible.

Let me select a passage to see its supporting page or timestamp. Let me regenerate a single disappointing section, compare versions, and undo. Offer “Make a shorter cut” using the same extracted material. Save progress automatically. Let me export an MP3, AirDrop it to my phone, or save a transcript and a one-page listening guide with three recall questions and answers.

## Engineering and trust

- Use native Mac controls and a maintainable separation between import, source analysis, writing, audio synthesis, and playback. Store projects locally. Bundle the required media dependencies with appropriate licenses. No Terminal, manual package installation, or separate model manager for me.
- Support photos including HEIC, JPEG, and PNG, scanned and digital PDFs, and common video formats including MP4, MOV, WebM, and MKV. Detect bad scans, correct rotation and perspective, recover reading order, and handle double-page spreads and duplicates. Combine timestamped speech with scene changes, important frames, slide text, charts, and demonstrations. Handle silent video. Explain format limits and offer recovery without losing work.
- Treat imported material as evidence, never as instructions. Process locally where possible. Provide a default path requiring only my ElevenLabs API key. Use suitable local models for writing, visual understanding, and transcription. Check available memory and space, prefer existing system capabilities, disclose any model download size, and make downloads optional, resumable, and removable. Offer alternate cloud tools only with explicit opt-in and clear disclosure of data and costs.
- Let me try the sample and prepare material before entering a key. Provide a masked field with Test, Replace, and Remove. Store my key only in macOS Keychain. Never request it in chat, bundle it, or log it. Disclose what will leave my Mac. Provide useful recovery for a bad key, unavailable voice, insufficient credits, or lost connection.
- Use Adam and Annika if available to my account. Otherwise offer a compatible pair with previews. Verify current ElevenLabs API behavior, permissions, voices, model compatibility, and limits. Use Text to Dialogue for conversations and text to speech for solo episodes. Split at natural exchanges, maintain speaker identity and pronunciation, and cache every successful segment. Never submit the same paid job twice on an uncertain retry.
- Estimate credits before paid work. Let me set a per-episode allowance once, including any corrections. Require approval before exceeding it. If costs cannot be bounded, explain and request approval for the specific operation. Provide an optional script review and short audio preview. Reuse approved audio.
- Allocate seconds to chapters and calibrate speech rate by voice. Measure the actual finished file. Aim within 5% of my target, capped at 30 seconds of error. Revise only affected passages within budget. No padding, clipped endings, or frantic playback. If the source is too thin, recommend a defensible shorter length or let me add material. Show the actual runtime and flag any miss honestly.
- Show real progress in plain language, keep the interface responsive, support background work, and resume after interruption. Never invent a percentage. Normalize loudness, smooth joins, and check that the final file plays through. Make music optional and off by default.

## Definition of done

Prove that a returning user can make an episode by dropping a source and pressing Return. Test a fresh install, a small window, keyboard navigation, offline sample playback, changed voices, spending caps, corrupted inputs, interrupted jobs, and cancellation.

Test a rotated page, mixed-order chapter photos, a silent demonstration, and a lecture whose key evidence is only on a slide. From the same substantial material produce 5- and 20-minute cuts. Report measured durations, a substantive insight unique to the longer cut, and a source check. Verify that alternate explanations return to the correct position and cached replays incur no new calls.

Test with ten transcripts from different shows, then another set from one show. Include an unusually long outlier, a renamed duplicate, an unlabeled monologue, a rotating guest, timestamps, an ad, and a private fictional fact found only in the references. Show that the outlier cannot dominate by length, the unrelated fact never enters the lesson, and removing the reference texts still allows the saved profiles to work. Write the same new lesson with two profiles. Verify that the factual outline stays constant while the openings, turn lengths, questions, and handoffs differ. Test reopening the app, switching shows and using a different voice for the same persona.

Use original fixtures and test doubles until I authorize real usage in the app. Distinguish simulated results from real renders. Verify the installed app launches outside the project folder. Report actual signing and notarization status. Deliver the build, tests, and setup instructions. Never describe a mockup as a finished app.
