# Native iPhone engineering plan

The target is a personal iPhone 15 Pro running iOS 17 or later. The bundle’s working display name is Personal Fitness. The product name can change independently of the bundle identifier used for updates.

1. Verify the free provisioning matrix, SideStore refresh requirements and standard public GitHub Actions billing. Keep signing credentials on the phone. Produce a baseline IPA and an enhanced IPA with HealthKit and a Live Activity extension.
2. Put the offline training, activity, nutrition and recovery models in the Foundation-only FitnessCore Swift package. Unit tests exercise the same calculations used by SwiftUI. Keep recorded sets separate from plans.
3. Share a single transactional local store across the five tabs. Persist a confirmed mutation before publishing UI state. Version backups and retain a rollback snapshot before replacement. Leave provider credentials in the iOS Keychain.
4. Build editable onboarding, a context-aware dashboard, a guided workout, granular muscle analytics, an activity calendar and food logging. Explicitly represent unavailable data. Add capability-gated native sensors, on-device food suggestions, a read-only language model and validated coach actions.
5. Build and run core tests and iOS simulator tests on a standard public macOS runner. Package device binaries and verify their bundle structure. Record actual test evidence, remaining hardware checks and known gaps in STATUS.md.
