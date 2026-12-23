# Angular Nav - handover notes

A Connect IQ **data field** for paddlers racing preset ocean courses, made for the owner (an
outrigger canoe paddler on a fenix 7X) and shared with their paddling group through a **public
Connect IQ Store listing**. It is used as a single full-screen field in the Kayak (or any GPS)
activity. A companion **course maker** web page builds courses on the phone.

`README.md` is the public guide (intuition, use, development). This file is the spec and the state
of play for whoever works on the project next.

## Working with the owner

- The owner manages everything **from the phone, never a computer**: courses come from the course
  maker and are pasted into the field's Course setting in the **Connect IQ** phone app.
- Ask before changing what the screen shows or how navigation behaves. Fixing bugs, crashes,
  memory and layout fit is expected. The owner decisions below are dated; treat them as binding.
- The owner prefers to see a change checked (simulator capture, test run) before hearing it is done.

## State of play (2026-12-12)

- **Store:** a public release is ready to upload: `bin/AngularNav.iq` (all 126 watches, built with
  `-O 3z`; `bin/` is git-ignored, rebuild it). App ID `3b8836575c8c4857bf3dc67f4d44f93a`. The
  owner's private beta used the old ID `8324dfdb19364a8dbf0b916eeeba8cf0`. Listing text, icon and
  screenshots: `docs/store/`. Sign every update with the same `developer_key.der` (git-ignored;
  never commit or publish it).
- **Code:** public at https://github.com/rdszhao/angular-nav.
- **Course maker:** live at https://rdszhao.github.io/angnav-courses/ (repo
  https://github.com/rdszhao/angnav-courses, MIT). The `course-maker/` folder here is that repo's own
  git checkout (ignored by the parent repo); pushing its `main` publishes the page. See "Course
  maker" below.
- **Demo video:** `demo/out/angular-nav-demo.mp4` (git-ignored), 60.0 s, 1080x1920 for Instagram.

## The screen (spec)

Straight up is the paddler's **track over the water**; every angle is 1:1 with the real world.

- **Blue line** straight up to the edge: the track. Blue triangle icon at the top edge.
- **Orange line**: bearing to the next waypoint, relative to track, with an orange bullseye icon at
  the edge (drawn above the blue icon when they overlap). **Orange fill**: the approach angle.
- **Grey line**: a **position gauge**, not a direction (owner, 2026-12-11): your distance off the
  rhumb (previous waypoint to next), drawn from straight up on the side the rhumb lies, at
  10 degrees per 100 m, at most 60 (`RHUMB_DEG_PER_100M`, `RHUMB_MAX_DEG`). It does not move when
  you turn and closes to zero at the waypoint. Grey bar icon at the edge. **Grey fill**: the gauge.
- **Fills** (owner, 2026-12-11): each gap between neighbouring lines takes the colour of the line
  farther from the track (blue, grey, orange reads: blue line, grey fill, grey line, orange fill,
  orange line). Fills stop at the inside of the scale; the lines run out to their icons.
- **Scale**: grey ticks every 10 degrees across the top half, longer and stronger every 30,
  including 90 left and right. No band behind them (owner removed it, 2026-12-11).
- **Red arrow** with a notch at the centre; lines and arrow have outlines in the background colour.
- **Nav row** (owner, 2026-12-22): approach angle (`FONT_SMALL`; orange on black, black on white),
  the **waypoint number** centred on the screen as plain orange text ("3/12": the waypoint being
  approached and the number of waypoints, numbered as the course maker does, the first is 1), then the
  distance with a tiny unit (`FONT_XTINY`: m, km, ft, mi, NM), orange under 500 m. No box behind the
  number (owner: hard to read) and no small arrow (owner: not evident). The angle is anchored to the
  screen's left edge at that row and the distance to the right edge, so neither shifts as the other
  changes. `navFits` picks `FONT_SMALL` or `FONT_TINY` for the number and the distance, and drops
  "/12" on a small screen, measured with the widest texts so the layout never changes on the water.
- **Waypoint reached** (owner, 2026-12-22): one long buzz (no tone) and `drawAlert` for 4 seconds
  (`ALERT_S`): solid orange with the next number, a triangle and "right", "left" or "straight" (under
  10 degrees). No degrees. At the finish the same buzz and "FINISH", once per activity (`mDone`):
  within `arriveRadius`, or passed within 200 m (`FINISH_M`), so going wide does not use it up.
- **Background** (setting, owner, 2026-12-22): 0 = white, the default, for harsh sun; 1 = black.
  `setTheme` sets all the colours. Outlines are drawn in the background colour.
- **Units** (setting): 0 = same as the watch (its distance setting: metric or statute, default),
  3 = metric, 1 = statute, 2 = nautical. The unit beside the distance follows it.
- **Data fields**: 0 to 3 numbers in the text colour, no labels (3 = two side by side and one below; 2 = side by
  side, larger; 1 = large). `fitFont` steps fonts down when a value would touch its neighbour or
  the round edge (e.g. lap time over an hour). Values are setting ids 1 to 11 (list in
  `properties.xml`). Lap speed (11, added 2026-12-15) is distance over timer time since the last
  lap press (since Start before the first lap), so pauses do not count.
- Nothing treats being off the rhumb as an error: the owner takes angles on purpose downwind.
- `docs/design-reference.png` and `docs/design-states.png` are the original approved mockups. They
  are **out of date** for the band (removed) and the grey line (now a position gauge).

**Black-and-white watches** (Instinct models, Descent G1; owner asked to include them): all colours
draw in the text colour (white on black, or black on white); target line heavier; rhumb gauge dashed; approach fill hatched; gauge fill dotted;
distance under 500 m shown inverted; the waypoint view inverts the screen. On watches with a subscreen (the Instinct's small round
window) the dial moves down and shrinks to stay clear of it (`getSubscreen()` in `onLayout`). This is
a compile-time choice: `MONO` and the drawing differences live in `source-color/Mono.mc` and
`source-mono/Mono.mc`, picked per device in `monkey.jungle`.

All sizes scale with the screen (`k = rad / 140`, 1 on the 280 px fenix 7X); rectangular screens get
the dial as a circle inside the rectangle.

## Navigation rules

- **Every course point is a waypoint** (owner, 2026-12-11: they set their own ideal line), except a
  point under 10 m from the previous one (the last point is re-added if over 1 m away). At **99** kept
  points (owner, 2026-12-19: the number shows two digits) every other one is dropped and the spacing
  doubles, on every watch. GPX **track points** (a recorded track) are first cut to their
  corners (Douglas-Peucker, 25 m); route points and GPX waypoints all count.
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
- Re-measured 2026-12-22, peak while drawing wide fills with 98 points: fenix 6 26,872 of
  29,120 bytes; Forerunner 55 26,512; Instinct 2 26,456. Wide fills are drawn in slices
  (`fillGap`) because one polygon took over 2 KB. The longest plain list that loads on a fenix 6 is
  about 175 points (3,500 characters); it was about 200 before the sunlight look and the alert.
- A course must still fit in memory as text: a 16,000-character course will not load on a 28 KB
  watch. Course-maker courses (a few thousand characters) fit; the page notes above 99 waypoints.

## Code map

- `source/AngularNavApp.mc` - entry point; `onSettingsChanged` reloads the view's settings.
- `source/AngularNavView.mc` - `compute()` (navigation, once a second), `onLayout()` (dial size and
  subscreen), `onUpdate()` (drawing), nav row, data fields, formatting. Colours and tuning constants
  at the top.
- `source/Course.mc` - reads GPX or a `lat,lon;lat,lon` list, keeps the waypoints, simplifies
  recorded tracks, and gives flat-plane bearing and distance.
- `source-color/Mono.mc`, `source-mono/Mono.mc` - `MONO`, `fillGap()`, `rhumbLine()` per screen type.
- `resources/settings/` - default properties and the phone settings screen.
- `course-maker/` - the phone page; see "Course maker" below.
- `demo/` - the Instagram video: `course.py` (a Kailua loop), `sim.py` (simulated paddle plus a
  Python port of `compute()`), `render.py` (watch + map frames piped to ffmpeg), `tiles.py`
  (fetches OSM tiles into `demo/tiles/`). Fonts are downloaded into `demo/fonts/` (see README).
  Run `uv run --with pillow --with numpy python3 render.py` (`--stills` for check frames). Keep
  "Map © OpenStreetMap contributors" in the video.
- `docs/store/` - store listing text, icon and screenshots. `docs/superpowers/` - design and plan
  for the course maker.

## Course maker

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
  km / NM / mi (session only), GPX import (route points and waypoints all count; tracks cut to
  corners; large files thinned), Copy for watch with fallbacks, a note above 99 waypoints
  (the watch thins those), light and dark themes, side panel on wide screens.

Owner decisions, 2026-12-17, binding:

- **No course names** (owner: "extraneous"). The header shows the fixed title "Angular Nav
  courses". Older links with `n=<name>` still open; the name is ignored.
- **Paste coordinates** opens a course from text a friend sent: the Copy for watch text, a share
  link, or GPX text (`courseFromText` in `js/share.js`). It is in the Course menu and on the empty
  state. Points split by `;` or new lines; a line that is not one point is skipped and counted.
- **Fold the panel**: the bar at the top of the panel ("Hide panel" / "Show panel") folds it to one
  bar with the course length and legs, so the map gets the screen. Session only. On wide screens
  the folded bar floats over the map's lower left corner. Toasts still show above the bar.

Code: `js/geo.js` (the watch's waypoint rules; change together with `Course.mc`), `js/format.js`
(watch text, pasted coordinates, GPX import, `watchProblem`), `js/share.js` (share links, pasted
courses), `js/search.js` (place search), `js/edit.js` (insert, reverse), `js/units.js`, `js/app.js`
(UI). Tests: `npm test` (137 unit tests, including page tests on a fake DOM in `test/support/`) and
`test/ui.playwright.js` (59 browser checks; run with the Playwright MCP `browser_run_code_unsafe` tool against
`python3 -m http.server 8765` in that folder; it stubs Nominatim). Last full browser run
(2026-12-17): all pass at 390x844 and 1280x800; dark mode checked by eye.

## Build and simulator

The SDK is in `~/Library/Application Support/Garmin/ConnectIQ/Sdks/`; `current-sdk.cfg` one level up
names the active one (9.3.1 at the time of writing).

    SDK="$(cat ~/Library/Application\ Support/Garmin/ConnectIQ/current-sdk.cfg)"
    "$SDK/bin/monkeyc" -d fenix7x -f monkey.jungle -o bin/AngularNav.prg -y developer_key.der -w -O 3z
    ./release.sh    # the store package bin/AngularNav.iq (see "Store releases")
    open "$SDK/bin/ConnectIQ.app"; "$SDK/bin/monkeydo" bin/AngularNav.prg fenix7x

Unit tests of the navigation (`test/NavTest.mc`, built only by `test.jungle`), with the simulator open:

    "$SDK/bin/monkeyc" -t -d fenix7x -f test.jungle -o bin/test.prg -y developer_key.der -w
    "$SDK/bin/monkeydo" bin/test.prg fenix7x -t

Simulator tips: put a test course into `resources/settings/properties.xml` in a **copy** of the
project, not the real one. File > Reset All App Data clears stored settings (they otherwise survive
rebuilds), and the first load after a new build can show the old settings. Simulation > Activity
Data > "FIT/GPX Playable File" plays a track; press Start there so the timer runs (waypoints only
advance with the timer on). Make test FIT files with the FIT SDK's `FitCSVTool.jar`. File > Save
Screen Capture saves the display at native size. `monkeydo`'s output shows crash stacks.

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
| (none recorded) | | | The first public package (2026-12-12) and the lap speed build (2026-12-15, `acb76c5`) may have been uploaded by hand: check the dashboard on the first run and fill this in. |

## Open items

- **On a real watch, for the 2026-12-22 changes:** how strong the buzz feels while paddling, and the
  white and black looks side by side in full sun. The simulator can show neither.
- **Not re-checked after the memory refactor:** Venu Sq 2 and epix Pro 51 mm (both worked before
  it), and Forerunner 55 (no longer crashes, but its simulator playback did not start, so it showed
  "NO GPS"; check that the field gets a position).
- **On a real watch:** that `info.track` is GPS course over ground; the Instinct dial size and
  subscreen; that `toDouble()` reads numbers followed by other characters.
- Garmin review of the public listing is pending. After approval the owner should remove the beta
  from their watch and paste their course into the public app's settings.

## Ideas the owner has not asked for

Do not build these unprompted; mention them if relevant.

- A setting to use compass heading instead of track as "up".
- A setting for the grey gauge scale (now 10 degrees per 100 m).
