# HabitStreak iOS

The iOS client for HabitStreak: tick off daily habits and watch your streaks grow.
The backend (Spring Boot + PostgreSQL) lives in [kumin/HabitStreak](https://github.com/kumin/HabitStreak).

## Layout

| Path | What it is |
| --- | --- |
| `HabitKit/` | Swift package: API models, `HabitAPI` client and the `HabitStore` screen state. All app logic lives here, tested with Swift Testing. |
| `HabitStreak/` | Draft SwiftUI views. They move into an Xcode app project that uses `HabitKit`. |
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
