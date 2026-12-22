# Mammioux

Mammioux is an iPhone app for timing and logging baby feedings. It times breastfeeding on each side and records bottle feeds, so parents can see at a glance which side they used last, how long each feeding lasted, and how much the baby drank.

The app is written in SwiftUI and stores everything on the device with Core Data. It has no accounts, no network sync, and no analytics.

## Features

- **Timer for each side.** Tap the left or right breast to start a timer. Tapping the other side stops the first one and starts the second, so switching sides during a feeding takes one tap.
- **Goal per side.** Each side shows a goal in minutes, set in Settings (10 minutes by default). The timer turns green when the goal is reached.
- **Bottle feeds.** Tap the bottle to start a bottle feed. Tap it again when the baby is done and enter how much they drank. The amount starts out filled in with the bottle size.
- **Feeding log.** Start and stop events are grouped into feedings, and feedings are grouped by day. Each feeding shows its start time, total length, time on each side, and bottle amount. Each day's footer shows the number of feedings and the total from bottles. Swipe a feeding to delete it.
- **Sharing.** The share button exports the log as a CSV file (for Mail, Files, or AirDrop) or as plain text (for Messages and similar apps).
- **Units.** Bottle amounts can be shown in milliliters or fluid ounces. The default follows the region's measurement system. Amounts are always stored in milliliters, so changing units doesn't change any recorded data.
- **Baby's name.** If you enter a name, it appears on the main screen, in prompts, and in exported logs.
- **Feeding guidelines.** The ⓘ button opens the WHO breastfeeding guidelines inside the app.
- **Timer sound.** A short tune loops while a feeding is in progress.

## Using the app

1. **Start a feeding:** tap the left breast 🤱, the bottle 🍼, or the right breast 🤱. The active button is highlighted and shows a spinner.
2. **Switch sides:** tap the other side. The app logs a stop for the first side and a start for the new one.
3. **Finish:** tap the active button again. For a bottle, enter the amount the baby drank and tap **Save**, or tap **Keep Feeding** to go back.
4. **Review the log:** the list under the buttons shows recent feedings, newest first. A feeding that is still running shows *In progress*.
5. **Settings (⚙︎):**
   - Baby's name
   - Goal for each side (1–60 minutes)
   - Bottle units and bottle size
   - **Restore Recommended Settings** (10 minutes per side, about 60 ml / 2 oz bottle)
   - **Delete All Feeding Records** (asks for confirmation first)

### How feedings are grouped

The log stores separate *start* and *stop* events. `FeedingSessionBuilder` turns those events into feedings using these rules:

- If no side is running and more than **30 minutes** pass before the next start, that start begins a new feeding.
- Starting one method closes any other method that is still running. Older versions of the app didn't log a stop when you switched sides, and this rule handles those records too.
- A start with no matching stop counts as *in progress* for up to **2 hours**. After that, its length is treated as unknown and left out. An unfinished bottle feed still counts with the bottle size it was started with.

The on-screen timers also reset to zero when a new feeding starts after a break longer than 30 minutes.

## Requirements

| Item | Version |
| --- | --- |
| Xcode | 26 or later |
| iOS deployment target | 26.6 |
| Swift | 6 (strict concurrency) |
| Devices | iPhone |

## Building and running

1. Open `NewMammioux.xcodeproj` in Xcode.
2. Select the **NewMammioux** scheme and an iPhone simulator or device.
3. Build and run (⌘R).

To run the tests, press ⌘U.

## Project structure

```
NewMammioux.xcodeproj         Xcode project
NewMammioux/                  App target
├── NewMammiouxApp.swift      App entry point; sets up Core Data and settings (in-memory store for UI tests)
├── ContentView.swift         Main screen: the three feeding buttons above the log
├── SourceButton.swift        Button for one feeding method, with its timer or bottle size
├── NursingSession.swift      FeedingMethod, NursingSession (live feeding state and event logging), TimerSoundPlayer
├── StopWatch.swift           Observable one-second stopwatch driven by a Swift concurrency Task
├── FeedingSessions.swift     FeedingRecord/FeedingSummary, FeedingSessionBuilder, CSV/text export (Transferable)
├── NursingLog.swift          EventType and NursingEvent helpers
├── NursingLogView.swift      Log grouped by day, delete, share, and navigation to Settings and Info
├── UserSettings.swift        @Observable preferences stored in UserDefaults (also reads keys from older app versions)
├── UserSettingsView.swift    Settings form
├── VolumeUnit.swift          Milliliters / fluid ounces conversion and formatting
├── InfoWebView.swift         WHO guidelines page (WebKit for SwiftUI WebView)
├── Persistence.swift         PersistenceController (Core Data stack and preview data)
├── NewMammioux.xcdatamodeld  Core Data model
├── Images/                   Timer sound (MammiouxTimerSong.m4a)
├── Assets.xcassets           App icon, accent color
└── PrivacyInfo.xcprivacy     Privacy manifest
NewMammiouxTests/             Unit tests (Swift Testing)
NewMammiouxUITests/           UI tests (XCTest / XCUIAutomation)
```

### Architecture

- **SwiftUI with Observation.** `UserSettings`, `NursingSession`, and `StopWatch` are `@Observable` classes isolated to the main actor. `UserSettings.shared` is passed to views through `.environment(_:)`.
- **Core Data** holds one entity, `NursingEvent`:

  | Attribute | Type | Meaning |
  | --- | --- | --- |
  | `type` | Int16 | `EventType`: 0 start, 1 stop, 2 pump (reserved) |
  | `source` | Int16 | `FeedingMethod`: 0 left, 1 right, 2 bottle |
  | `timestamp` | Date | When the event happened |
  | `amount` | Int16 | Bottle amount in milliliters (bottle size on start, amount drunk on stop) |
  | `unit` | Int16 | Always 0 (milliliters) |
  | `annotation` | String? | Not used yet |

- **Pure grouping logic.** `FeedingSessionBuilder` works on `FeedingRecord` value snapshots, not on managed objects, so the grouping rules can be unit-tested without a Core Data store.
- **Sharing** uses `ShareLink` with a `Transferable` type (`FeedingLogExport`) that provides both a CSV file and plain text.

## Testing

- **Unit tests** (`NewMammiouxTests`, Swift Testing) cover stopwatch formatting and state, the feeding-grouping rules, CSV export, and `UserSettings` (defaults, saving, unit conversion, and reading settings from older app versions).
- **UI tests** (`NewMammiouxUITests`) launch the app with `-ui-testing`. This flag clears `UserDefaults` and uses an in-memory store, so every run starts empty. They cover the empty state, editing settings, and logging and then clearing a feeding.

## Privacy

All data stays on the device. The app makes one network request: loading the WHO guidelines page when you open it. The privacy manifest is in `NewMammioux/PrivacyInfo.xcprivacy`.

## Disclaimer

Mammioux is a logging tool, not medical advice. The default goals (10 minutes per side and about 60 ml / 2 oz per bottle for a newborn) are common starting points from WHO guidance. Follow your baby's cues and your pediatrician's advice.

## License

MIT. See [LICENSE](LICENSE).
