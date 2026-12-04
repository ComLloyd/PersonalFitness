# Exercise library and training assumptions

FitnessCore ships 57 authored exercise records. Each has a stable ID, tracking unit, movement pattern, equipment requirements, experience level, primary muscles, normalized contribution weights, execution cue and form reminder. The planner computes substitutions from eligible movements and primary-muscle overlap. Users can add exercises with the same schema.

The bundled prose, visual geometry and animated movements were authored for this project. The package includes no third-party exercise photos or videos. All 57 built-in exercises (and custom exercises by movement pattern) render looping procedural kinematic demonstrations locally without network access. The numbers used for muscle allocation are design estimates and do not represent measured recruitment.

For chair-based squats, calf raises and wall presses, consult the NHS illustrated instructions. The ACSM position stand provides context on training with different equipment, working within individual capacity and adjusting volume to goals. These sources do not validate the software's numerical readiness model or each exercise entry. [NHS strength exercises](https://www.nhs.uk/live-well/exercise/strength-exercises/) · [ACSM resistance training position stand summary](https://acsm.org/resistance-training-guidelines-update-2026/)

A workout only contributes to history after the user confirms its sets and finishes. The planner uses completed sets, effort and the personal check-in to select future work. Reducing available time trims the remaining session. Missed sessions expire from the rolling schedule.
