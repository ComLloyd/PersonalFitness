# Today, Body and Activity

Today shows the current plan, upcoming sessions, real workout records, active time, nutrition logs and available recovery information. An energy check-in works on the first day. Health trends need at least five prior daily measurements of the same type within 28 days. The dashboard can show a local coach insight where the model and journal provide enough context.

## Record an activity

Open Activity → Log activity. Manual entries use a finish time, duration and optional distance, name and perceived effort. GPS entries start with a While Using the App permission request. By default, switching away ends recording. With the location background mode in the app build, enable **Continue when locked** before starting to allow recording through screen lock. Finish the recording and tap **Save activity**. A force-quit or device restart can interrupt an unsaved route. The system's location indicator is visible during eligible background recording. [Apple background location documentation](https://developer.apple.com/documentation/corelocation/cllocationmanager/allowsbackgroundlocationupdates)

Routes stay in the journal. The route plot draws the saved coordinates locally. Pace uses elapsed time, and kilometer split times use interpolation between adjacent fixes. Elevation gain uses fixes with acceptable vertical accuracy and a three-meter movement threshold. GPS drift and sparse fixes affect these estimates. Pace and elevation need relevant measurements. The route recorder can save duration when a position fix is unavailable.

## Read Apple Health or Watch measurements

In an entitled build, open Activity → Health & check-ins → **Read the last 28 days from Health**. Grant the individual categories you want to share. The app requests read access for workouts, steps, sleep, resting heart rate, HRV and sampled heart rate recorded by Health sources including Apple Watch. Refresh again to read newer measurements. Apple lists HealthKit in the Apple Developer column as well as the program membership columns. Entitlement provisioning through the chosen installation method must still succeed on the specific device. [Apple supported capabilities](https://developer.apple.com/help/account/reference/supported-capabilities-ios/)

The base build also supports an XML import and a same-day iPhone pedometer query. To use XML, open Health → profile → Export All Health Data. Save the ZIP in Files, uncompress it and select the extracted **export.xml** from the journal. This reads supported records over the exported history. GPS route files packaged separately in the archive are currently outside the XML import. [Apple Health export instructions](https://support.apple.com/guide/iphone/iph5ede58c3d/ios) [Apple pedometer documentation](https://developer.apple.com/documentation/coremotion/cmpedometer)

- Download the XML in Files first. Parsing and workout heart-rate matching happen on the device. A second streaming pass matches measured pulse samples to workout intervals.
- A workout’s source identifier or a close match of kind, start time and duration prevents repeated imports. Confirmed workouts with a matching movement and time window also take precedence. A locally recorded route retains its fixes and effort when merged with imported measurements. Separate sessions with nearly identical times can still require inspection in the day log.
- Daily readings prioritize manual values, direct HealthKit results, XML measurements and local pedometer results in that order for each metric. Reimporting a source replaces measurements for its matching days. HealthKit uses Apple's cumulative step query. XML lacks device priority, so the reader takes the largest single source's daily total. It can undercount days on which a person switched devices.
- Sleep calculations merge overlapping asleep intervals. Evening segments ending at or after 6 p.m. join the following sleep day. The model omits in-bed and awake categories. Shift work and unusual sleep schedules may assign sleep to a different day than expected.
- Set four personal boundaries under **Heart rate zone boundaries** to see workout pulse samples grouped into five zones. Samples are counted individually because sampling intervals can vary. Live Watch heart rate streaming and a dedicated Watch app are outside the implementation.

## Read the analytics

Body has selectable front and rear contours for 21 muscle groups. Each confirmed set is distributed according to the exercise's muscle contributions. The map offers estimated recovery, recent activity, weekly weighted set volume, active days, perceived effort and first-to-latest performance change. Enabling levels in Profile adds cumulative weighted-set levels. The accessible muscle list opens the same details as a tap on the drawing.

Recovery uses an exponential 32-hour fatigue decay. Readiness combines deviations from personal sleep, resting pulse and HRV baselines, an optional energy rating and recent rated training load when comparable history exists. These are illustrative coaching estimates. In particular, a high score cannot clear an injury or establish medical readiness.

The calendar offers weekly, monthly and annual history colored by duration, external load volume or mean rated effort. Select a day to inspect its saved sets, sessions, PRs and measurements. Scheduled recovery preserves an existing streak. Only an active day adds to its length. A missed day breaks the streak after that day ends.

Reports compare the selected period to the previous completed period and chart recorded exercise performance and endurance pace. A first observation establishes the baseline. A subsequent improvement creates a record. External-load sets with 1–10 repetitions can contribute an estimated 1RM. The annual report opens Fitness Wrapped when there is real activity in the selected year. Optional strength and endurance milestones use recorded sessions, movement variety, distance and personal records.

## Verification

Ten ActivityTests passed using Swift 6.4.3 on Windows in Swift 5 language mode. The tests cover absent and individualized readiness, rest-day streaks, source precedence, import idempotence, workout merging in either order, measured pulse attribution, sleep overlaps, weighted muscle shares, performance records, kilometer splits, user-defined heart-rate zones and the rolling activity window. Swift parsed the activity app sources with the HealthKit compilation condition enabled.

Apple permission prompts, background lock behavior, GPS and elevation accuracy, Watch-source sample delivery, XML performance on a multi-year device export, signing and visual accessibility need an iPhone check. The location framework controls update delivery, including interruptions due to process termination and changes in authorization.
