# Imprint Map

Open `TouchLab.xcodeproj`, choose the **ImprintMap** scheme and run it on an iPhone with iOS 17.5 or later. Imprint Map installs alongside Imprint Lab and keeps its own recordings.

## Try a touch

1. Press lightly, then roll your fingertip. The coloured print follows the reported centre at screen scale. The separate panel lets you watch it while your finger covers the screen.
2. Add a second finger and lift the first. The second keeps its colour and number. Each new contact gets another number, even if you use the same finger again.
3. Lift all fingers to save. Tap the map title to choose **Last prints**, **Largest prints** or **Coverage**. Coverage fills every sampled footprint for each finger. It shows where you touched over the whole recording. Gaps between samples stay empty.
4. Tap the clock and select a recording. Drag the time slider to inspect the contacts at that moment. Use Share to export a single map or all maps. **Clear screen** leaves the saved copy in history.

## Interpreting the shape

[UIKit](https://developer.apple.com/documentation/uikit/uitouch/majorradius) supplies the centre and approximate major radius in points. The cross marks the centre. The faint band scales the outline by the reported radius tolerance. A missing radius leaves just the cross.

Imprint Map also looks for [digitizer data](https://github.com/apple-oss-distributions/IOHIDFamily/blob/main/IOHIDFamily/IOHIDEvent.cpp) on touch events delivered to its own view. With a valid pair of radii, it scales the UIKit radius by the ratio of the two digitizer radii to estimate the short radius. It interprets twist as clockwise degrees from horizontal in portrait. The area estimate is π × long radius × short radius. A **Radius estimate** uses a circle when the extra data is unavailable.

To check your screen, hold a finger flat along the long edge, then repeat across the short edge. In history, compare **Raw radii** and **Raw twist**. A constant angle or identical radii across these trials can indicate limited shape information. The event contains summary measurements. Reconstructing the outline of the skin against the glass would need spatial data such as the [sensor images used by CapContact](https://siplab.org/projects/CapContact).

## Data

CSV rows are grouped by `map_id` and `contact_id`. Coordinates use the top left of the full view as the origin, with positive y down. `time_s` starts at the first finger's touchdown and is shared by all contacts in that map. `session_time_s` includes pauses between exported maps. Sort by this column to interleave the fingers. End and cancellation rows close each contact.

`source` identifies the estimate as `digitizer`, `uikit` or `position`. The `hid_*` columns retain raw readings where available. Width, height, major radius, tolerance and estimated minor radius use points. Estimated areas use square points. Density, quality and irregularity are scalar readings, with no locations attached to them.

## Standalone checks

Run on a Mac with Xcode selected.

```sh
(
  set -e
  checks_dir="$(mktemp -d)"
  trap 'rm -f "$checks_dir/FingerMapChecks"; rmdir "$checks_dir"' EXIT
  xcrun swiftc -swift-version 6 TouchLab/Analysis/RecordingHistory.swift TouchLab/Analysis/DigitizerReading.swift ImprintMap/Analysis/*.swift Tests/FingerMapChecks.swift -o "$checks_dir/FingerMapChecks"
  "$checks_dir/FingerMapChecks"
)
```
