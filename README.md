# Personal Fitness for iPhone

Open this directory as the project root in Antigravity on Windows. The application is native SwiftUI for iPhone 15 Pro and runs on iOS 17 or later. “Personal Fitness” is a working name. The training engine, local journal, body analytics, food log and rule-based coach run offline.

**Install on your phone** using the [SideStore guide](docs/INSTALL.md). **Continue development** using the [Antigravity handoff](docs/ANTIGRAVITY.md). See [project status](STATUS.md) for verification and device-dependent work.

## Project layout

| Directory | Responsibility |
| --- | --- |
| Sources/FitnessCore | Training prescription and progression, exercise library, confirmed session history, nutrition arithmetic, health import, recovery and report calculations |
| Tests/FitnessCoreTests | Offline Swift package tests with synthetic fixtures |
| App | Native five-tab journal, SQLite storage, backup and restore, device integrations, coach and notifications |
| Shared and Widget | ActivityKit attributes and Lock Screen / Dynamic Island workout presentation |
| AppTests and UITests | SQLite and backup behavior, coach confirmation and simulator journeys |
| Build, project.yml and .github/workflows | Xcode project generation, simulator tests, device compilation and IPA packaging |

## Build and test

With Swift and its Windows prerequisites installed, run `swift test` from this directory. On macOS, install Xcode 26 and XcodeGen, run `python3 Build/generate.py --enhanced`, then open PersonalFitness.xcodeproj. The workflow selects an available Xcode 26 and iPhone simulator. Apple's frameworks and the iPhone binary build run on macOS. [Windows Swift installation](https://www.swift.org/install/windows/)

Push reviewed changes to main to start the public standard macOS runner, or choose **Run workflow** on the Actions page. Successful jobs offer **PersonalFitness-SideStore**, containing the Core and Enhanced IPAs and SHA-256 hashes. The workflow has read-only repository permissions and skips private repositories. [iPhone builds](https://github.com/ComLloyd/PersonalFitness/actions/workflows/iphone.yml) · [GitHub billing](https://docs.github.com/en/billing/concepts/product-billing/github-actions)

## Journal data

The app starts with an empty history. SQLite commits each mutation before SwiftUI publishes it. User-selected exports include private health and location data. Backups and nearby transfer copies are for the owner's devices. The separate Keychain credential stays on the phone. A core journal backup can be restored in either app variant. Only app source, build metadata, documentation and synthetic test fixtures belong in the public repository.

[Activity and health calculations](docs/Activity.md) · [Nutrition data and attribution](docs/Nutrition.md) · [Exercise library](docs/Exercise-library.md)
