# Race Feedback Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Navigate from waypoint 1, make a reached waypoint impossible to miss, and make the screen readable in harsh sun.

**Architecture:** `mLeg` stays the index of the target waypoint but now starts at 0. `compute()` raises an alert (buzz plus a 4-second full-screen view) when the target changes. Two instance variables, `mFg` and `mBg`, plus a small set of theme colours replace the fixed colours, chosen by a new setting.

**Tech Stack:** Monkey C, Connect IQ SDK 9.3.1, Connect IQ simulator, Python 3 (demo port).

**Spec:** `docs/superpowers/specs/2026-12-22-race-feedback-design.md`

## Global Constraints

- All paths are relative to `AngularNav/`. Work on branch `race-feedback`, not `main`.
- Minimum API 3.1.0. Use `has` checks for `Attention` and `vibrate`.
- 32 watches have about 28 KB for code and data. No allocation in `compute()` except at an alert.
- Waypoints advance only while `timerState == TIMER_STATE_ON`. `SAFETY_M` (2 miles) still applies.
- A settings change with the same course text keeps `mLeg`, the start position and the finish flag.
- Build with `-O 3z`. Never commit `developer_key.*`. Do not upload to the store or push.
- Test courses go in a copy of the project in the scratchpad, never in the real `properties.xml`.
- Alert copy: "right", "left", "straight", "FINISH". No degrees, no tone.

## Review Focus

- The paddler presses Start on the start line, or already past waypoint 1: the field goes to 2 at once and does not stick on 1. (Task 1)
- The paddler pauses and resumes, or changes a setting mid-race: progress and the finish flag stay, and there is no second buzz. (Tasks 1 and 2)
- GPS drops out during an alert: the full-screen view still closes after 4 seconds. (Task 2)
- The paddler drifts in and out of the finish radius: only one finish alert. (Task 2)
- A course of 90 or more waypoints on a small watch: the nav row does not overlap. (Task 3)

---

### Task 1: Navigate from waypoint 1

**Files:**
- Modify: `source/AngularNavView.mc` (state, `loadSettings`, `onTimerReset`, `compute`)
- Modify: `demo/sim.py` (`Field`)
- Create: `test.jungle`, `test/NavTest.mc`

**Interfaces:**
- Produces: `mLeg` (Number, target index, starts at 0), `mStartX`, `mStartY` (Float or null), `resetProgress()` (sets `mLeg = 0`, `mMinDist = 1.0e9`, `mStartX = null`). In `NavTest.mc`: `FakeInfo` with the `Activity.Info` fields that `compute()` reads, and `at(view, east, north)`, which calls `compute()` with the timer on at that many metres from the first course point, track north, 3 m/s.

- [ ] **Step 1: Create the branch.** `git switch -c race-feedback`, then commit the spec and this plan.
- [ ] **Step 2: Create the test harness.** `test.jungle` repeats `monkey.jungle` and adds `test` to each `sourcePath`. Annotate all of `NavTest.mc` with `(:test)`. Tests make a view, call `mCourse.load()` with three points: (21.0, -157.0), 1000 m north of it, and 1000 m east of that, set `mArriveRadius = 40`, then call `resetProgress()`.
- [ ] **Step 3: Write the failing tests.**

| Test | Calls | Assert |
| --- | --- | --- |
| `startsBehind` | `at(v, 0, -500)` | `mLeg == 0`, `mDist` within 1 of 500 |
| `reachesFirst` | `at(0, -500)`, `at(0, -30)` | `mLeg == 1` |
| `startsPast` | `at(0, 200)` | `mLeg == 1` |
| `crossesWide` | `at(100, -200)`, `at(100, 5)` | `mLeg == 1` |
| `farAwayStays` | `at(0, 5000)` | `mLeg == 0` |
| `timerOff` | timer off, position (0, 200) | `mLeg == 0`, `mRhumbRel == 0` |
| `gaugeFromStart` | `at(0, -500)`, `at(100, -250)` | `mOffMetres` within 1 of 100 |
| `settingsKeepProgress` | reach leg 1, then `loadSettings()` twice with the same text | `mLeg` unchanged |
| `resetGoesBack` | reach leg 1, `onTimerReset()` | `mLeg == 0`, `mStartX == null` |

For `settingsKeepProgress`, set `mCourseHash` to the hash of the stored course property first.

- [ ] **Step 4: Run them and see them fail.**

```bash
SDK="$(cat ~/Library/Application\ Support/Garmin/ConnectIQ/current-sdk.cfg)"
"$SDK/bin/monkeyc" -t -d fenix7x -f test.jungle -o bin/test.prg -y developer_key.der -w
open "$SDK/bin/ConnectIQ.app"; "$SDK/bin/monkeydo" bin/test.prg fenix7x -t
```

Expected: compile error for `resetProgress`.

- [ ] **Step 5: Implement.** Use `resetProgress()` in both places that now set `mLeg = 1`. At the first fix with the timer on, store the position in `mStartX`, `mStartY`. In the loop, for `mLeg == 0`, advance when `d < mArriveRadius`, or when `d < SAFETY_M` and the cosine between the bearing to waypoint 0 and the bearing of leg 0 to 1 is below 0. No "rounded" rule applies there. After the loop, for `mLeg == 0`, take the rhumb from the start position, or use the bearing to the target when the start is null.
- [ ] **Step 6: Run the tests.** Expected: 9 pass.
- [ ] **Step 7: Port the same rules to `demo/sim.py`.** Run `python3 demo/sim.py`. Expected: the printed legs are 1 to 4 as before, because the demo starts on waypoint 1.
- [ ] **Step 8: Commit.** "Navigate to waypoint 1 first"

### Task 2: Waypoint and finish alert

**Files:**
- Modify: `source/AngularNavView.mc`
- Test: `test/NavTest.mc`

**Interfaces:**
- Consumes: `mLeg`, `mStartX`, `resetProgress()`, `at()`.
- Produces: `mAlert` (Number, seconds left, 0 = none), `mAlertTurn` (Float radians, positive = right, or null for the finish), `mDone` (Boolean), `raiseAlert(turn)`, `drawAlert(dc)`. `resetProgress()` also clears `mAlert` and `mDone`.

- [ ] **Step 1: Write the failing tests.**

| Test | Calls | Assert |
| --- | --- | --- |
| `alertOnReach` | `at(0, -500)`, `at(0, -30)`, `at(0, 500)`, `at(0, 970)` | `mAlert == 4`, `mLeg == 2`, `mAlertTurn > 1.0` |
| `alertCloses` | as above, then 4 updates with no location | `mAlert == 0` |
| `silentStartPast` | `at(0, 200)` | `mLeg == 1`, `mAlert == 0` |
| `finishOnce` | continue to `at(1000, 1000)`, 5 updates at (900, 1000), `at(1000, 1000)` | `mDone` true, `mAlertTurn == null`, `mAlert == 0` |
| `resetClearsAlert` | reach a waypoint, `onTimerReset()` | `mAlert == 0`, `mDone == false` |

- [ ] **Step 2: Run them and see them fail** (command from Task 1).
- [ ] **Step 3: Implement in `compute()`.** Decrement `mAlert` at the top, before any early return. Raise one alert after `mTargetRel` is known if `mLeg` changed, with `mTargetRel` as the turn. Do not raise it when the change is a pass of waypoint 1 outside `mArriveRadius` on the fix that sets `mStartX`. At `mLeg == last` and not `mDone`, the finish counts when `d < mArriveRadius`, or when `d < SAFETY_M` and the paddler is past the line square to the last leg. It sets `mDone` and calls `raiseAlert(null)`.
- [ ] **Step 4: Implement `raiseAlert`.** Set `mAlert = 4`. Vibrate once with `new Attention.VibeProfile(100, 1500)` behind `has` checks.
- [ ] **Step 5: Implement `drawAlert`.** `onUpdate` calls it and returns while `mAlert > 0`. Fill the screen with 0xFFAA00 and draw in black (white fill on black-and-white watches). Draw the number as "3/12" in the largest font that fits, through `fitFont`. Number fonts may have no "/": use `FONT_LARGE` and smaller for this text. Below it, draw the side word and a large triangle that points to that side. Under 10 degrees, draw "straight" and a triangle that points up. For the finish, draw only "FINISH".
- [ ] **Step 6: Run all tests.** Expected: 14 pass.
- [ ] **Step 7: Commit.** "Buzz and show a full-screen view at each waypoint and the finish"

### Task 3: Nav row

**Files:**
- Modify: `source/AngularNavView.mc` (`drawNavRow`; delete `smallArrow` and `mNextRel`)
- Modify: `demo/sim.py`, `demo/render.py` (delete `next_rel` and its arrow)

**Interfaces:**
- Consumes: `mLeg`, `mCourse.mX.size()`.
- Produces: the nav row as angle, badge, distance, unit.

- [ ] **Step 1: Remove the arrow** and its space from the distance group.
- [ ] **Step 2: Build the badge text** as `(mLeg + 1) + "/" + mCourse.mX.size()`.
- [ ] **Step 3: Choose the layout.** Take the first that fits between the row's edges with the existing gaps: full badge and `FONT_SMALL` distance, full badge and `FONT_TINY` distance, number-only badge and `FONT_TINY` distance. Measure with the widest texts ("180°", total/total, and "5250 ft" for statute or "99.9 km" otherwise), so the layout does not change while paddling.
- [ ] **Step 4: Check captures** in a scratchpad copy with a 12-point and a 98-point course on fenix7x, fr55, instinct2 and venu3. Expected: no overlap, no text cut by the edge, digits centred in the badge within 1 px.
- [ ] **Step 5: Run all tests and `python3 demo/sim.py`.** Expected: 14 pass, no Python error.
- [ ] **Step 6: Commit.** "Show progress on the badge and remove the small arrow"

### Task 4: Sunlight look and Background setting

**Files:**
- Modify: `source/AngularNavView.mc`, `source-color/Mono.mc`, `source-mono/Mono.mc`
- Modify: `resources/settings/properties.xml`, `resources/settings/settings.xml`, `resources/strings/strings.xml`

**Interfaces:**
- Produces: property `background` (0 = white, default; 1 = black), title "Background", entries "White (best in sun)" and "Black". View variables `mFg`, `mBg`, `mTrackC`, `mTargetC`, `mTargetFill`, `mRhumbC`, `mRhumbFill`, `mArrowC`, `mTickMinor`, set by `loadSettings()`.

| Colour | White | Black |
| --- | --- | --- |
| `mFg` / `mBg` | 0x000000 / 0xFFFFFF | 0xFFFFFF / 0x000000 |
| `mTrackC` | 0x0055AA | 0x55AAFF |
| `mTargetC` | 0xFF5500 | 0xFFAA00 |
| `mTargetFill` | 0xFFAA55 | 0xAA5500 |
| `mRhumbC` | 0x555555 | 0xAAAAAA |
| `mRhumbFill` | 0xAAAAAA | 0x555555 |
| `mArrowC` | 0xAA0000 | 0xFF5555 |
| `mTickMinor` (major uses `mFg`) | 0x555555 | 0xAAAAAA |

- [ ] **Step 1: Add the setting** and read it with `num("background", 0)`. Any value other than 1 is white.
- [ ] **Step 2: Replace the fixed colours.** Line and icon outlines use `mBg`. `ink()` returns `mFg` on black-and-white watches for every colour but `mBg`. `fillGap` compares with `mTargetFill`, and `source-mono` draws with `mFg`.
- [ ] **Step 3: Set the text colours.** Approach angle: `mFg` on white, `mTargetC` on black. Distance and unit: `mFg`. Badge: `mTargetC` box with black digits (on black-and-white watches, `mFg` box with `mBg` digits). Under 500 m: on white, and on all black-and-white watches, use the same box treatment behind the distance; on black, use `mTargetC` text.
- [ ] **Step 4: Thicken.** Tick pen 3 * k (was 2 * k). `lineHalf = (rad * 0.025).toNumber() + 1` (was 0.019).
- [ ] **Step 5: Check captures** of both backgrounds on fenix7x, fr55, venu3 and instinct2: normal, under 500 m, alert, finish, "NO GPS". Expected: every line, fill and number is distinct, and no white text is on white.
- [ ] **Step 6: Run all tests.** Expected: 14 pass.
- [ ] **Step 7: Commit.** "Add a white background for sunlight, with a setting"

### Task 5: Full check and documents

**Files:**
- Modify: `CLAUDE.md`, `README.md`, `docs/store/listing.md`, `docs/store/screenshot-*.png`

- [ ] **Step 1: Measure memory.** In a scratchpad copy, print `System.getSystemStats().usedMemory` and `totalMemory` from `compute()`. Use a 98-point course on fenix6 and a 60-point course on instinct2, through an alert. Expected: at least 2 KB free at the peak, no crash. If not, stop and report.
- [ ] **Step 2: Play a full paddle** on fenix7x from a FIT file that starts 500 m behind waypoint 1, turns right, and finishes. Expected: badge 1, then each alert once, then "FINISH" once.
- [ ] **Step 3: Build every watch** with `monkeyc -e -r -O 3z` to a scratchpad `.iq`. Expected: no errors.
- [ ] **Step 4: Update the documents.** Record the 2026-12-22 owner decisions in `CLAUDE.md` and replace the statements they supersede (first target 2, small arrow, colours, distance tone). Add the test command. Update the README screen and settings tables and the store listing. Replace the three store screenshots with white captures.
- [ ] **Step 5: Search for old text.** `grep -rn -i "small arrow\|first target is 2" README.md CLAUDE.md docs/store`. Expected: no result.
- [ ] **Step 6: Commit.** "Document the race feedback changes"
