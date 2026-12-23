# Fourteen-day professional listening pilot

**Prepared only.** No invitations, enrollment, automatic telemetry or public distribution. Start only after the [release checks](release-demo.md) pass and a maintainer separately approves the pilot and recruitment.

**Question.** Can a professional turn a document into a useful briefing between meetings, spot what was missed and come back for a second briefing without a builder taking over?

Proposed cohort of five professionals who regularly review written material, each paired with an open-source Mac contributor. Use synthetic or public material approved for reuse. Keep Mac voices selected. A builder can help with installation, then observes and records any assistance. Participation is optional and can stop at any time.

| Day | Listener task | Builder records |
| --- | --- | --- |
| 1 | Install, play the sample, make a five-minute briefing | Minutes to first playback, help needed, actual duration |
| 2–4 | Find a skipped page, explain its impact, check a claim and correct the gap | Was the omission noticed unaided? Did the original survive? |
| 5–7 | Make a one-minute cut, reopen both offline and export a guide | Positions, ending quality, privacy surprises |
| 8–13 | Use Folio again if useful, without reminders | Voluntary second project on a separate day, or reason for stopping |
| 14 | Explain one decision the audio helped with and one thing to change | Completion, trust concerns, smallest reproducible defect |

Keep one local row per participant with a random code, day, task, success, elapsed minutes, intervention and optional paraphrased observation. Ask before recording notes. Collect no source text, recordings, screenshots, names or account details. Delete a participant’s notes on withdrawal and the remaining rows after the day-14 aggregate review. No automated uploads.

**Decision.** Proposed threshold for a larger test is four of five completing the first briefing unaided within 15 minutes after installation and three returning voluntarily. Count withdrawals in the starting denominator and report missing observations separately. Pause immediately for unexpected transmission, charges, lost recordings or undisclosed omissions. Investigate, fix and rerun the relevant demo before resuming. A small pilot cannot establish general demand.

## Contributor feedback

Reproduce with fictional notes in an isolated account. With permission, file a [GitHub issue](https://github.com/JCambras/Folio/issues/new) for an ordinary defect. For sensitive incidents, stop and use a private maintainer channel. Keep raw participant notes private. Include only the following in a public report.

- A short title describing the task and observed failure
- Commit or build, macOS version, Mac model, local writing mode and network state
- Minimal synthetic steps, expected and observed results, timing and whether it survives reopening
- A suggested regression check or a pull request with the failing scenario and rerun results

Maintainers triage safety and data loss first, link duplicates, assign an owner and verify fixes on the reported configuration. Use [Backlog ideas](https://github.com/JCambras/Folio/issues/1) for feature suggestions.
