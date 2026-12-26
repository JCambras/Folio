# Listening review for the Mac release

**Pending.** No candidate audio or human ratings are included. Run this alongside the [release demonstration](https://github.com/JCambras/Folio/issues/57) on a build containing the changes under evaluation. Each of the three recordings needs three independent human reviews. A passing report covers listening only.

## Freeze the candidate

From a clean checkout matching the build, create a private directory outside the repo. Use Python 3.9+ with no third-party packages.

```sh
run=$(mktemp -d "$HOME/Folio-review.XXXXXXXX")
git rev-parse HEAD
python3 Tests/Listening/score.py --blank > "$run/reviews.json"
echo "$run"
```

Enter the full commit as `revision`. Keep the build identifier, Mac and OS version, engine, actual writing mode, voices, saved plans, transcripts, source references, guides and exports in that directory. Start a fresh packet if the build changes. A changed recording needs fresh reviews.

Use the same stock host pair and Mac voices in Studio. Choose **Two hosts**, **Conversation**, **Everyday**, and **5 min** with **Fit my time**. Keep outside research off. Select **Producer Mode** before drafting each edition, or turn on **Let me review every script before recording** in the format options. Confirm the Studio button says **Write 5-minute script**.

Import only the files listed for that edition. These fictional sources and simulated damaged log pages were made for Folio and may be copied, recorded and adapted for testing.

| Edition | Input and question | Reference checks for the second listen |
| --- | --- | --- |
| chapter | chapter.txt · Why can a faster ferry cost passengers time? | §§4.2–4.4. The mean trip rises from 16.5 to 17.5 minutes. A passenger-hour is the aggregate loss. If everyone arrives at minute zero, the faster ferry saves four minutes. |
| lecture | lecture.txt · Which lantern should we retest for the walk? | 00:47–01:41. B supplies 720 lumen-hours in six hours, 960 over eight. A goes dark after four hours. Cold performance is unknown. |
| scan | [scan.jpg](../Tests/Listening/scan.jpg), then [scan-08-unreadable.pdf](../Tests/Listening/scan-08-unreadable.pdf) · What can the crew infer about water loss? | Page 07. The gauge falls 150 liters between 08:00 and 10:00. Outflow was not metered, so leakage is unproven. The noon reading is obscured. Page 08 is entirely unreadable and must appear as skipped. |

For the scan edition, add both files to the same Studio draft in the listed order before writing. In **Check your sources**, keep page 07 and confirm that the page 08 PDF is marked **Missing**. Choose **Write episode**, then **Use readable material** to approve skipping page 08. Record the exact skipped-source label that Folio shows. If page 08 is absent from source review or is treated as readable, stop and log what happened.

Check the draft against the source before choosing **Record on Mac**. Stop for unresolved factual errors. Log a blocked attempt and leave missing results pending. For each finished export, record `audio_sha256` from `shasum -a 256` and `measured_seconds` from the encoded file at full precision, for example with an installed ffprobe.

```sh
shasum -a 256 "$run/chapter.mp3"
ffprobe -v error -show_entries format=duration -of csv=p=0 "$run/chapter.mp3"
```

Repeat for lecture and scan. In `evidence`, map audible claims by elapsed time to passages and record verification findings or a private file reference. In `omissions`, transcribe labels and where they appear in Sources, transcript and guide. Write “none” only after checking. For each of the four `checks`, true means a defect was found, false means explicitly checked and clear, null means unchecked. Include elapsed times for defects in the evidence.

## Collect reviews independently

Give each listener a blank review row and the same finished export. Withhold other ratings. Listen once without the transcript. Write down the main question and answer, then replay with the source to verify claims. Use distinct pseudonyms. Enter five numbers from 1 to 10 for each listener. A 10 meets the description throughout, 8 means a minor distracting lapse, 5 needs revision and 1 is unusable. Intermediate scores are allowed.

- **Accuracy** preserves quantities, attribution, conditions and uncertainty.
- **Conversation** has distinct roles and responsive turns without scripted agreement.
- **Storytelling** raises the question early, connects examples and lands the ending.
- **Learning** lets the listener explain the answer and its limits unaided.
- **Audio** keeps both voices clear, balanced and comfortably paced through the final word.

Record each concern in the listener's `concerns` list, for example `{"at":"01:12","kind":"note","detail":"Pause before the comparison"}`. Use elapsed MM:SS. Use `factual_error`, `missing_conclusion`, `inaudible_speech` or `hidden_gap` for blockers. Use an empty list only after listening with no concerns. Leave unanswered fields null. A coordinator should verify independence and match every review to the export before entering it.

## Report

```sh
python3 Tests/Listening/score.py < "$run/reviews.json" > "$run/report.txt"
result=$?
cat "$run/report.txt"
echo "$result"
```

Keep the packet and report together with the release evidence. Exit 0 requires all three editions to pass individually. Each needs its own recording and 15 ratings with an unrounded mean of at least 9.5. A lower mean, any blocker, any overrun or a shared audio hash fails (exit 1), even if other evidence is pending. Incomplete evidence or reviews without a known failure remain pending (exit 2). Invalid input also stops the run with a diagnostic. Never treat pending as approval. The scorer checks recorded data. It cannot listen, verify the export or establish reviewer independence.

## Dialogue checklist (#26)

Listen once without the transcript. Use the tank report in `Tests/WriterChecks.swift` for a short exchange and a longer source for transitions. Check guided reading and on-device dialogue separately. Record mode, voices, requested and actual duration, and a timestamp for each issue. Mark each item pass, revise, or unavailable.

- **Opening** — Can you state the central question by the third turn?
- **Roles** — Does one host probe and the other explain with evidence? Does a solo host give you time to think?
- **Transitions** — Does the next question follow the previous answer without a repeated summary or forced agreement?
- **Fidelity** — Compare the recording against the report. The seal lost exactly 12.5 liters. The inspector’s quoted “Absolutely” belongs to the testimony. Check quantities, units, attribution and uncertainty in every example.
- **Ending** — Can you explain why pressure fell? Listen for a complete answer within the chosen time and no generic sign-off.
- **Disclosure** — Does the draft identify source readings, including worked examples?

Flag changed facts or a clipped conclusion before release. The scripted model fixture checks editing behavior only. Record actual local model and listening results separately.
