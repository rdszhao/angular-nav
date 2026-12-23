# Race feedback: design

Approved by the owner on 2026-12-22.

## Why

The owner and their paddling group used the field on the water. They often start behind the course,
but the field went directly to waypoint 2. They did not notice when a waypoint was reached. The
small arrow beside the distance was not clear. The screen was hard to read in harsh sun.

## Goals (owner decisions)

1. **Start at waypoint 1.** Until waypoint 1 is reached or passed, the badge reads 1 and the dial
   and distance point at it. The grey gauge measures from where the paddler pressed Start.
2. **Waypoint reached.** One long buzz, no tone, at the moment the waypoint is reached (not at
   100 m). For about 4 seconds the full screen shows the new number and the side of the turn
   ("right" or "left" with an arrow). No degrees.
3. **Finish.** The same buzz, and "FINISH" for about 4 seconds. It occurs once per activity.
4. **No small arrow** on the nav row.
5. **Badge shows progress**, such as "3/12".
6. **Sunlight.** A "Background" setting: white (default) or black. Both get thicker lines, stronger
   ticks and no thin grey text. White uses black numbers and darker blue and orange.

## Non-goals

A finish screen with total time, an alert setting, a 100 m warning, a tone, and new data fields.

## Constraints

- Waypoints advance only while the timer runs. The 2-mile safety line still applies.
- A settings change must not lose progress along the course.
- 32 watches have about 28 KB for code and data. No allocation in `compute()`.
- Not every watch can vibrate: use `has` checks.
- Black-and-white watches get both backgrounds. They have no colour to separate the lines, so the
  patterns stay.
- The course maker already numbers from 1. Its rules for which points count do not change.

## Approaches

- White only: brightest on reflective screens, but no way back for dawn or personal taste.
- Bolder black only: a small change with a smaller gain in sun.
- **Both, with a setting (chosen):** the owner can compare them on the water. It costs some memory.

## Calls made by the builder

- Waypoint 1 has no leg before it. It is reached within `arriveRadius`, or passed when the paddler
  is on the course side of the line square to the first leg at it, within the safety line. A start
  past waypoint 1 therefore goes directly to 2.
- The Start position is recorded at the first fix with the timer running. Before that there is no
  rhumb, so the gauge is zero.
- If several waypoints pass in one update, there is one buzz and the screen shows the last number.
- A start past waypoint 1 changes the target without an alert only if it occurs on the first fix
  after Start, because nothing was reached on the water.
- The finish counts within `arriveRadius`, or when passed within 200 m (changed in review from the
  2-mile safety line: a wide pass showed FINISH early and left the real finish silent). The field then
  keeps pointing at the finish, as it does today.
- A turn under 10 degrees shows "straight" in place of a side.
- Where "12/34" does not fit on the nav row, the badge shows only "12".
- The distance text gets larger where the row has space.

## Checks

Simulator captures of both backgrounds on fenix 7X, one small colour watch, one AMOLED watch and
one Instinct. A simulated paddle that starts behind waypoint 1, turns, and finishes. Memory on a
28 KB watch. The buzz and the look in real sun need a real watch.

## Documents to update

`CLAUDE.md`, `README.md`, `docs/store/listing.md`, the store screenshots, and the Python port of
`compute()` in `demo/sim.py`.
