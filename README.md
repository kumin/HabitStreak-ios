# HabitStreak iOS

The iOS client for HabitStreak: tick off daily habits and watch your streaks grow.
The backend (Spring Boot + PostgreSQL) lives in [kumin/HabitStreak](https://github.com/kumin/HabitStreak).

## Layout

| Path | What it is |
| --- | --- |
| `HabitKit/` | Swift package: API models, `HabitAPI` client and the `HabitStore` screen state. All app logic lives here, tested with Swift Testing. |
| `HabitStreak.xcodeproj`, `HabitStreak/` | The iOS app (iOS 17+, iPhone). Its SwiftUI views get all data from `HabitStore` in `HabitKit`. |
| `Info.plist` | Only allows plain HTTP to local addresses, for the dev backend on `localhost:8080`. |
| `scripts/test.sh` | Runs the `HabitKit` tests. |

## Requirements

- Swift 6 (Xcode 16+, or the Command Line Tools for running the package tests)
- Xcode with an iOS 17+ Simulator to run the app
- The backend running locally on `http://localhost:8080` (see the backend README)

## Tests

```sh
scripts/test.sh
```

Works with full Xcode and with only the Command Line Tools (the script passes the Swift Testing
framework paths the Command Line Tools need).

## Run the app

1. Start the backend (see the backend README): `scripts/db.sh`, then `scripts/backend.sh`.
2. Open `HabitStreak.xcodeproj` in Xcode, pick an iPhone simulator, and press ⌘R.

Or from the command line:

```sh
xcodebuild -project HabitStreak.xcodeproj -scheme HabitStreak \
  -destination 'platform=iOS Simulator,name=iPhone 18 Pro' build
```

The simulator reaches the backend at `http://localhost:8080`. A real iPhone can't, because the backend only listens on the Mac itself.
