# Project status

Use the latest Actions run for the exact commit you are installing. A commit on main is not proof that an IPA was produced. [iPhone build history](https://github.com/ComLloyd/PersonalFitness/actions/workflows/iphone.yml)

| Area | Implementation and evidence |
| --- | --- |
| Training | Seven-day planner, goal priorities, equipment profiles, movement restrictions, exercise preferences, session duration and substitutions. Actual confirmed sets drive progression. Includes manual workouts, pause/resume, rest timers, durable in-progress sessions and optional exercise demonstrations. |
| Body and Activity | Front/rear 21-region body map, weighted direct and indirect training, selectable analytics, calendar, streaks, period reports, historical records and Fitness Wrapped. |
| Nutrition | Manual and custom food, cached product lookup, barcodes, confirmed photo suggestions, meal recipes, diet/allergy filters, hydration and trends. |
| Coach | Offline journal answers and confirmed planner edits. Foundation Models and the optional free cloud router can interpret intent. Numerical answers and proposed edits are resolved on the device. General conversation is bounded to the supported coaching topics. |
| Storage | Versioned SQLite, consistent saves, local backups with import validation, restoration and rollback. Optional user-initiated nearby snapshot transfer. Simultaneous edits on two devices require choosing the authoritative copy. |
| Compatibility | Core build has no HealthKit entitlement or widget dependency. Enhanced build requests HealthKit read access and embeds the Live Activity widget. Source documents and the device protocol are linked in the installation guide. |
| Tests performed | 30 offline `FitnessCoreTests` passed on Windows Swift 6.4.3 and macOS Xcode 26. On GitHub Actions `macos-15` (run `47261016967`, commit `418d4a2`), the enhanced app compiled with zero Swift warnings, `AppTests` and `UITests` (`JournalUITests`) passed on the iPhone 16 Pro (iOS 18.5) simulator, five tab screenshots were exported and visually inspected, and both `PersonalFitness-Core.ipa` and `PersonalFitness-Enhanced.ipa` were packaged, code-signed ad-hoc, verified against `SHA256SUMS`, and confirmed downloadable in the `PersonalFitness-SideStore` artifact. Follow-up UI/UX polish and an additional `ArchiveTests` nutrition-restore regression test are queued for verification in the latest Actions run. |
| Hardware verification pending | Free-account signing and seven-day refresh, HealthKit entitlement retention under SideStore, Watch-origin reading, real GPS including screen lock, barcode/photo accuracy, local notifications, Live Activities, nearby transfer, VoiceOver and Apple Intelligence performance on the target phone. |
| Model assessment | No bundled third-party language model. The hardware benchmark decision and limits are documented in the installation guide. Live OpenRouter inference needs an eligible owner's optional free key. |

Exercise contribution weights, recovery estimates and levels are training-journal heuristics. The catalog includes original cues and diagrams. Exercise-by-exercise professional validation and physical-device usability testing remain outstanding.
