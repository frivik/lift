<img src="docs/icon.png" width="96" alt="Blovik icon">

# Blovik

A free, open-source strength-training log for iPhone and Apple Watch that tells you what to lift next.

<p>
  <img src="AppStore/Screenshots/iPhone-6.9/2-workout.png" width="200" alt="Logging a set">
  <img src="AppStore/Screenshots/iPhone-6.9/4-advice.png" width="200" alt="Progression advice">
  <img src="AppStore/Screenshots/iPhone-6.9/3-progress.png" width="200" alt="Progress">
  <img src="AppStore/Screenshots/Watch/1-set.png" width="150" alt="Apple Watch">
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

## Privacy

Blovik has no account, no ads, no analytics and no networking code. Everything stays on your devices.
See the [privacy policy](https://pianoreader.github.io/blovik/privacy.html).

## Building

Requirements: Xcode 26 or later (built with Xcode 27), iOS 17+, watchOS 10+.

1. Open `Blovik.xcodeproj`.
2. In **Signing & Capabilities**, set your own team for the `Blovik`, `BlovikWidgets` and `BlovikWatch` targets.
   If you don't use the original bundle IDs, change `app.blovik.Blovik` (and the `.Widgets` / `.watchkitapp` suffixes,
   plus `WKCompanionAppBundleIdentifier` in the watch target) to your own.
3. Run the `Blovik` scheme. Launch with `-seedDemoData` to fill the app with sample workouts.

Run the tests with:

```bash
xcodebuild test -project Blovik.xcodeproj -scheme Blovik -destination 'platform=iOS Simulator,name=iPhone 17 Pro'
```

### Project layout

| Folder | Contents |
|---|---|
| `Blovik/` | iPhone app: SwiftUI views, SwiftData models, progression logic |
| `BlovikWatch/` | Apple Watch app |
| `BlovikWidgets/` | Widget and rest-timer Live Activity |
| `Shared/` | Code shared by the app, watch and widget (watch sync protocol, set order) |
| `BlovikTests/` | Unit tests |
| `Localization/` | Scripts that generate the String Catalogs (`python3 Localization/make_catalogs.py` after a build) |
| `AppStore/` | Store listing text and screenshots |
| `docs/` | Website and privacy policy (GitHub Pages) |

## License

[MIT](LICENSE)
