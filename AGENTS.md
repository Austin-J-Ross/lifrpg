# Lifrpg development

## Architecture

The existing React and TypeScript GitHub Pages application remains in `src/`. The standalone iPhone application lives in `ios/` and uses SwiftUI and Foundation. It has no package or runtime network dependencies.

SwiftUI provides native navigation, forms, file import and export, photo selection and app icon badges. Capacitor would reuse more of the web interface and its rules, but would require a JavaScript build and native bridge for the badge and file handling. The Swift implementation keeps the app independent of web tooling. Keep the two rule implementations aligned when changing mechanics.

- `ios/LifeRPG/Core/Models.swift` defines the JSON-compatible data model.
- `ios/LifeRPG/Core/Rules.swift` implements XP, habits and local-time health changes.
- `ios/LifeRPG/Core/Store.swift` validates backups, migrates version 1, saves atomically, and updates the app icon badge.
- `ios/LifeRPG/Views/` contains the native screens and file workflows.
- `ios/LifeRPG/Resources/` contains the app icon and the bundled shopping catalog.
- `ios/LifeRPGTests/` and `ios/LifeRPGUITests/` contain XCTest and UI automation tests.

User data stays in the app's Application Support directory, excluded from device backup. Exports are user-initiated through the Files picker. Imported recordings are stored separately on the device. Do not add cloud services, telemetry, web requests or remote price lookup. The web app's optional online price search is unavailable in the offline app. The bundled catalog and manual pricing remain available.

## Development

Open `ios/LifeRPG.xcodeproj` in Xcode and select the shared LifeRPG scheme. Use the iPhone 17 Pro simulator with iOS 26.3 when available.

```sh
xcodebuild -project ios/LifeRPG.xcodeproj -scheme LifeRPG \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -derivedDataPath /tmp/lifrpg-derived build

xcodebuild -project ios/LifeRPG.xcodeproj -scheme LifeRPG \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  -derivedDataPath /tmp/lifrpg-derived test
```

With MobileBuildMCP, set the project path to `ios/LifeRPG.xcodeproj` as an absolute path, scheme to LifeRPG and simulator to iPhone 17 Pro. Use build_run_sim, test_sim and screenshot to verify changes. Debug launch argument `--demo-screenshot` loads a disposable example. Add `--screen-classes` or `--screen-quests` to show those tabs. `--ui-testing` uses a separate temporary store. These modes are absent from Release builds.

The icon badge requires iOS badge permission. The app requests it on first launch. If denied, enable badges in iPhone Settings for LifeRPG. Changes to quests update the count on each successful save. The operating system controls whether the badge is visible.

## Physical iPhone

Connect and trust the iPhone, enable Developer Mode if prompted, and open the project in Xcode. Select the LifeRPG target, choose your development team under Signing & Capabilities, and use a unique bundle identifier if needed. Select the connected iPhone and Run. No signing credentials are stored in this repository.

## Web application

The GitHub Pages workflow and existing web sources remain unchanged. Use the commands in README.md for web development.
