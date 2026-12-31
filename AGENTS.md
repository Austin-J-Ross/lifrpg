# Lifrpg development

## First rule: never open more than 2 iPhone simulators

Never have more than 2 iPhone simulators open on the owner's MacBook. The limit is for the whole Mac: simulators that other sessions opened and the clones that parallel testing makes all count.

- Before you open one or run tests, count what is open: `xcrun simctl list devices booted` and `xcrun simctl --set testing list devices booted`. If 2 are open, wait.
- Always pass `-parallel-testing-enabled NO` to `xcodebuild`. `scripts/ios-tests` does this, and stops if a run would open a third.
- Shut down each simulator that you opened as soon as you finish with it.

## Architecture

The iPhone application lives in `ios/` and uses SwiftUI and Foundation. It has no package or runtime network dependencies.

SwiftUI provides native navigation, forms, file import and export, photo selection and app icon badges. The original browser app has been removed. Keep support for importing its version 1 and version 2 backups.

- `ios/LifeRPG/Core/Models.swift` defines the JSON-compatible data model.
- `ios/LifeRPG/Core/Rules.swift` implements XP, habits and local-time health changes.
- `ios/LifeRPG/Core/CheckIns.swift` models MP from logged sleep with SAFTE, caffeine and mood, and holds the check-in data.
- `ios/LifeRPG/Core/Store.swift` validates backups, migrates version 1, saves atomically, and updates the app icon badge.
- `ios/LifeRPG/Views/` contains the native screens and file workflows.
- `ios/LifeRPG/Resources/` contains the app icon and the bundled shopping catalog.
- `ios/LifeRPGTests/` and `ios/LifeRPGUITests/` contain XCTest and UI automation tests.

User data stays in the app's Application Support directory, excluded from device backup. Exports are user-initiated through the Files picker. Imported recordings are stored separately on the device. Do not add cloud services, telemetry, web requests or remote price lookup. The bundled catalog and manual pricing remain available.

## Development

Open `ios/LifeRPG.xcodeproj` in Xcode and select the shared LifeRPG scheme. Use the iPhone 17 Pro simulator with iOS 26.3 when available.

```sh
xcodebuild -project ios/LifeRPG.xcodeproj -scheme LifeRPG \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -derivedDataPath /tmp/lifrpg-derived build
```

### Tests

Do not run the whole suite while working on a change. Run the tests that the change affects, and run everything once when the feature is finished.

```sh
scripts/ios-tests affected             # after each change
scripts/ios-tests full --feature-done  # once, when the feature is finished
```

`affected` compares the code with the last run and adds any test that failed then. `full` refuses to start until the affected tests pass on the current code. Set `IOS_TEST_DESTINATION` to use another simulator. A Claude Code hook refuses `xcodebuild test` and `test_sim` unless they name single tests with `-only-testing:Target/Class/testName`.

`ios/test-map.json` lists the tests that cover each file. When you add a test or a Swift file, add it there. Until then, a new test runs for every app change and a new file runs the default tests. `scripts/ios-tests check` lists what is missing.

Run tests only on the owner's MacBook. Do not add GitHub workflows that run them. In a session without access to that Mac, leave the tests to a session that has it, and say in the pull request which tests have not run.

With MobileBuildMCP, set the project path to `ios/LifeRPG.xcodeproj` as an absolute path, scheme to LifeRPG and simulator to iPhone 17 Pro. Use build_run_sim, test_sim and screenshot to verify changes. Debug launch argument `--demo-screenshot` loads a disposable example. Add `--screen-classes` or `--screen-quests` to show those tabs. `--ui-testing` uses a separate temporary store. These modes are absent from Release builds.

The icon badge and the check-in reminders require iOS notification permission. The app requests it on first launch. If denied, enable notifications and badges in iPhone Settings for LifeRPG. Changes to quests update the count on each successful save. The operating system controls whether the badge is visible.

## Physical iPhone

Connect and trust the iPhone, enable Developer Mode if prompted, and open the project in Xcode. Select the LifeRPG target, choose your development team under Signing & Capabilities, and use a unique bundle identifier if needed. Select the connected iPhone and Run. No signing credentials are stored in this repository.

About shows the version, build number, build time and release notes for the last three versions. For each update that you install on the phone, raise `MARKETING_VERSION` in both LifeRPG target configurations and add a note to the top of `ReleaseNote.all` in `ios/LifeRPG/Views/MoreView.swift`. The build number changes by itself on every build.
