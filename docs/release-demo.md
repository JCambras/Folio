# Can I trust the briefing before a meeting?

Use fictional notes and an isolated macOS account. Keep client documents, keys and private recordings out of the demonstration. Run on the exact candidate commit. Record each result below. An unchecked item blocks sign-off.

## Builder rehearsal

Prepare the pinned helper using the [build instructions](../README.md#install-or-build). On a logged-in Apple silicon Mac with the required SDK, disconnect networking after setup. From a clean checkout run each command and stop at the first failure.

```sh
set -e
git rev-parse HEAD
git status --short
sw_vers
bash Tests/check.sh
bash Tests/creation.sh
bash Tests/captures.sh
bash Tests/Scenes/render.sh build/scenes studio reader sources guide library
bash build.sh
bash package.sh
shasum -a 256 build/Folio.dmg
```

The scene run imports two invalid images with identical names, a repeated file and readable notes. It corrects one gap, approves the other, checks the exported text, then uses generated tones to exercise the real mixer and MP3 exports. Look for two **Release demo** lines with measured durations and positions. The mock recorder must report one interrupted dispatch and zero retries. No key is needed. Never reproduce the interruption against a live account.

The script uses forced guided reading and new Studio instances. It cannot establish model quality, real voice timing, process restart, actual billing, network isolation or installation. The ordinary disk image is ad hoc signed. Keep the following checks separate.

## Candidate walkthrough

1. **Install.** Review the [distribution checklist for #36](https://github.com/JCambras/Folio/blob/205acd27499a9ab30c6ffc730db40814e54f2f18/docs/distribution.md#verify-and-install). Sign-off requires #36 to be complete. On a clean second Mac, follow `docs/distribution.md` from the candidate commit to verify the team, stapled ticket and both Gatekeeper assessments. Keep quarantine intact. Drag the app into Applications, eject the image, launch and play the sample. Record the candidate image digest separately from the ad hoc build.
2. **Upgrade.** In another test account use the 1.4 baseline at `b494067` to save a synthetic draft and a playable episode. Pause at a known time. Record the script, marks and audio digest. Quit and back up the test library and preferences. Install the candidate over the app. Reopen both entries and compare. Check ambiguous older page names remain marked uncertain. If recovery fails, preserve the test copy and stop.
3. **Offline.** Install voices and any desired Apple assets first. Disconnect, monitor Folio’s outbound attempts and leave ElevenLabs unconnected. Choose **Fit my time** at five minutes. Add one page of synthetic project notes with enough material for five minutes and two different blank or blurred photos named `page.jpg` in different folders. Include a repeated view. Confirm two distinct gaps. Correct the first with “The revised launch depends on the review.” Approve skipping the second.
4. **Listen.** Check evidence, record with Mac voices and listen through the conclusion. Reject an export over 300 seconds or a clipped ending. Verify only the second omission in Sources, transcript and Guide. Record whether this used Apple Intelligence or guided reading. Repeat with the other mode on a suitable Mac. A shorter source may finish early.
5. **Recut.** Pause at 0:37. Choose **New cut → Same material → 1 minute**, review and record. Pause at 0:12, quit and reopen. Play both from their own positions. Inspect each MP3, cover, transcript and guide. Check for source omissions, private style text, file paths and credentials. Only use synthetic privacy markers. Confirm no provider traffic or charge.
6. **Recover.** On the original choose **Repair gap…**. Cancel once, then provide the missing text and choose **Write new draft**. Quit and reopen. Verify corrected evidence in the new draft and unchanged audio and omissions in both prior cuts. Pair this with the interrupted mock test above.

## Evidence for issue 37

Copy this table into a private run record. Include commit, date, reviewer, test hardware, OS, SDK, build logs and image digest. Record failures and blocked checks explicitly. Keep any shared report free of secrets and personal content.

| Check | Evidence to record | Initial status |
| --- | --- | --- |
| Native checks and package | CI URL, playback smoke result, digest | Pending |
| Clean install and upgrade | Team, ticket, launch, before/after comparison | Pending |
| Two local modes | Mode, actual lengths, final words, network observations | Pending |
| Recuts and repair | Positions, omissions, export checks, unchanged original | Pending |
| Mock billing | Declined calls, estimated credits, interrupted calls, retries | Pending |
| Review | Reviewer, findings, fixes, rerun commit | Pending |

Historical results in the README apply to earlier development runs. No live billing check, release, recruitment or publication is part of this rehearsal.
