# Build, install, refresh and update

## Download a build

Open a successful run of **iPhone build and tests** while signed in to GitHub. Download **PersonalFitness-SideStore** under Artifacts and extract the ZIP. Check the IPA against SHA256SUMS with PowerShell `Get-FileHash -Algorithm SHA256 <path-to-ipa>`. A source ZIP opens in Antigravity. A device IPA opens in SideStore. [Workflow runs](https://github.com/ComLloyd/PersonalFitness/actions/workflows/iphone.yml) · [GitHub artifact downloads](https://docs.github.com/en/actions/managing-workflow-runs-and-deployments/managing-workflow-runs/downloading-workflow-artifacts)

| Choose | Included capabilities |
| --- | --- |
| PersonalFitness-Core.ipa | Local planner, logging, body and activity analytics, nutrition, coach, GPS, local reminders, manual health input and Apple Health XML import. Single app ID. |
| PersonalFitness-Enhanced.ipa | Core features plus direct HealthKit reads and a widget extension for local Live Activities. Signing the extension uses another app ID. Keep extensions when SideStore offers that choice. |

## First installation from Windows

1. On your iPhone, install LocalDevVPN. On Windows, install iloader from SideStore's official prerequisites page and follow its current requirements. Connect the unlocked phone over USB, accept the device trust prompt, select the phone in iloader and install **SideStore (Stable)**. Enter Apple credentials only in the signing tool's own interface. [Prerequisites](https://docs.sidestore.io/docs/installation/prerequisites.html) · [Installation walkthrough](https://docs.sidestore.io/docs/installation/install.html)
2. Trust your developer app in **Settings → General → VPN & Device Management**, enable Developer Mode when prompted and complete the required restart. Connect LocalDevVPN, open SideStore, sign in with the same account and refresh SideStore itself. If prompted for pairing, use the pairing file generated for this phone. Keep it private.
3. Save the desired IPA to Files on the iPhone. In SideStore, open **My Apps**, tap **+** and select that IPA. Keep the Enhanced widget extension if you want Live Activities. Upon launch, choose preferences and tap **Build my week**. All health permissions are optional.
4. Start with a short manual workout. Confirm one set, leave the app, reopen it, and check the active workout. Finish the session and review Activity. Only your own confirmed work should appear.

## Keeping it installed

Free provisioning profiles expire after seven days. Apple currently documents up to three installed apps per device, three devices and ten app IDs per seven-day period. SideStore counts toward the app limit. With Wi-Fi and LocalDevVPN active, refresh **both** SideStore and Personal Fitness before expiry. Ordinary app use requires neither VPN nor a running PC. iOS may defer background refresh, so check the expiration counters. If SideStore has expired or pairing has broken after an iOS update, use the official recovery instructions on Windows. [Apple membership and devices](https://developer.apple.com/support/compare-memberships/) · [SideStore FAQ](https://docs.sidestore.io/docs/faq.html) · [Error guide](https://docs.sidestore.io/docs/troubleshooting/error-codes)

For an update, first export a journal backup under **Today → Profile → Back up or restore**. Install the new IPA over the current app with the same Apple account and bundle identifier. Deleting the installed app can delete its local journal. If the enhanced build encounters an entitlement or extension signing error, export first, then try the Core package. Health XML imports run locally from the unzipped export.xml in Apple's export. [Health export](https://support.apple.com/guide/iphone/iph5ede58c3d/ios)

## Compatibility decisions

- Apple's iOS matrix includes HealthKit for the free Apple Developer account. SideStore re-signing must preserve the entitlement, and Health requires user authorization. Missing data stays unknown. [Apple capability table](https://developer.apple.com/help/account/reference/supported-capabilities-ios/)
- Live Activities use a WidgetKit extension and local ActivityKit updates. The saved workout remains authoritative; timer deadlines survive app suspension. Notification delivery and locked-screen GPS require permission. Background execution remains under iOS control. [Apple Live Activities](https://developer.apple.com/documentation/activitykit/displaying-live-data-with-live-activities)
- Apple Intelligence requires a supported system, settings, language and a ready model. The app checks availability at runtime and falls back locally. Qwen2.5-0.5B-Instruct GGUF is a candidate for an optional quantized fallback. Its download size does not establish operating memory, useful answer quality, speed, temperature or battery cost on the phone. No third-party weights are selected or bundled. A hardware evaluation should compare fixed questions, cold and warm latency, peak memory, Instruments energy measurements and thermal changes over repeated sessions. [Apple model availability](https://developer.apple.com/documentation/foundationmodels/adding-intelligent-app-features-with-generative-models) · [Official quantized model card](https://huggingface.co/Qwen/Qwen2.5-0.5B-Instruct-GGUF)
- Optional cloud routing uses OpenRouter’s free model route with a zero-price provider ceiling, a five-attempt daily cap, an explicit send action and local fallback. Cloud keys stay in Keychain. Availability depends on eligible free capacity and provider privacy settings. [Free router](https://openrouter.ai/docs/guides/routing/routers/free-router) · [Provider price filters](https://openrouter.ai/docs/guides/routing/provider-selection)
- The workflow runs only for a public repository on a standard macOS runner. It requires no Apple credentials or paid services. Rebuild by pushing a reviewed commit to main or manually running the workflow. Artifacts expire after five days. [GitHub Actions billing](https://docs.github.com/en/billing/concepts/product-billing/github-actions)

Physical installation, renewal, HealthKit authorization, GPS accuracy, Lock Screen behavior and AI performance need verification on the target iPhone. Record the iOS version, build revision and result privately. Keep the public repository free of journal exports, production screenshots and pairing files.
