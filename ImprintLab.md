# Imprint Lab

[Imprint](README.md) · [Imprint Map](ImprintMap.md)

## Collect a labelled run

Open **Press settings → Test label** and choose what you plan to do. The pad shows the label for your next touch. Every touch keeps that label until you change it or restart the app. Labels have no effect on detection.

Try three touches per label with the same settings. Keep the misses in the run so you can compare the label with the result.

| Test label | What to try |
| --- | --- |
| Light hold | Rest your finger gently for two seconds, then lift. |
| Flat landing | Put your finger down flat and hold it there without adding pressure. |
| Finger roll | Slowly roll from fingertip to pad without intentionally pressing harder. |
| Quick press | Press deliberately right after touchdown, at a natural speed. |
| Gradual press | Increase pressure gradually until Pop. With Peek enabled, pause at Peek first. |

To test a single action, turn off **Enable Peek** and repeat the quick presses and flat landings. The CSV records the display, mode and sensitivity for each touch.

## History and sharing

Imprint Lab saves completed and interrupted touches locally. Tap the clock to open **Touch history**. Select a recording to see its graph, settings and the time from touchdown to each first activation.

- Use Share on the main screen to export all touches or just the latest one.
- For a narrated test, say the first touch number aloud. After the run, open that touch in History and share the range from there to the latest recording.
- Swipe left to delete one recording. To keep a recent run, open its first touch, tap the trash button and choose **Delete Earlier Touches**. **Clear All History** removes every listed recording after confirmation. Touch numbers stay unique after deletion.

CSV rows are ordered by touch number. `touch_id` matches the number shown in the app. `started_at_utc` is the touchdown time. `time_s` starts at zero on each touch and `session_time_s` includes the pauses since the first exported touchdown.

## Press settings

Pop is the default action. **Enable Peek** adds a lighter click before Pop. The app remembers your choice. Restore defaults returns to Pop only.

Choose a detector in **Press settings**. Smart is the default. If you previously turned the filter off, Original stays selected until you change it.

- **Smart** uses the digitizer reader shared with Imprint Map. It compares the estimated ellipse area and the HID quality reading with a reference contact. The score is a relative signal that can exceed 100%. At the first positive radius, Smart needs a matched contact with usable axes, orientation and positive quality. Otherwise it selects Filtered for that touch and displays “Radius fallback”. A later missing reading leaves the current stage and input source unchanged.
- **Filtered** uses the first positive radius as its reference. It stops detecting if the finger moves more than 12 pt before activation. In two stages, Pop requires another increase beyond the Peek reading of at least its reported tolerance or 5%, whichever is larger.
- **Original** uses radius growth from the first positive reading. Pop can occur in the very next event after Peek.

The numbers below are score thresholds for Smart and radius growth thresholds for the other two detectors. Use **Advanced** to adjust them. The app remembers the two modes separately.

| Sensitivity | Pop only | Peek followed by Pop |
| --- | ---: | ---: |
| Light | 15% | 15% and 40% |
| Medium | 25% | 25% and 60% |
| Firm | 40% | 40% and 80% |

On iOS 27.1 and later, the [hinge status](https://developer.apple.com/documentation/swiftui/view/onhingechange%28isenabled%3A_%3A%29) selects a separate inner display profile for a partially or fully open iPhone Duo. It starts on Light. A closed phone or a phone without a hinge uses the standard settings, initially Medium. Each touch keeps its starting profile through lift.

## How Smart detects a press

Each new reading can trigger or release a click immediately. Holding a finger in place can leave long gaps between readings. The screen keeps the last measurement until a new one arrives.

### Firm touchdown experiment

On the outer display with **Smart**, **Light** and **Pop only**, the first usable reading can trigger Pop. The lab uses a calibration from ten light taps with one thumb. It applies to a major radius of 36–50 pt, a contact at most twice as long as it is wide, and at most 2 pt of drift. A radius of 48 pt alone cannot trigger a click.

The experiment uses the paired signal calculation below with reference quality 0.8 and density 1.4, rounded up from the strongest light tap values. If that score reaches 15% on touchdown, Smart uses the higher of the calibrated and relative scores until the thumb relaxes below the reset threshold. The relaxed contact then becomes the reference for another press. The CSV keeps the measured radii and their actual change from touchdown, so the first row can have zero radius growth and a Pop.

### Relative detection

The first usable contact normally sets the reference. Smart uses these rules for every other display and sensitivity, and for touches that start below the firm touchdown threshold.

- Quality must increase by more than 5% of the mean of the reference and current quality readings.
- While both radii stay on their initial values, Smart can detect a rise in quality and density together. The paired score takes the smaller of the percentage rise in density and 50 times the quality change divided by the mean quality. A larger proportional rise in density than in quality is ignored. Once either radius changes, returning to the starting size cannot trigger this relative rule.
- After a radius changes, the equivalent radius (the square root of the product of the two radii) must grow by more than 1%. The score adds 70 times the fractional equivalent radius growth and 30 times the quality change divided by the mean. Density can change in either direction. Its absolute fractional change contributes up to three points.
- With Peek enabled, the first Pop needs to reach the Pop threshold and exceed the Peek reading by at least five score points. Peek and Pop fire in separate UIKit events. There is no minimum time between them.
- With the finger still, Smart releases Pop when the score falls 10% below the threshold, capped at a three-point gap. On Medium this means below 22.5 in Pop-only mode or below 57 with Peek enabled. It also releases when the score falls at least 5% and quality falls at least 15% from the strongest reading.
- A moving finger can narrow briefly and widen again during one press. Smart preserves the current stage through a dip while the area stays above 75% of its peak reading's area and quality stays above 60% of that reading's quality. Returning to light contact or shrinking back toward touchdown allows a normal release.
- A partial release returns to Peek when enabled, or to rest in Pop-only mode. To click again the score must reach the Pop threshold and rise at least 10% from its low, with a minimum five-point rise in two-stage mode. The area must also increase by more than 1% or quality by at least 25% from that low. Easing below 60% of the first threshold resets the detector.

### Flat contacts and finger rolls

- Smart treats a touch as flat when it starts with an equivalent radius of at least 36 pt or a length over 2.6 times its width. A growing footprint with at least double the reference quality and 50% more density before the first click sets a new reference. This absorbs the initial spread of a flat landing.
- A flat press needs at least 15% more quality than its reference. Beyond 18 pt of drift, the centre can travel up to 55% of the current major radius and 1.5 times the increase in that radius. The long axis must stay within 15° unless either contact is nearly round. Drift over 72 pt or a length over 4.5 times the width stops detection.
- For a smaller fingertip, Smart checks for movement across the pad and rotation before the first click. When the pad becomes rounder, Smart uses the wider contact to judge how far the centre can shift along the finger as it turns. The drift limit is 18 pt before activation and 36 pt afterwards. During an active Pop it can extend to the major radius at peak score, capped at 72 pt. A length over 2.6 times the width stops detection.
- A second contact stops Smart clicks until lift. Imprint Lab continues recording the primary contact. A second contact can disappear into the first and cause a sudden increase in radius. Imprint Map retains both tracks for studying that transition.

## Reading the signal

- UIKit supplies an approximate `majorRadius` and its ± tolerance in screen points. Finger angle can also change this value.
- The CSV keeps `change_pct` relative to the first positive reading. The radius measurements use `press_baseline_pt` and `press_change_pct`. The `detector` and `test_label` columns capture the setup at touchdown.
- The `input` column indicates digitizer or radius. Smart adds `minor_pt`, `estimated_area_pt2`, the raw `hid_*` fields and `score_pct`. A blank score means no score was evaluated for that sample. The first stop reason and time appear in `blocked_by` and `blocked_at_s`. The first additional contact is recorded separately in `second_contact_s` even when detection stopped earlier.
- Samples delivered together share an `event_time_s` value relative to touchdown. Older recordings leave this field empty and retain their original stages.
- Each point comes from a UIKit touch event, including coalesced readings. The graph leaves gaps for missing radii and intervals over 100 ms. The time axis can advance while the sample count stays unchanged.
- Max drift is the greatest straight-line displacement from touchdown. The CSV includes relative x and y offsets, mode, sensitivity, display and a separate row for lift or cancellation. The Peek column stays empty in Pop-only mode.
- For Original and Filtered, each click rearms after the change drops below its threshold by 20% of the threshold, capped at five percentage points.

### Why is touch radius reported in steps?

So far, we’ve tested only one device, an iPhone Duo. Across all 5,850 samples, every reported major radius fell on a multiple of approximately **12.107 points**. There were only 19 distinct major radii. That explains the familiar sequence of 36, 48, 60 and 73 points when rounded. A single step from the third level to the fourth looks like a 33% increase, while the same step from the fourth to the fifth looks like 25%. A percentage threshold can therefore respond differently depending on where the finger starts.

The steps were already present in the digitizer (HID) data. Multiplying the HID major radius by 678 reproduced UIKit’s radius in all 5,850 samples. Reading that field directly gave no extra precision. Quality and density had 3,423 and 3,422 distinct values respectively and changed 3,080 times while both radii stayed fixed. A flat radius trace can therefore hide changes in contact even when new samples arrive.

The spacing offers a clue. Dividing 12.107 by 678 gives roughly 1/56 in HID units. The touch controller might estimate contact size by counting sensor intervals, or software might round a finer estimate to fixed levels before reporting it. The recordings alone cannot distinguish these explanations or establish whether precision was deliberately limited. The ratio does not establish a physical sensor count.

To test this, slowly increase and release contact on each Duo display and repeat on another device. Record the display dimensions and OS version. Compare the distinct HID radii and the corresponding UIKit values at full precision. If the HID increment stays near 1/56 while the point spacing changes, that would support a common reporting scale. If the HID increment varies by panel, investigate panel-specific sensing or calibration. Until then, treat 12.107 points as a finding from these recordings only.

## Check the calculations

The signal analysis lives in `TouchLab/Analysis`.

```sh
(
  set -e
  checks_dir="$(mktemp -d)"
  trap 'rm -f "$checks_dir/TouchTraceChecks"; rmdir "$checks_dir"' EXIT
  xcrun swiftc -swift-version 6 TouchLab/Analysis/*.swift Tests/TouchTraceChecks.swift -o "$checks_dir/TouchTraceChecks"
  "$checks_dir/TouchTraceChecks"
)
```

## Replay Imprint Lab and Imprint Map exports

Pass one or more exports. Replay compares Filtered and Smart in Pop-only mode and runs Smart again with Peek enabled. Lab exports preserve UIKit event grouping and the recorded thresholds. The comparison uses the first threshold for Pop only. When adding Peek to a Pop-only recording, it uses the preset's second threshold or Medium for a custom level, always at least five points above Peek. Map exports use Medium and lack event grouping.

Replay follows the primary contact and stops Smart when a second contact begins. The output gives each activation and observed Pop release in milliseconds. A trace that ends while Pop is active has no separate release time. Use a device to check how the clicks feel.

```sh
(
  set -e
  replay_dir="$(mktemp -d)"
  trap 'rm -f "$replay_dir/ReplayMaps"; rmdir "$replay_dir"' EXIT
  xcrun swiftc -swift-version 6 TouchLab/Analysis/*.swift Tests/ReplayMaps.swift -o "$replay_dir/ReplayMaps"
  "$replay_dir/ReplayMaps" "/path/to/Imprint Map.csv" "/path/to/Imprint Lab.csv"
)
```
