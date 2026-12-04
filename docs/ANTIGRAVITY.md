# Continue in Antigravity on Windows

Choose **Open Folder** in Antigravity and open the directory containing Package.swift and project.yml. The GitHub repository is the source of subsequent updates. An extracted ZIP works independently. To get a normal Git working copy, clone the repository into a new directory. [PersonalFitness repository](https://github.com/ComLloyd/PersonalFitness)

## Paste this into Neon

> Continue developing my native SwiftUI personal fitness app in this folder. Read README.md, STATUS.md, docs/INSTALL.md and the domain documents first. If the handoff folder contains PROJECT-BRIEF.md, use it as my complete feature brief. Check the latest GitHub Actions run for the exact revision before changing code. Resolve real compile or test failures, rerun the public standard macOS workflow and check that both Core and Enhanced SideStore IPAs can be downloaded. Preserve the five tabs, offline deterministic planner, confirmed-set history and local SQLite journal. Keep the budget at zero. Do not publish real health records, credentials, pairing files or local configuration. Use only synthetic fixtures in tests. Record exactly which simulator, packaging and physical iPhone checks have actually passed. The public remote is https://github.com/ComLloyd/PersonalFitness.

## Working from this snapshot

1. Read the [project status](../STATUS.md), then check the [current build](https://github.com/ComLloyd/PersonalFitness/actions/workflows/iphone.yml).
2. Run `swift test` in the project root on Windows. The iPhone app compiles on the public macOS runner.
3. Keep any personal journal or Apple account material outside this project. GitHub and Apple authentication belong in their respective local tools.
4. For a deployed update, preserve the app bundle identifier, use the same Apple account and export a backup before replacing the installed copy.

The native app already has an on-device SQLite database. The complete project can be edited in Antigravity without setting up a database service.
