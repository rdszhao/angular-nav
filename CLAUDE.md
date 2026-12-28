# Angular Nav - handover notes

A Connect IQ **data field** for paddlers racing preset ocean courses, made for the owner (an
outrigger canoe paddler on a fenix 7X) and shared with their paddling group through a **public
Connect IQ Store listing**. It is used as a single full-screen field in the Kayak (or any GPS)
activity. A companion **coursemaker** web page builds courses on the phone.

`README.md` is the public guide (intuition, use, development). This file is the spec and the state
of play for whoever works on the project next.

## Working with the owner

- The owner manages everything **from the phone, never a computer**: courses come from the coursemaker
  and are pasted into the field's Course setting in the **Connect IQ** phone app.
- Ask before changing what the screen shows or how navigation behaves. Fixing bugs, crashes,
  memory and layout fit is expected. The owner decisions below are dated; treat them as binding.
- The owner prefers to see a change checked (simulator capture, test run) before hearing it is done.

## State of play (2026-12-23)

- **Store:** version 2.0.0 is public (owner's upload, 2026-12-23): https://apps.garmin.com/apps/ab4e2382-f154-4e1d-a4fb-cd50e5bef7f1
  as "Angular Ocean Navigation". Package: `bin/AngularNav.iq` (all 126 watches, `./release.sh`). App ID `3b8836575c8c4857bf3dc67f4d44f93a`. The
  owner's private beta used the old ID `8324dfdb19364a8dbf0b916eeeba8cf0`. Listing text and
  pictures: `docs/store/` (`demo/store.py` makes the pictures and the wide video). Sign every update with the same `developer_key.der` (git-ignored;
  never commit or publish it).
- **Code:** public at https://github.com/rdszhao/angular-nav.
- **Coursemaker:** live at https://rdszhao.github.io/angular-nav-coursemaker/ (repo
  https://github.com/rdszhao/angular-nav-coursemaker, MIT). The `course-maker/` folder here is that repo's own
  git checkout (ignored by the parent repo); pushing its `main` publishes the page. See "Coursemaker"
  below. Renamed 2026-12-24 (owner): the small repo https://github.com/rdszhao/angnav-courses only forwards the old
  address, which old share links use. Keep it.
- **Demo video:** `demo/out/angular-nav-demo.mp4` (git-ignored), 60.0 s, 1080x1920 for Instagram, made again
  on 2026-12-23 with the open centre screen (the first one is `angular-nav-demo-2026-12-11.mp4`).
- **Published 2026-12-24:** `main`, the tag `v2.0.0`, and the coursemaker's matching limit of 64.

## The screen (spec)

Straight up is the paddler's **track over the water**; every angle is 1:1 with the real world.

The owner chose this "open centre" look on 2026-12-23 (`docs/superpowers/specs/2026-12-23-open-centre-design.md`);
it replaced lines and fills from the centre. All decisions in this list are from that day unless dated.

- **Blue GPS pointer** straight up at the edge (24 wide, 54 long at 280 px, sharp V notch, no outline,
  only a thin gap in the background colour): the track.
- **One band** at the edge, 26 wide, shared by two gauges. Each part takes the colour of the mark farther
  from the track, so the nearer one is cut off the farther one:
  - **Orange**: the approach angle, from the pointer to a round end with a ring at the bearing to
    the next waypoint.
  - **Violet**, ending in a dark violet bar: a **position gauge**, not a direction (owner, 2026-12-11):
    the distance off the rhumb (previous waypoint to next), on the side the rhumb lies, at 10 degrees
    per 100 m, at most 60 (`RHUMB_DEG_PER_100M`, `RHUMB_MAX_DEG`). It does not move when you turn and
    closes to zero at the waypoint.
- **Scale**: ticks every 10 degrees all round, longer and stronger every 30. They show through the band in
  the background colour.
- Nothing is drawn in the middle but numbers. No degrees anywhere.
- **First line**: the distance in the middle, close under the pointer, in dark violet (the shade of the
  bar; the lighter violet of the band on black, where the dark one cannot be read). It has the size of the two
  small fields. The number of the waypoint **behind** is on its left in grey and the **next** one on its right
  in the orange of the band, both a little smaller (`wpFont`). Left is empty before waypoint 1, right is empty after the finish.
- **Distance text**: always km, mi or NM, never metres or feet. Hundredths under 1, tenths from there.
- **Data fields**: 0 to 3 numbers in the text colour, no labels. Three = the first one clearly the largest, two
  side by side below it; two = one above the other; one = large. Values are setting ids 1 to 11 (list in
  `properties.xml`). Lap speed (11, added 2026-12-15) is distance over timer time since the last
  lap press (since Start before the first lap), so pauses do not count.
- **Sizes** (owner: fill as much of the screen as possible, never overlap, never touch the gauge, on every
  watch): `arrange` makes the rows larger one font at a time until none can grow; `place` checks every corner
  against the circle inside the band. `wide` turns each value into the widest text of its kind, so sizes only
  change when the kind changes (9:59 to 10:00). Fonts are scalable ones where the watch has them, else the
  nine standard fonts. `capHeight` estimates the digit height from the font's ascent and descent; it was
  measured on all 57 screen types (size, shape and fonts) the 126 watches come in.
- **Waypoint reached** (owner, 2026-12-22): one long buzz (no tone) and `drawAlert` for 4 seconds
  (`ALERT_S`): solid orange with the next number, a triangle and "right", "left" or "straight" (under
  10 degrees). No degrees. At the finish the same buzz and "FINISH", once per activity (`mDone`):
  within `arriveRadius`, or passed within 200 m (`FINISH_M`), so going wide does not use it up.
- **Background** (setting, owner, 2026-12-22): 0 = white, the default, for harsh sun; 1 = black.
  `setTheme` sets all the colours. Outlines are drawn in the background colour.
- **Units** (setting): 0 = same as the watch (its distance setting: metric or statute, default),
  3 = metric, 1 = statute, 2 = nautical. The unit beside the distance follows it.
- Nothing treats being off the rhumb as an error: the owner takes angles on purpose downwind.
- `docs/design-reference.png` and `docs/design-states.png` are the original approved mockups. They
  are **out of date**: they show the first design, with lines from the centre.

**Black-and-white watches** (Instinct models, Descent G1; owner asked to include them): all colours
draw in the text colour (white on black, or black on white); approach band solid, gauge band striped;
distance under 500 m shown inverted; the waypoint view inverts the screen. On watches with a subscreen (the Instinct's small round
window, which holds a separate data field) the dial moves into the lower left corner, as large as the window
allows (`getSubscreen()` in `onLayout`). There, two long times side by side do not fit, so each field gets its own row (`mStack`). This is
a compile-time choice: `MONO` and the drawing differences live in `source-color/Mono.mc` and
`source-mono/Mono.mc`, picked per device in `monkey.jungle`.

All sizes scale with the screen (`k = rad / 140`, 1 on the 280 px fenix 7X); rectangular screens get
the dial as a circle inside the rectangle.

## Navigation rules

- **Every course point is a waypoint** (owner, 2026-12-11: they set their own ideal line), except a
  point under 10 m from the previous one (the last point is re-added if over 1 m away). Over **64** kept
  points (`MOST`; owner, 2026-12-23; it was 99) every other one is dropped and the spacing doubles, on every
  watch. When 64 are kept, the finish takes the place of the last one.
- **No GPX** (owner, 2026-12-26: no need any more; in the source, not yet in a store release). The course is only
  the plain list. Text with a `<` in it gives no course ("NO COURSE"), because some GPX numbers could pass as points.
- Waypoints **only advance while the timer runs** (`timerState == TIMER_STATE_ON`; owner: opening
  the activity on the drive to the start must not skip anything). Each activity starts at
  waypoint 1 (`mLeg` 0; owner, 2026-12-22: they often start behind the course). Until it is reached,
  the rhumb runs from where Start was pressed (`mStartX`). Waypoint 1 has no leg before it, so it is
  passed when you are on the course side of the line square to the first leg. Starting out past it
  moves on to 2 with no buzz. A settings change re-reads the course only if its text changed, so progress survives.
- A waypoint is reached within `arriveRadius` (40 m), **passed** when you cross the line square to
  the leg at it, or **rounded** when you are on the next leg's side of the line halving the angle
  and 30 m back out from your closest approach (sharp turns cut wide). Passing and rounding only
  count within the **2-mile safety line** (`SAFETY_M`, owner, 2026-12-11).
- Track: `info.track` above 0.7 m/s, else `currentHeading`, smoothed (EMA 0.5). A track of exactly 0
  is treated as missing (the simulator's FIT playback reports 0). Every `Activity.Info` field is read
  behind a `has` check: the Forerunner 55 has no `track` and crashed without one.
- `course-maker/js/geo.js` is a port of these rules so the page shows exactly what the watch will
  use. **Change both together.**

## Devices and memory

- 126 watches with API 3.1+ and data-field support (fenix 5 and later, epix, Enduro, quatix,
  tactix, MARQ, Descent, Forerunner, Instinct, Venu, vivoactive, D2, Legacy). Old models (fenix 3,
  FR 230/235/630/735/920, first vivoactive, D2 Bravo), golf watches and Edge units are left out.
  To regenerate the list, filter each `compiler.json` in
  `~/Library/Application Support/Garmin/ConnectIQ/Devices/` (watch families, API >= 3.1, a
  `datafield` app type); black-and-white = `bitsPerPixel` 1.
- 32 of them give a data field only ~28 KB for code and data. Hence: build with `-O 3z`; waypoints
  are two flat Float arrays in metres east/north of the first point (`Course.mc`); the course text
  is scanned in 256-character windows (no whole-text copies, no per-character objects); no
  allocation in `compute()`. Measured: fenix 6 with a 150-point course 21.8/28.4 KB; Instinct 2 with
  60 points 22.0/28.4 KB; fenix 7X with a 14,000-character course 24.3/252 KB.
- Re-measured 2026-12-23, peak with 64 waypoints, a wide fill, and the course read again while the field is
  open (a new course from the phone): fenix 6 27,048 of 29,120 bytes; Forerunner 55 26,696; Instinct 2
  27,208. Wide fills are drawn in slices (`wedge`) because one polygon took over 2 KB. The longest plain list
  that loads is 150 points on a fenix 6 (not 160) and 125 on an Instinct 2 (not 150). Read again while open,
  100 points run out of memory on an Instinct 2. Each 100 bytes of code count: compare the
  memory line of the simulator before and after a change. Without GPX (2026-12-26) the field takes 912 bytes less on
  these watches: with 64 waypoints 25,968 on a fenix 6, 25,616 on a Forerunner 55, 26,104 on an Instinct 2 (in use, not peak).
- A course must still fit in memory as text: a 16,000-character course will not load on a 28 KB
  watch. The page notes above 64 waypoints.
- Thick lines (`setPenWidth`) end in a different shape on each watch family. Anything whose end shows
  (the bar of the gauge, `mark`) is a polygon.

## Code map

- `source/AngularNavApp.mc` - entry point; `onSettingsChanged` reloads the view's settings.
- `source/AngularNavView.mc` - `compute()` (navigation, once a second), `onLayout()` (dial size and
  subscreen, fonts), `arrange()`/`place()` (sizes and places of the numbers), `onUpdate()` (drawing), formatting. Colours and tuning constants
  at the top.
- `source/Course.mc` - reads a `lat,lon;lat,lon` list, keeps the waypoints, and gives flat-plane
  bearing and distance.
- `source-color/Mono.mc`, `source-mono/Mono.mc` - `MONO` and `gaugeFill()` per screen type.
- `resources/settings/` - default properties and the phone settings screen.
- `course-maker/` - the phone page; see "Coursemaker" below.
- `demo/` - the Instagram video: `course.py` (a Kailua loop), `sim.py` (simulated paddle plus a
  Python port of `compute()`), `render.py` (watch + map frames piped to ffmpeg), `tiles.py`
  (fetches OSM tiles into `demo/tiles/`). Fonts are downloaded into `demo/fonts/` (see README).
  `render.py` ports `onUpdate()`, `arrange()` and `drawAlert()`: change it with them.
  Run `uv run --with pillow --with numpy python3 render.py` (`--stills` for check frames). Keep
  "Map © OpenStreetMap contributors" in the video.
- `docs/store/` - store listing text, icon and screenshots. `docs/superpowers/` - design and plan
  for the coursemaker.

## Coursemaker

A static page (Leaflet 1.9.4 from cdnjs; OSM + OpenSeaMap tiles; no server). Owner decisions,
2026-12-12, all binding:

- **Opens empty:** no example course. The map opens over O'ahu and the empty state says "Tap
  anywhere on the map to begin a course!". The first tap is waypoint 1.
- **Waypoints numbered 1 to N:** no start/finish markers or wording; legs read "1 → 2". Points the
  watch skips (under 10 m from the previous one) are grey unnumbered dots.
- **Nothing is saved** (no localStorage, cookies or server). A course lasts while the page is open.
- **Reset** is a visible button in the tool row (Undo, Reverse, Add my position, Share link, Reset).
  On a course with points it needs a second tap ("Tap again to reset", red, disarms after 4 s or on
  any other action); an empty course resets in one tap. There is no "New course".
- **Place search** uses Nominatim and runs **only on Enter** or the keyboard's search key: its usage
  policy forbids searching as you type. At most one request a second; "Search © OpenStreetMap".
- **Share link** packs the 5-decimal points (URL-safe Google polyline) into the hash
  `#p=<points>`; opening it loads the course; editing drops the hash. Stores nothing.
- **Dragging a waypoint** moves the leg line with it live (`drag` handler, redrawn at most once per
  animation frame, through the same points as the finished line, so a grey skipped point does not
  bend it); the legs, distances and bearings update when the drag ends.
- Also: Locate me (centres the map, adds nothing), tap a leg to insert a waypoint, Reverse, units
  km / NM / mi (session only), Copy for watch with fallbacks, a note above 64 waypoints
  (the watch thins those), light and dark themes, side panel on wide screens.

Owner decisions, 2026-12-17, binding:

- **No course names** (owner: "extraneous"). The header shows the fixed title "Angular Nav
  Coursemaker" (renamed by the owner, 2026-12-24). Older links with `n=<name>` still open; the name is ignored.
- **Paste coordinates** opens a course from text a friend sent: the Copy for watch text, or a share
  link (`courseFromText` in `js/share.js`). It is in the Course menu and on the empty
  state. Points split by `;` or new lines; a line that is not one point is skipped and counted.
- **Fold the panel**: the bar at the top of the panel ("Hide panel" / "Show panel") folds it to one
  bar with the course length and legs, so the map gets the screen. Session only. On wide screens
  the folded bar floats over the map's lower left corner. Toasts still show above the bar.

Owner decisions, 2026-12-23, binding (`docs/superpowers/specs/2026-12-23-wind-layer-design.md`):

- **Wind forecast** ("Show wind" on the map), mainly for placing waypoints. **Nothing is requested until
  the switch is on.** The user chooses the model, the day (each shows its wind) and the hour. The USA and Hawaii come
  first, worldwide at the finest detail available.
- Sources: Open-Meteo plus, in Hawaii, PacIOOS ERDDAP, both straight from the browser. "Auto" takes the finest model that
  holds every waypoint and the middle of the map: in the mainland USA HRRR for 18 hours, NBM to 48, then ECMWF (owner,
  2026-12-23: accuracy over fine detail from day 2; models scored against buoys in `docs/superpowers/specs/2026-12-23-wind-california-design.md`). Open-Meteo's free tier is non-commercial, 600 positions a minute.
- Wind never goes into the watch text or the share link.

Owner decisions, 2026-12-26, binding:

- **Wind colours**: green from 10 kn, yellow from 20, red from 30. Under 10 kn is grey-blue (Claude's choice; the
  owner did not name one). `band` in `js/wind.js`, `COLOURS` in `js/windflow.js` and `.w0` to `.w3` in `index.html` go together.
- **Small waypoint numbers**: 19 px discs in a 30 px box, so a finger can still hit them. "Hide waypoint numbers" in the
  Course menu makes them plain dots (class `plain` on `#map`; session only).
- **No GPX in the coursemaker** (owner: no need any more). Pasted GPX text is refused. The same goes for the watch field.

Code: `js/wind.js` (models, requests), `js/windlayer.js` (wind controls, arrows, leg wind), `js/windflow.js` (moving lines, from the loaded forecast only; the owner chose them over the paid Windy API, 2026-12-24), `js/geo.js` (the watch's waypoint rules; change together with `Course.mc`), `js/format.js`
(watch text, pasted coordinates, `watchProblem`), `js/share.js` (share links, pasted
courses), `js/search.js` (place search), `js/edit.js` (insert, reverse), `js/units.js`, `js/app.js`
(UI). Tests: `npm test` (150 unit tests, including page tests on a fake DOM in `test/support/`) and
`test/ui.playwright.js` (87 browser checks; run with the Playwright MCP `browser_run_code_unsafe` tool against
`python3 -m http.server 8765` in that folder; it stubs Nominatim and the forecasts). Last full browser run
(2026-12-26): all pass at 360x740, 390x844 and 1280x800; dark mode checked by eye.

## Build and simulator

The SDK is in `~/Library/Application Support/Garmin/ConnectIQ/Sdks/`; `current-sdk.cfg` one level up
names the active one (9.3.1 at the time of writing).

    SDK="$(cat ~/Library/Application\ Support/Garmin/ConnectIQ/current-sdk.cfg)"
    "$SDK/bin/monkeyc" -d fenix7x -f monkey.jungle -o bin/AngularNav.prg -y developer_key.der -w -O 3z
    ./release.sh    # the store package bin/AngularNav.iq (see "Store releases")
    open "$SDK/bin/ConnectIQ.app"; "$SDK/bin/monkeydo" bin/AngularNav.prg fenix7x

Unit tests of the navigation and the sizes of the numbers (31; `test/NavTest.mc`, built only by `test.jungle`), with the simulator open:

    "$SDK/bin/monkeyc" -t -d fenix7x -f test.jungle -o bin/test.prg -y developer_key.der -w
    "$SDK/bin/monkeydo" bin/test.prg fenix7x -t

After a change to the layout, run them on one watch of each screen type (size, shape and fonts; 57 of them).
Last full run 2026-12-23: all pass (2026-12-26, no layout change: fenix 7X, fenix 6, Forerunner 55, Instinct 2). The simulator's hands cover the middle field on the two Crossovers.

Simulator tips: put a test course into `resources/settings/properties.xml` in a **copy** of the
project, not the real one. File > Reset All App Data clears stored settings (they otherwise survive
rebuilds), and the first load after a new build can show the old settings. Simulation > Activity
Data > "FIT/GPX Playable File" plays a track; press Start there so the timer runs (waypoints only
advance with the timer on). Make test FIT files with the FIT SDK's `FitCSVTool.jar`. File > Save
Screen Capture saves the display at native size. `monkeydo`'s output shows crash stacks. If a run gives no output,
the simulator is stuck (often after `monkeydo` was stopped): quit it and open it again.

## Store releases

Garmin has no upload API, so each new version goes through the developer website. The owner chose
(2026-12-15) that Claude does the upload through Claude in Chrome when asked: no signing key or
Garmin login in GitHub, and no unattended upload script.

When the owner asks to upload a new version:

1. Commit everything, then run `./release.sh`. It refuses when there are uncommitted changes or
   `developer_key.der` is missing, and builds the signed `bin/AngularNav.iq` for all watches.
2. Take the next version number from the table below (the store asks for it, as free text;
   `manifest.xml` has none). Draft short release notes from `git log` since the last `v*` tag.
3. In Chrome (the owner is logged in to Garmin): open https://apps.garmin.com/developer/dashboard,
   select Angular Nav, start the upload of a new version, attach `bin/AngularNav.iq` with
   `file_upload` (never click the file input), and fill in the version and notes.
4. Before the final submit, show the owner the version, the notes and the commit, and wait for a
   yes. The submit publishes the update.
5. After the submit: `git tag v<version>`, push the tag, and add a row to the table.

If the extension is not connected or Garmin shows a login page, stop and ask the owner to connect
or log in. Never type the Garmin password. Not yet checked against the real page (the extension was
not connected on 2026-12-15): the button names on the dashboard, and whether `file_upload` accepts a
file from `bin/` (if not, ask the owner how to share it with the session). Update these steps after
the first run.

| Version | Date | Commit | Notes |
| --- | --- | --- | --- |
| before 2.0.0 | 2026-12-11 on | | The owner's uploads by hand; first approval 2026-12-14. Numbers and commits not recorded. |
| 2.0.0 | 2026-12-23 | `400549f` | The owner's upload by hand. Open centre screen, race feedback changes, 64 waypoints. File sizes of all 211 builds match this commit. |

## Open items

- **On a real watch:** how strong the buzz feels while paddling, and the open centre screen in full sun, on
  white and on black. The simulator can show neither.
- **Not re-checked after the memory refactor:** Venu Sq 2 and epix Pro 51 mm (both worked before
  it), and Forerunner 55 (no longer crashes, but its simulator playback did not start, so it showed
  "NO GPS"; check that the field gets a position).
- **On a real watch:** that `info.track` is GPS course over ground; the Instinct dial size and
  subscreen; that `toDouble()` reads numbers followed by other characters.
- The public listing is approved. The owner should remove the beta
  from their watch and paste their course into the public app's settings.

## Ideas the owner has not asked for

Do not build these unprompted; mention them if relevant.

- A setting to use compass heading instead of track as "up".
- A setting for the violet gauge scale (now 10 degrees per 100 m).
