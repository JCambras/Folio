# From a shelf or an upload to a playable episode

**Proposed design for the Folio beta** · [Product vocabulary](https://github.com/JCambras/Folio/blob/6577a33cb473c0f67e113534234ef1b93621d328/CONTEXT.md)

Give the Mac app one creation module. A listener can select a book, drop in material or request another edition. Each path uses the same rules for evidence, consent, timing and recovery. Keep the existing Swift app, importer, writer and audio tools. Introduce this design one tested change at a time.

**The first change should be the recording check.** The current app can save a six-minute recording for a five-minute request. Checking the complete mix protects every creation path.

## Where both paths meet

A shelf scan can end with books on a shelf and no recordings. Only a request to create an episode starts writing or narration. An existing episode can go straight to the player.

```mermaid
flowchart TD
    A["Shelf photo"] --> B["Identify books"]
    B --> C["Select a work"]
    C -->|Play existing| P["Player"]
    C -->|Create| D["Episode creation"]
    E["Direct upload"] --> D
    F["Another edition"] --> D
    D --> G["Review evidence"]
    G -->|Decision needed| H["Ask listener"]
    H -->|Answer| D
    G -->|Usable sources| I["Plan and write"]
    I -->|Review requested| H
    I --> J["Narrate and measure"]
    J -->|Approval or revision| H
    J -->|Within limit| K["Save recording"]
    K --> P
```

An answer resumes the saved request at the affected step. A request with usable evidence, no unresolved gaps, default settings and local voices needs no intermediate dialog.

## Three possible interfaces

1. **One resumable operation** — `advance(.start(id, brief))`. The caller submits a request, resumes it or answers a specific question. The module owns sequencing and approval for every paid attempt. The main risk is exposing every internal step as a question.
2. **Typed stages** — `plan(acceptedEvidence, brief)` followed by `write(outline)`. Each caller passes accepted evidence into planning, then a script into recording. This makes an editor flexible and prevents a book match from being passed as evidence. Each caller also has to learn which edits invalidate later work and what can be retried.
3. **An observable session** — `session.create(brief)` with a view observing `session.state`. The view creates a session and renders progress, questions or a recording. This is convenient for SwiftUI. Putting the workflow inside the session makes recovery depend on the lifetime of a window.

**Choose the first interface.** Its depth comes from hiding recovery and sequencing. Keep the typed stages inside it for locality. Give SwiftUI a small session that displays progress, presents a question and cancels a task. The view holds no decisions about eligibility, source coverage or spending. Both entry paths and their tests exercise the same interface.

## The caller’s contract

Illustrative Swift for the two entry paths. `advance` belongs to an `EpisodeCreation` actor. The caller supplies a request ID and the same progress handler for either path.

```swift
enum CreationCommand {
    case start(RequestID, Brief)
    case answer(DecisionToken, Answer)
    case resume(RequestID)
}

enum CreationOutcome {
    case needsDecision(DecisionToken, Question)
    case ready(EpisodeID, EditionID, Recording)
}

// Both callers use the same operation, with different briefs.
let outcome = try await creation.advance(.start(id, brief), progress: report)
switch outcome {
case let .needsDecision(token, question):
    present(question, token: token)
case let .ready(_, _, recording):
    player.open(recording)
}
```

- **Start.** The caller creates one request ID per listener action and reuses it on retry. A brief specifies a selected work with optional captures, direct captures, or a parent edition. It freezes the learning goal, requested duration, timing mode, source policy, show, voices and review preference. The view supplies defaults once. Credentials stay out of the brief.
- **Answer.** A decision token identifies the request, revision and outstanding question. Accept only the matching answer. Reject stale or mismatched answers without changing the draft or dispatching work. Edits invalidate only dependent results and approvals. Ask only about decisions such as replacing pages, opting into research, editing an outline or approving narration.
- **Resume.** Restore the last valid checkpoint. Return an outstanding question or the saved result unchanged. A repeated start with the same ID and brief behaves like resume. A different brief with that ID is a conflict. An existing recording opens without invoking the narrator.
- **Progress and cancellation.** The call runs until it reaches a choice or a saved recording. Progress is advisory. Keep media work off the main actor and deliver progress to the view on the main actor. Cancellation preserves completed work and throws `CancellationError`. Other failures identify the request, the reason and whether resuming is safe.
- **Concurrency.** Claim a request before suspending. A concurrent call for that ID returns a busy result through the error path. Check the active revision again after each suspension, including before committing a late result. Actor isolation alone cannot prevent overlapping work across an `await`.

## Where the implementation lives

| Module | Interface | Decisions kept inside |
| --- | --- | --- |
| Bookshelf | `scan(capture)` and `confirm(match)` | Candidate books, uncertain matches, corrections and deduplication. A work can exist without an episode. |
| Episode creation | `advance(command, progress)` | The next usable checkpoint, outstanding question, revision and completion. Screens use this interface for creation and recovery. |
| Evidence | `resolve(input, policy)` | Reading order, repeated frames, unreadable spans, source coverage, research permissions and passage references. Only accepted evidence can enter writing. |
| Writing | `outline(evidence, brief)` and `draft(evidence, outline)` | Topic selection, optional edits, source references and follow-up suggestions. A show affects delivery. Reference transcripts supply no evidence. |
| Recording | `record(plan, authorization)` | Segment planning, cached audio, credit estimates, consent, attempts, mixing, chapter marks and measured runtime. Returns a candidate, a question or a reason to revise. |
| Personal library | `load(id)` and `commit(change, expectedRevision)` | Local checkpoints, recording identity, safe replacement, legacy projects and resume positions. A successful commit makes a recording visible. |

These are ownership assignments within the current target. A Swift type needs to earn its place by hiding a real decision. A wrapper that only forwards a call to `Importer.read` adds no depth.

## Four rules that belong in one place each

### 1. A work identifies the subject. A source supports a claim.

[Studio](../Sources/Studio.swift#L296-L351) currently drops unreadable pieces before saving the draft. [The video reader](../Sources/Importer.swift#L494-L579) samples frames. [Chapter lookup](../Sources/ReaderIndex.swift#L10-L14) uses labels. In a two-file test, a chapter citing `page.jpg` returned both passages because the uploads had the same filename.

- Keep an ordered evidence review with capture IDs, passage IDs, page or time locations, readable content, suspected gaps and separately cited research. Preserve the gaps even when the listener continues. Source-only mode makes zero research requests.
- A cover can identify a work. With no readable evidence, offer to add material or permit research. Keep private files local. Use only the approved query for research.
- For page-turning video, group stable views, choose the clearest image per page, separate facing pages and preserve order. Deduplicate repeated views using visual and page evidence. Repeated text alone may be intentional. Keep ordinary lecture audio and screen content aligned by time. Sampling alone cannot establish full coverage.
- Use passage IDs from [writing](../Sources/Writer.swift#L110-L118) through chapter display and regeneration. A replacement revises the evidence and invalidates affected work. Renaming a file leaves the citation intact. If a legacy label is ambiguous, show that uncertainty.

### 2. A finished recording must fit the selected clock.

[The mixer](../Sources/Production.swift#L192-L211) currently saves measured audio even when it runs long. [The duration notice](../Sources/Production.swift#L40-L43) is advisory. A synthetic 365-second tone mixed for a 300-second request reopened as finished at about 365.04 seconds. A 301-second example produced no notice.

| Mode | Limit in seconds for a target of t | 5 minutes | 15 minutes | 40 minutes |
| --- | --- | --- | --- | --- |
| Fit my time, default | `t` | 5:00 | 15:00 | 40:00 |
| Take your time | `t + min(t / 5, 180)` | 6:00 | 18:00 | 43:00 |

Measure the playable result at normal speed, including the ending. Compare unrounded time using the audio timebase. Reject zero, invalid or unmeasurable audio. A displayed 5:00 can still run long. Leave headroom for encoding and measure again after any change.

If the recording runs long, keep the draft and revise the explanation while preserving its conclusion. **Proposed beta default** — allow one automatic local revision. If it still runs long, offer editing or a change of duration. A change that requires additional paid narration goes through cost review first. No truncation, silent paid retry or automatic generation of follow-ups.

### 3. Consent follows the actual recording plan.

[Studio](../Sources/Studio.swift#L387-L423) estimates pending credits, while [Producer](../Sources/Production.swift#L142-L191) owns cached segments and pending markers. Put both decisions behind the recording interface.

1. Build one plan from the frozen script, voices, pronunciation, provider settings and audio format. Count each uncached segment once, even if it plays twice.
2. Respect the existing credit allowance and individual approvals. Bind consent to the request revision, plan and estimated spend. A paid voice receives the approved spoken text and voice selections, which can include quoted material. An estimate is not a provider guarantee.
3. Save the attempted segment and estimated spend before dispatch. If saving fails, do not send it. Validate audio before marking the attempt complete. Reuse validated segments after cancellation.
4. A lost response or interrupted paid request may have been billed. Reconcile saved audio with pending attempts. Pause unresolved attempts for explicit review before sending again, even under the allowance. A changed script cannot erase an unresolved attempt.

### 4. A shorter edition leaves the original intact.

[Recut](../Sources/Studio.swift#L475-L484) currently creates a new local episode and carries over the jacket. [The player](../Sources/Studio.swift#L259-L281) keys position by episode. Keep the identities separate.

- An **episode** groups one explanation. A recut creates an **edition** linked to its parent. A genuinely different interpretation can start a new episode. Shared artwork or titles cannot establish that relationship.
- A **recording** owns the audio, measured runtime, chapter marks, transcript snapshot, playback position and Moment anchors. A new mix gets its own identity. A Moment at minute 12 never moves to a five-minute cut.
- First read existing `Episode.json` projects without rewriting them. Treat each legacy ID as one episode with one initial edition. A draft has no recording. Map existing playable audio and saved position once, keep the previous version recoverable and leave historical cuts unrelated unless their parent is known.
- Stage new recordings separately, validate, then atomically commit the edition’s reference to the new recording. A failed write leaves the prior recording selectable. Recovery can discard an unreferenced candidate only after checking saved references and pending attempts. Sending audio to a private feed and public publication remain separate actions.

## Dependencies and tests

| Dependency | Seam and adapters | Test through the interface |
| --- | --- | --- |
| In process | Keep coverage, timing, revision and identity rules as values and functions. | Supply a known brief and evidence. Assert questions, references and the final outcome. |
| Local files and media | Use the existing local implementation with an injected project directory. Keep OCR, media decoding and mixing inside their owners. | Use temporary folders, synthetic page photos, a silent page-turn video and measured tones. Reopen a saved project after interruption. |
| External providers | Inject the paid narrator with ElevenLabs and a deterministic test adapter. Use the same pattern for research once a provider exists. Mac narration remains available offline. | Count provider calls. Simulate a lost response, stale approval, cancellation and cache reuse without live credentials. |
| Future shared library | Keep private creation independent of publication. Add a remote seam when a real shared-library caller and a test adapter exist. | A local recording can finish with networking disabled. |

## Build order

Each change starts with a failing behavior test. Keep the existing [offline checks](../Tests/check.sh). Replace redundant checks only after the same observable behavior passes through the new interface.

1. **Enforce time on every finished mix.** Start at [the handoff to the player](../Sources/Studio.swift#L449-L454). A 5:38 candidate for a five-minute request must stay a draft in strict mode and may finish in flexible mode. Test just over the limit and preserve an earlier recording on failure.
2. **Preserve evidence.** Carry stable references and gaps from import through writing and reading. Test two files named `page.jpg`, a duplicate view, two unreadable pages and a replacement. Research must leave 28 readable pages out of 30 until replacements arrive.
3. **Give editions and recordings durable identities.** Load an old draft and an old recording, recut the latter, then reopen both. Check the original position, transcript and chapter anchors. Simulate an interrupted save.
4. **Move creation out of the view.** Route direct uploads through the resumable interface. Exercise the immediate path, optional outline, cancellation, revised inputs, double submission and paid recovery. Remove duplicate orchestration from Studio as each path moves.
5. **Connect the bookshelf.** Scan a shelf twice, skip an uncertain spine and choose one book. Play an existing recording or create through the same interface. The beta passes when this route and a silent page-turn upload both produce playable, correctly sourced, time-compliant audio.
