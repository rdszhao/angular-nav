# Course Maker Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** A phone web page that makes, saves and imports Angular Nav courses and copies them in the field's point-list format.

**Architecture:** Static single page in `course-maker/` (its own git repo, published to GitHub Pages as `rdszhao/angnav-courses`). Pure ES modules hold the logic (`geo.js` turn rule ported from `source/Course.mc`, `format.js` input/output, `store.js` saved courses) and are unit-tested with `node:test`. `app.js` wires them to a Leaflet map.

**Tech Stack:** HTML/CSS, ES modules, Leaflet 1.9.4 from cdnjs, OpenStreetMap tiles, OpenSeaMap seamark tiles, Node 25 `node:test`, Playwright (plugin) for the UI check, `gh` CLI for publishing.

**Spec:** `docs/superpowers/specs/2026-12-11-course-maker-design.md`

## Global Constraints

- Output format is exactly `lat,lon;lat,lon;...`, decimal degrees, 5 decimal places, no spaces.
- Output must stay within the Course setting limit of 16,000 characters.
- Turn rule must match `source/Course.mc`: Douglas-Peucker simplification with 25 m tolerance, then a corner is a turn when its bend against the last turn exceeds the turn angle (default 20 degrees). Earth radius 6371000 m, flat-earth bearing and distance as in `Course.mc`.
- GPX point preference: `rtept`, else `trkpt`, else `wpt`.
- No server, no accounts. Saved courses live in `localStorage` only; every read and write in try/catch.
- Works one-handed at phone width (about 400 px), readable in bright light. No horizontal page scroll.
- Copy in the page is plain English; buttons say exactly what they do.

## Review Focus

- **One point or none:** the leg table, totals and copy button must not break with 0 or 1 points (copy disabled, "Add at least 2 points").
- **Course too long for the setting:** a big GPX import over 16,000 characters after simplification must show the length and a clear warning, not copy silently.
- **Clipboard refused:** `navigator.clipboard.writeText` can reject; the page must show the text selected in a box for manual copy.
- **Location refused or slow:** "Add at my position" must report "Location not available" and leave the course unchanged.
- **Storage unavailable (private tab):** the page must still make and copy courses; saving shows "Could not save on this phone".

---

### Task 1: Turn rule (`geo.js`)

**Files:**
- Create: `course-maker/js/geo.js`
- Test: `course-maker/test/geo.test.mjs`
- Create: `course-maker/package.json` (`{"type":"module","scripts":{"test":"node --test test/"}}`)

**Interfaces:**
- Produces (points are `{lat, lon}` in degrees, bearings in degrees 0-360):
  - `distance(a, b) -> number` metres
  - `bearing(a, b) -> number` degrees clockwise from north
  - `simplify(points, tolM = 25) -> number[]` indices kept (always first and last)
  - `roles(points, turnDeg = 20) -> string[]` one of `"start" | "turn" | "bend" | "finish"` per input point (`"bend"` = dropped by simplification or under the turn angle)
  - `legs(points, turnDeg = 20) -> {from: number, to: number, label: string, metres: number, bearing: number}[]` between consecutive start/turn/finish points, labels like `"Start → 1"`, `"1 → Finish"`

- [ ] **Step 1: Write the failing tests**

```js
// test course from the simulator work: bends 54.1 and -101.1 degrees
const C = [[21.2850,-157.8400],[21.2850,-157.8050],[21.2400,-157.7700],[21.2800,-157.7300]].map(([lat,lon])=>({lat,lon}));
test("two sharp bends are turns", () => assert.deepEqual(roles(C), ["start","turn","turn","finish"]));
// 17 degree bend is not a turn (first test course)
const G = [[21.2850,-157.8400],[21.2700,-157.8150],[21.2550,-157.7000]].map(([lat,lon])=>({lat,lon}));
test("gentle bend is not a turn", () => assert.deepEqual(roles(G), ["start","bend","finish"]));
test("point within 25 m of the line is dropped", () => /* midpoint of C[0]-C[1] moved 10 m north */ assert.equal(roles(withMid)[1], "bend"));
test("leg distance and bearing", () => { const l = legs(C)[0]; assert.ok(Math.abs(l.metres - 3626) < 15); assert.ok(Math.abs(l.bearing - 90) < 0.5); assert.equal(l.label, "Start → 1"); });
test("last leg label", () => assert.equal(legs(C)[2].label, "2 → Finish"));
test("0 and 1 points", () => { assert.deepEqual(roles([]), []); assert.deepEqual(roles([C[0]]), ["start"]); assert.deepEqual(legs([C[0]]), []); });
```

- [ ] **Step 2: Run** `cd course-maker && npm test` - Expected: FAIL (module not found)
- [ ] **Step 3: Implement `geo.js`** by porting `Course.mc` (`offLine`, `findTurns`, `bearing`, `distance`, `norm`) to degrees in/out. A bend under the limit compares against the *last kept turn*, exactly as `findTurns` does.
- [ ] **Step 4: Run** `npm test` - Expected: PASS
- [ ] **Step 5: Commit** `git init` in `course-maker/`, then `git add -A && git commit -m "feat: turn rule ported from the data field"`

### Task 2: Input and output (`format.js`)

**Files:**
- Create: `course-maker/js/format.js`
- Test: `course-maker/test/format.test.mjs`

**Interfaces:**
- Consumes: `simplify` from Task 1
- Produces:
  - `toWatch(points) -> string` (5 decimals, `;` separated)
  - `fromWatch(text) -> {lat, lon}[]` (parses the same list; ignores junk, used to reopen a pasted course)
  - `parseGpx(xmlText) -> {lat, lon}[]` (rtept > trkpt > wpt; regex on `lat="..."`/`lon="..."` attributes so it runs in Node and the browser)
  - `reduceImport(points) -> {lat, lon}[]` (drop points under 10 m apart, then keep only `simplify` corners)
  - `SETTING_LIMIT = 16000`

- [ ] **Step 1: Write the failing tests**

```js
test("watch string", () => assert.equal(toWatch([{lat:21.285,lon:-157.84},{lat:21.28501234,lon:-157.805}]), "21.28500,-157.84000;21.28501,-157.80500"));
test("round trip", () => assert.deepEqual(fromWatch(toWatch(C)), C));
test("gpx prefers route points", () => assert.equal(parseGpx(gpxWithWptAndRtept).length, 3));  // fixture: 2 wpt + 3 rtept
test("gpx falls back to track points", () => assert.equal(parseGpx(gpxTrkOnly).length, 4));
test("gpx single quotes", () => assert.equal(parseGpx(`<trkpt lon='-157.8' lat='21.3'/>`)[0].lat, 21.3));
test("import of a dense straight track keeps 2 points", () => assert.equal(reduceImport(denseLine(1000)).length, 2));
test("import of a dense track with one corner keeps 3", () => assert.equal(reduceImport(denseL(1000)).length, 3));
```

- [ ] **Step 2: Run** `npm test` - Expected: FAIL
- [ ] **Step 3: Implement `format.js`**
- [ ] **Step 4: Run** `npm test` - Expected: PASS
- [ ] **Step 5: Commit** `git commit -am "feat: watch format and GPX import"` (add new files first)

### Task 3: Saved courses (`store.js`)

**Files:**
- Create: `course-maker/js/store.js`
- Test: `course-maker/test/store.test.mjs`

**Interfaces:**
- Produces (course = `{id: string, name: string, points: {lat,lon}[], turnDeg: number, updated: number}`; all take an optional `storage` argument defaulting to `globalThis.localStorage`; key `angnav.courses.v1`):
  - `listCourses(storage?) -> course[]` newest first; `[]` when storage throws or is missing
  - `saveCourse(course, storage?) -> boolean` (insert or replace by id; sets `updated`)
  - `deleteCourse(id, storage?) -> boolean`
  - `newId() -> string`

- [ ] **Step 1: Write the failing tests** with an in-memory `{getItem, setItem}` fake and a throwing fake: save then list returns it; save same id replaces; delete removes; throwing storage gives `[]` and `false`; corrupt JSON gives `[]`.
- [ ] **Step 2: Run** `npm test` - Expected: FAIL
- [ ] **Step 3: Implement `store.js`**
- [ ] **Step 4: Run** `npm test` - Expected: PASS
- [ ] **Step 5: Commit** `git add -A && git commit -m "feat: saved courses on the phone"`

### Task 4: The page (`index.html`, `app.js`)

**Files:**
- Create: `course-maker/index.html` (markup, inline CSS, Leaflet CSS/JS from `https://cdnjs.cloudflare.com/ajax/libs/leaflet/1.9.4/`)
- Create: `course-maker/js/app.js`
- Create: `course-maker/manifest.webmanifest` and `course-maker/icon.png` (home-screen name "Courses", icon from the field's launcher icon scaled to 192 px)

**Interfaces:**
- Consumes: everything from Tasks 1-3

Layout top to bottom, as approved: header (course name, editable; "Courses" menu with New, the saved list, Import GPX, Rename, Delete); map (fills the space above the panel); buttons "Add at my position" and "Undo"; leg table (`label`, km to 2 decimals, bearing as `090°`); "Total 15.70 km · 2 turns"; "Copy for watch"; paste guide (4 numbered steps: open Garmin Connect, your watch, Connect IQ apps > Angular Nav > Settings, paste into Course and save).

Behaviour:
- Tile layers: `https://tile.openstreetmap.org/{z}/{x}/{y}.png` with attribution, overlay `https://tiles.openseamap.org/seamark/{z}/{x}/{y}.png`.
- Tap map adds a point at the end. Markers are draggable. Tapping a marker opens a small popup with "Delete point".
- Marker look by role: start and finish labelled S and F, turns numbered 1..n, bends as small grey dots. Polyline joins all points. Re-render roles and legs on every change.
- Undo keeps a stack of previous point arrays (max 50).
- "Add at my position": `navigator.geolocation.getCurrentPosition` with 10 s timeout and high accuracy; on error show "Location not available".
- First open with no saved courses: open the test course from Task 1 named "Example course", marked as an example. Map starts fitted to the current course.
- Autosave the open course 1 s after each change; show "Saved" or "Could not save on this phone".
- Copy: disabled with "Add at least 2 points" under 2 points; over `SETTING_LIMIT` show "Too long for the watch setting (N of 16,000 characters)" and do not copy; otherwise `navigator.clipboard.writeText`, then "Copied. Now paste it in Garmin Connect."; on rejection show the text in a selected read-only textarea with "Copy this text".
- Import GPX: hidden `<input type="file" accept=".gpx,application/gpx+xml,text/xml">`, `parseGpx` then `reduceImport`, saved as a new course named after the file.
- Turn angle input (number, 5-90, default 20) in the Courses menu, stored per course, note "Match the watch setting".

- [ ] **Step 1: Build `index.html` and `app.js`**
- [ ] **Step 2: Serve locally** `python3 -m http.server 8765 -d course-maker` and open `http://localhost:8765/` with Playwright at 390x844.
- [ ] **Step 3: Verify in Playwright:** example course shows S, 1, 2, F and three legs; tapping the map adds a leg; Undo removes it; copy with clipboard permission yields `21.28500,-157.84000;21.28500,-157.80500;21.24000,-157.77000;21.28000,-157.73000`; importing a GPX fixture creates a new course; no horizontal scroll; no console errors. Take one screenshot.
- [ ] **Step 4: Commit** `git add -A && git commit -m "feat: course maker page"`

### Task 5: Publish and document

**Files:**
- Create: `course-maker/README.md` (what it is, link to the field)
- Modify: `README.md` ("Giving it a course": course maker link and paste steps), `CLAUDE.md` (code map entry for `course-maker/`)

- [ ] **Step 1: Create and push** `gh repo create rdszhao/angnav-courses --public --source course-maker --push`
- [ ] **Step 2: Enable Pages** `gh api repos/rdszhao/angnav-courses/pages -X POST -f "source[branch]=main" -f "source[path]=/"`
- [ ] **Step 3: Verify** `curl -sI https://rdszhao.github.io/angnav-courses/` returns 200 (allow a few minutes), then open it once in Playwright at phone size and confirm the map tiles load.
- [ ] **Step 4: Update the two docs** and commit in `course-maker/` for its README.
