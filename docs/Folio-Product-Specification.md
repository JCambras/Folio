# Folio · Product specification

**Anything you want to learn. In the time you have.**

December 16, 2026 · Product decisions 01–56  
[Project](https://github.com/JCambras/Folio) · [Public backlog](https://github.com/JCambras/Folio/issues/1)

Folio helps a busy person turn a question, a bookshelf or a piece of source material into a podcast that fits the time they have. Start with busy professionals. Design for anyone who loves learning.

A listener with ten minutes should be able to ask a specific question, find an excellent explanation or create one, and see what the hosts based it on. The hosts should be curious, insightful and a little witty. Humor earns its place when it helps an idea stick.

**How to read this document.** The decision record describes the product direction. Launch timing is explicit where the interview settled it. The first beta includes both creation paths in decision 51. The screen flow and test cases below are proposals for review. This document makes no claim about which features are already in the app.

## First beta · Two ways to start

**Scan my bookshelf** builds a library from a shelf photo. Pick a title to find a recording or make a new one.

**Create a podcast** accepts a book photo, one or more pages, or a video directly. Someone with a phone recording of a chapter should be able to upload that one file without photographing every page separately, taking screenshots or setting up a shelf.

Both paths lead to the same choices. Pick a length, optionally ask a question or change hosts, and see which sources are available. Keep **Create podcast** ready for anyone who wants to go straight to audio.

### Choose how closely to follow the clock

**Fit my time** is the default. Choosing five minutes means the entire episode must finish within five minutes at normal playback speed. Check the finished audio, including any opening, pauses and closing. If it runs long, tighten the explanation while preserving a complete ending.

**Take your time** treats the selected length as a target. Allow up to 20% extra time, capped at three extra minutes, when a key example or the conclusion needs it. Show the actual runtime before playback in both modes.

### Optional episode preview

Open **Preview outline** to see the proposed sequence, key concepts and definitions, important arguments, suggested analogies and practical takeaways. Listeners can remove a topic, give another more time or add an instruction in their own words.

For example, a listener choosing a five-minute episode on quantum computing might say, “Skip the history. Spend more time on interference and explain it so a 14-year-old can follow.” Folio should carry those choices into the episode and keep the five-minute target. The listener can start generation without reviewing a full script.

### When a chapter is too dense for one episode

Start with the question the listener wants answered. Pick the few ideas needed to answer it well, respect any edits in the outline and use a concrete example. The episode should make sense on its own.

For example, a listener asks for five minutes on why a successful company might miss a new market. The hosts can walk through a single decision from a manager’s perspective. Folio might then suggest “How would you spot the shift earlier?” and “When should you ignore a new market?” with estimated lengths. The listener can choose either, both or neither. Suggestions alone never trigger audio generation.

### What Folio should do with each upload

| Input | Proposed behavior | What the listener can check |
| --- | --- | --- |
| Cover or spine | Identify the title and author. Offer an episode based on available research or let the listener add pages. | Confirm the book and inspect the research sources. |
| Page photos | Read the text, preserve reading order and identify repeated or unclear pages. | Preview the pages and correct the order if necessary. |
| Video of someone turning pages | Find each stable view, select the clearest frame, separate facing pages, remove duplicates and read the text in order. Support silent videos. | See a thumbnail for each distinct page, any uncertain spans and a way to add a clearer photo without redoing the entire video. |
| Lecture, interview or other video | Use the spoken content and relevant readable material on screen. Retain timestamps for key claims. | Jump back to a passage or slide and see which parts were usable. |

**Example.** A listener uploads a silent video of a chapter and asks, “Explain the author's argument in five minutes.” The hosts should give the argument, teach it through a concrete example and explain why it matters. The listener can trace the explanation to the captured pages. Any added research is labeled separately. In source-only mode, leave gaps visible and never supply missing text from outside the upload.

### When a page is blurry

> **28 pages are readable. Two were blurry.**  
> You can retake just those two or start with the pages we could read.

Show the two thumbnails with three choices.

- **Replace pages** keeps the rest of the capture and checks the new photos.
- **Use 28 pages** creates an episode from the readable material alone.
- **Add background research** supplements ideas from the readable pages with cited sources. The hosts introduce the added context and the transcript labels it. Keep the original coverage at 28 pages. In source-only mode, offer only the first two choices.

### A listener with ten minutes

A listener photographs a shelf of business books before leaving for work. Folio recognizes most of the titles and asks about one blurry spine. The listener skips that one, picks a book and asks, “Why do successful companies miss the next big thing?” They have ten minutes.

1. **Recognize the shelf.** Show the books immediately. Keep uncertain matches easy to fix without blocking the rest.
2. **Find the right explanation.** Offer a relevant recording, a passage that jumps straight to the answer or a new private edition. Show duration and source coverage before playback.
3. **Make the evidence clear.** A spine identifies a book. If the episode draws on public research, label it *Researched*. Give the listener a way to inspect the references or supply their own pages.
4. **Honor the time available.** Show the actual runtime once the recording is ready. Keep longer options accessible and clearly labeled.
5. **Learn what helped.** Let the listener tap “It finally clicked” or “I’m still confused.” In the second case, offer a different explanation.
6. **Leave the listener in control.** Keep the new episode private. The listener can send it to their private feed or submit it for publication. Each action needs its own choice.

**Proposed beta test.** Can a new listener get a playable episode from a shelf photo and, separately, from a single page-turning video without guidance? Check both paths before inviting testers. A title match or a transcript alone does not complete either path.

## Launch scope and later work

| Area | Launch direction | Later or still open |
| --- | --- | --- |
| Library | Searchable pages for books and podcasts, bookshelf recognition, curated content and founding creators | Final catalog size and creator count |
| Creation | Book covers, page photos, page-turning videos, other videos, transcripts or public research, strict or flexible timing, optional follow-up series, outline editing, signature shows, custom personas and source labels | Live conversations with hosts, guided learning journeys and mastery tracking |
| Discovery | Search within available transcripts, rank by fit, surface alternative viewpoints and offer another explanation when needed | Cross-source discovery and synthesis, adaptive diagnosis of learning gaps |
| Community | Reviewed publishing, individual uploads, attributed links, ratings, sharing and permission-based remixes | Automatic submission from external RSS feeds |
| Listening | Daily playlists from existing episodes and Moments, saved routines and one private RSS feed | Generated Daily Folio, optional calendar access and multiple private feeds |
| Trust | Automated checks, sourced community corrections and a public impact dashboard | Corrected audio, version history, listener notifications and an open research library |
| Distribution | Web access, Folio Studio for Mac and optional connection from self-hosted installations to the official library | Federation, full project sync and native iPhone timing |

The earlier public backlog includes ideas that overlap with later decisions, particularly personalized editions and learning feedback. The interview settled the direction. The exact release depth of those features still needs review.

## The 56 decisions

### From a question to an episode

**01 · A page for every work.** A book or podcast can have a searchable page with a cover, creator and description before any explanation exists. Offer to create the first one. Avoid automatically generating an episode for every entry.

**02 · Two starting points.** Accept material the listener supplies, including video, transcripts and photos of book pages. Also let them start with public research. Show which sources contributed.

**03 · Private creation, reviewed publication.** Keep creation private by default. Before publication, check evidence, accuracy, originality, educational depth, listenability, audio quality and duration. Give creators feedback and use community signals to rank published work.

**04 · Organize by intent.** Group a title’s episodes by what listeners want to learn. Keep runtime visible and surface highly rated explanations within each group.

**05 · Ask what the listener wants.** Offer Understand it, Explore it, Apply it and Challenge it, plus title-specific suggestions and an open “I want to understand…” field.

**06 · Handle missing matches.** Offer near matches and a one-click path to create a private episode for the requested goal, duration and hosts.

**07 · Give shows a point of view.** Offer signature hosts and six house shows. Let creators use up to ten reference transcripts to shape original personas, pacing, humor and teaching style. Keep the editorial persona separate from the voice selected for narration. Support the creator’s own ElevenLabs key. Show names remain open.

**08 · Let creators share a format.** A custom show stays private until its creator publishes it. Other people can then discover, follow, rate and use it. Keep reference transcripts private.

**09 · Protect editorial control.** Credit the source work, episode creator and show. A contributor may publish under their own name. The show creator decides what enters the official show feed.

**10 · Separate show and episode ratings.** Require at least 70% of an episode to be heard before an episode rating. Track completion, saves, shares and repeat listening as additional signals.

### Access, ownership and personalization

**11 · Let a shared link play.** Anyone can browse and play public episodes in a browser. Require an account to save, follow, rate or create. Share pages include audio, artwork, attribution, transcript and references where available, related items and a creation option.

**12 · Web and Mac.** Support creation across devices through the web. Folio Studio on Mac adds local models, privacy controls and offline use. A native iPhone app remains a future possibility.

**13 · Sync selectively.** Sync finished episodes, listening position, show preferences and settings. Keep original local source files on the device by default. Full project sync, including drafts and edit history, remains a later option.

**14 · Creators control remixes.** Let creators permit reuse of eligible transcripts, goals, structure or settings. Never expose private source documents or reference transcripts through a remix.

**15 · Group related editions.** Nest voice changes and shorter versions under the original, with duration filters. Allow a substantially different interpretation to earn its own listing. Preserve attribution across versions.

**16 · A personal home with an open library.** Keep search, full catalog access, listening progress, followed shows, recommendations and occasional discoveries outside familiar topics within reach.

**17 · Skippable onboarding.** Ask about interests, goals and preferred learning styles through text, voice or selectable suggestions. Let people start immediately.

**18 · Editable learning memory.** Later, let people inspect, correct and erase what Folio records about exposure, understanding, curiosity and areas for reinforcement. Playback alone cannot establish comprehension.

**19 · Preserve the rated original.** Anyone can hear the recording that earned the reviews. Offer an optional private edition tailored to the listener’s time, interests, hosts and prior knowledge where available.

**20 · Join the Conversation.** Later, let listeners interrupt the hosts, ask for examples, answer questions and return to their exact place. Connect notes and learning memory only with the listener’s permission.

### Evidence, audience and the launch boundary

**21 · Make research inspectable.** Let hosts research beyond the supplied material, with a strict source-only option. In the transcript or guide, distinguish source claims, added research, host interpretation and anything unverified.

**22 · Curate the opening collection.** Recruit founding creators and give them early access, recognition and a feedback channel. The suggested 50 titles, 150 episodes, 25 creators and ten categories were planning examples. Final counts remain open.

**23 · Start with busy professionals.** Design around limited time and the need to understand something useful. Welcome intellectually curious lifelong learners more broadly.

**24 · Start with a real bookshelf.** Turn one photo into a personal library and a listening queue. Let listeners pick a title and move directly to listening.

**25 · Review only uncertain matches.** Put confident matches on a provisional shelf. Offer cover choices, manual entry and rescan for ambiguous ones. Let listeners correct errors later and avoid duplicates across photos.

**26 · Connect books over time.** Later, build learning journeys across books, drawing out connections, contradictions and synthesis.

**27 · Start journeys with an outcome.** Support a topic or a practical goal. Include targeted exercises, reflection and a way to find missing knowledge.

**28 · Make practice optional.** Later, offer quizzes, real-world practice and personal feedback. Distinguish exposure, understanding, application and mastery.

**29 · Show source coverage.** Use *Full source* for the complete work, *Partial source* for excerpts, *Researched* for accounts built from other sources and *Inspired by* for an original exploration sparked by the work. Show what was actually used. A recognized cover alone cannot justify a full-source claim.

**30 · Keep the launch centered on creating and listening.** Include timed creation from uploads and research, signature shows, custom hosts, the community library, bookshelf recognition, publishing, ratings, sharing, remixing and transparent sourcing. Defer guided journeys, live host interaction, knowledge tracking and mastery.

### The open library

**31 · Open the application.** Make the full application open source and self-hostable with users’ own provider keys. Offer an official managed service for convenience. Pricing and packages remain open.

**32 · Connect independent installations.** At launch, self-hosters can optionally connect to the official library through a Folio account and publish under the same review standards. Preserve a future path to federation.

**33 · Accept external productions.** At launch, authorized creators can submit individual recordings made elsewhere. Apply the same educational, sourcing, rights and quality checks. Automatic RSS submission comes later.

**34 · Let listeners add links.** Anyone can contribute a public episode link. Credit the original creator and direct playback to the original source where permitted. Hosting a copy and enabling a remix each require separate permission.

**35 · Rank for the listener.** Weigh relevance, quality, available time, learning goal and preferences regardless of production tool. Add deeper knowledge-based personalization when learning memory is available.

**36 · Offer three ways to listen.** Listen plays the original. Jump in finds the relevant passage. Make it mine creates a private, tailored explanation when permitted. Show eligible choices and their durations.

**37 · Search inside recordings.** At launch, use available transcripts to find relevant passages and jump to timestamps. Later, connect passages across works and synthesize eligible sources.

**38 · Make Moments discoverable.** Let people name, describe, save, share, rate and collect timestamped explanations. Support private and public collections, searchable public Moments and a path back to the original. Source reuse depends on permission.

**39 · Capture learning feedback.** Offer “It finally clicked,” “I learned something new,” “It changed how I think,” “I can use this” and “I’m still confused.” Keep overall episode stars separate.

**40 · Respond to confusion.** At launch, offer another explanation. Later, ask which part caused trouble and tailor the next example or explanation to the gap. Remember what worked only with permission.

### Impact, trust and listening routines

**41 · Measure weekly learning breakthroughs.** Count distinct people who report a meaningful breakthrough in a week. Three qualifying responses from one person count once. Label the measure as self-reported.

**42 · Publish an impact dashboard.** At launch, show aggregate learning feedback, creation activity, helpful explanations, requested subjects, emerging interests and open-source contributions. Keep personal histories, source files and learning profiles private. Publish aggregated research later.

**43 · Correct the record.** Launch with automated fact-checking and timestamped community corrections backed by sources. Later, support creator-approved audio regeneration, version history and notifications for listeners who heard material errors.

**44 · Distinguish types of disagreement.** Correct errors, present credible competing evidence on disputed claims, label interpretations and add context to outdated information. Independent reviewers use AI-assisted research to investigate escalations. Creators can appeal.

**45 · Broaden discovery.** Occasionally recommend credible alternative perspectives. Avoid giving unsupported claims equal weight. A separate, dedicated challenge experience has no launch commitment.

**46 · Put listeners in control.** Offer For You, Explore, Go Deeper, Surprise Me and Private Listening. Private Listening leaves future recommendations unchanged.

**47 · Start with a daily playlist.** Assemble existing episodes and Moments for the listener. An original, automatically generated Daily Folio is on the backlog.

**48 · Save listening routines.** Let listeners name a routine, set a duration and change it whenever necessary. Calendar access is optional future work, including a free/busy-only option.

**49 · Provide one private RSS feed.** Give each listener one feed for eligible episodes in compatible players at launch. Multiple feeds organized by show, subject, collection or routine come later.

**50 · Require a clear choice before sharing.** Include eligible material from routines the listener selects and public episodes they explicitly send. A private creation requires permission for that specific episode, even when it fits a selected routine.

### First beta

**51 · Include both the Creator and the Magical Bookshelf.** A listener can scan a shelf and choose a book, or start a podcast directly from a single book photo, page photos, an ordinary video or a recording of pages being turned. Both routes belong in the first beta. Each must support a listener-selected duration and produce playable audio.

**52 · Help listeners recover from unreadable pages.** Flag uncertain pages and let listeners replace just those photos, create from the readable pages or opt into outside research for background on identifiable concepts. Preserve the gap until the page is actually readable. Cite added context separately and never present it as the author’s words or an account of what a missing page says. Source-only mode excludes outside research.

**53 · Make editorial review optional.** Listeners can create immediately or expand an editable outline before generating audio. Include key concepts and definitions, arguments, analogies and takeaways. Apply topic removals, emphasis and custom instructions to the finished episode.

**54 · Teach the essentials and offer a series.** When the material exceeds the requested length, explain the most important ideas clearly with examples and analogies. Group the remaining concepts into suggested follow-up episodes. Generate each additional episode only when the listener requests it.

**55 · Give listeners two timing modes.** Default to Fit my time, which caps the finished episode at the requested length. Let listeners choose Take your time when they prefer a complete explanation and can go beyond the target.

**56 · Cap flexible timing.** Allow up to 20% beyond the target, with a maximum of three extra minutes. End sooner when the explanation is complete.

## What reaches a listener’s private feed?

| Listener action | Expected result |
| --- | --- |
| Selects a morning routine for the feed | Include eligible items from that routine automatically. |
| Saves a public episode to the library | Leave it out unless it also qualifies through a selected routine or the listener sends it. |
| Sends an eligible public episode | Add it to the feed. |
| Creates a private episode from meeting notes | Keep it out, even if a routine matches. |
| Explicitly sends that private episode | Include it only if eligible. Its library visibility stays private. |
| Adds a link to someone else’s show | Preserve the original link. The listing alone grants no permission to distribute a recording. |

The listener’s personal feed, a creator’s official show feed and a future inbound feed for publication review serve three different purposes. Sending a recording to a personal podcast player must never submit it to the public library.

## Proposed checks for the first build

| Scenario | Pass condition |
| --- | --- |
| Scan the same shelf twice with one blurry spine | Existing titles appear once. The listener can skip or correct the uncertain title and keep going. |
| Ask about a book with only a cover photo | Folio discloses what it could access. A researched explanation shows references. Source-only mode asks for usable source material. |
| Upload several page photos, including a duplicate | The episode uses each passage once, in reading order. References point to the supplied pages. |
| Upload a silent video of a chapter with page turns, pauses and one repeated spread | Folio uses distinct readable pages in order. The listener can play an episode without preparing still images or recording narration. |
| Include a blurred page in a video | Folio identifies a coverage gap where detectable, avoids guessing what the page said and allows a replacement photo without another full upload. |
| Choose background research for 28 readable pages and two blurry ones | The episode still reports partial coverage. Added context has a separate source. Neither the hosts nor the transcript attributes a claim to an unreadable page. |
| Use the same recording in source-only mode | No outside research runs. The listener can replace the blurry pages or use the readable material alone. |
| Upload a talk with a slide that changes the interpretation of a spoken claim | The episode reflects both the speaker and the legible slide, with timestamps for review. |
| Search for a concept mentioned only in a transcript | A result opens at the relevant passage and links to the full recording. |
| Choose a length and press Create podcast with the preview closed | Generation starts without requiring outline or script approval. |
| Open the preview, remove the historical introduction, emphasize interference and request an explanation for a 14-year-old | The episode skips the introduction, explains interference in accessible language and preserves the chosen duration target. |
| Request five minutes on a 40-page chapter with 15 concepts | The first episode answers the listener’s question and explains the essential ideas with an example. Folio suggests follow-ups for remaining topics and generates only the requested episode. |
| Choose one of several suggested follow-ups | Only that follow-up is generated. The original stays available and the other suggestions remain ungenerated. |
| Choose five minutes with the default mode and render a draft lasting 5:38 | The draft fails the runtime check. The finished episode must end naturally by 5:00 at normal speed, including the closing. |
| Choose Take your time for a five-minute explanation | The interface labels five minutes as a target. The finished episode lasts at most 6:00. Show the actual runtime before playback. |
| Choose Take your time for a 40-minute explanation | The recording ends by 43:00, including the closing. |
| Request ten minutes when the best match is two hours | The original runtime stays visible. Offer a fitting segment or an eligible private creation. |
| Use a public show for a new episode | The contributor gets credit. The official show feed stays unchanged until the show creator approves placement. |
| Listen to 69% and then 70% of a full episode | Episode stars become available at the threshold. A Moment response stays distinct from an episode rating. |
| Report three breakthroughs in one week from one account | The dashboard counts one learner. A confusion response offers an alternative without adding a breakthrough. |
| Select a routine that matches a private episode | The episode stays out of the feed until that specific episode is approved for sending. |

## Implementation notes for later

These are recommendations for review. They do not change the 56 decisions above.

| Decision | Recommended starting point | Why it matters |
| --- | --- | --- |
| Release depth | Include basic learning feedback and permitted private editions. Stage advanced adaptation and public creator rankings separately. | Reconciles the original backlog with the later learning metric and personalization decisions. |
| Availability of external material | Maintain separate permissions for linking, transcript indexing, playback, redistribution and remixing. Default to an attributed link when permission is unclear. | A searchable listing can exist even when Folio cannot deliver the audio. |
| Feedback and measurement | Count each signed-in learner once per week for a positive learning response. Report guest responses separately. Keep full-episode ratings gated on confirmed playback. | A guest response or an external download cannot establish a distinct learner or 70% completion on its own. |
| Publication review | Assign human reviewers and an appeals owner before opening submissions broadly. Define how to display disputed material during review. | Automated checks alone cannot settle a credible disagreement. |
| Runtime and hosted generation | Set a provider budget and a retry limit before opening hosted creation. Keep the default mode’s hard limit intact. | A timed experience needs predictable playback and cost. |
| Private feed controls | Preview what will be sent, identify the receiving player when known, and offer a way to revoke the feed link. | A listener should understand what leaves Folio and how to stop future access. |