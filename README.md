<img src="docs/icon.png" width="96" alt="Frivik Lift icon">

# Frivik Lift

A free, open-source strength-training log for iPhone and Apple Watch that tells you what to lift next.

<p>
  <img src="Project/AppStore/Screenshots/iPhone-6.9/2-workout.png" width="200" alt="Logging a set">
  <img src="Project/AppStore/Screenshots/iPhone-6.9/5-advice.png" width="200" alt="Progression advice">
  <img src="Project/AppStore/Screenshots/iPhone-6.9/4-progress.png" width="200" alt="Progress">
  <img src="Project/AppStore/Screenshots/Watch-Ultra/1-set.png" width="150" alt="Apple Watch">
</p>

## Features

- **Logbook:** 200+ exercises (barbell, dumbbell, machine, cable, bodyweight and assisted), routines, supersets, warm-up sets, notes and a plate calculator.
- **Fast set entry:** the set you're on opens large, with weight −/+, reps and reps in reserve (RIR) as tap targets. After a short set, the next one suggests what you managed.
- **Smart progression:** double progression within a rep range, load increases, holds and deloads, based on your recent sessions and RIR.
- **Progress:** estimated 1RM, top set, volume and best-reps charts, personal records, and weekly sets per muscle against the 10–20 sets range.
- **Rest timer** with a Live Activity on the Lock Screen and a Home Screen widget.
- **Apple Watch:** log sets with taps or the Digital Crown, see heart rate, rest countdown with a haptic; synced live with the iPhone.
- **Apple Health:** saves workouts and reads body weight (optional).
- **Backup and CSV export.**
- Localized in English, German, French and Spanish.

## Training features

- Rest presets for compound and isolation exercises are Time efficient (90/60 seconds), Muscle growth (default, 120/75) and Maximum strength (180/120). Set a custom base time in the exercise menu. Switching presets preserves exercise overrides.
- Optional smart rest adjusts the base by +30, +15, 0, −15 or −30 seconds for RIR 0, 1, 2, 3 or 4+. Minimize the countdown to edit the next set. After three or more same-load working sets, a drop of at least two reps and 25% from first to last can prompt a 30-second increase for future workouts. This heuristic requires confirmation.

- Swipe between exercise pages or use the arrows. Tap the weight for decimal entry. Pull up the bottom bar for all exercises, set targets, results and workout notes. The progress bar counts all planned sets, including warm-ups.
- RIR is shown by default. Change it in Settings or the workout info panel. An empty rating stays unknown. The exercise chart compares the same working-set position, weight and reps across up to 12 matching sessions. Assisted and bodyweight comparisons require matching recorded body weight. A rating of 5 means 5 or more. The summary compares recorded reserve, not measured strength.

- Choose a full-body, upper/lower or push/pull/legs plan from Train. Adding a plan keeps existing routines and skips matching exercise sequences.
- Set a weekly goal on Train. Progress lets you choose main lifts and tap muscle groups to set individual weekly targets and see six weeks of history.
- Finished sessions show working sets, duration, volume, estimated 1RM records and next targets. Mixed working weights keep their individual set values.
- Settings → Recovery separately requests read access for sleep, resting heart rate and HRV. Sleep intervals are merged across sources from the previous evening to midday. Today's averages are compared with daily averages from the preceding 14 days when at least five days are available. The comparison and check-in do not change targets or go into backups.

## Privacy

Frivik Lift has no account, no ads, no analytics and no networking code. Everything stays on your devices.
See the [privacy policy](https://frivik.github.io/lift/privacy.html).

## Building

Requirements: Xcode 26 or later (built with Xcode 27), iOS 17+, watchOS 10+.

1. Open `FrivikLift.xcodeproj`.
2. In **Signing & Capabilities**, set your own team for the `FrivikLift`, `FrivikLiftWidgets` and `FrivikLiftWatch` targets.
   If you don't use the original bundle IDs, change `app.frivik.lift` (and the `.Widgets` / `.watchkitapp` suffixes,
   plus `WKCompanionAppBundleIdentifier` in the watch target) to your own.
3. Run the `FrivikLift` scheme. Launch with `-seedDemoData` to fill the app with sample workouts.

Run the tests with:

```bash
xcodebuild test -project FrivikLift.xcodeproj -scheme Frivik Lift -destination 'platform=iOS Simulator,name=iPhone 17'
```

### Project layout

| Folder | Contents |
|---|---|
| `FrivikLift/` | iPhone app: SwiftUI views, SwiftData models, progression logic |
| `FrivikLiftWatch/` | Apple Watch app |
| `FrivikLiftWidgets/` | Widget and rest-timer Live Activity |
| `Shared/` | Code shared by the app, watch and widget (watch sync protocol, set order) |
| `FrivikLiftTests/` | Unit tests |
| `Project/` | Everything around the app: Info.plists and entitlements (`Config/`), String Catalog scripts (`Localization/`, run `python3 Project/Localization/make_catalogs.py build/DerivedData` after a build), store listing, screenshots and icon scripts (`AppStore/`) |
| `docs/` | Website and privacy policy (GitHub Pages) |

## License

[MIT](LICENSE)
