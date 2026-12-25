# Angular Nav

[![Coursemaker: make a course on your phone](https://img.shields.io/badge/coursemaker-open%20on%20your%20phone-f59a00?style=for-the-badge)](https://rdszhao.github.io/angular-nav-coursemaker/)

A Garmin Connect IQ data field for paddlers who race or train on preset ocean courses. It shows
where the next waypoint is and how far you are off the line, as **angles you can read at a glance**,
with no map to interpret.

- **Install:** search for "Angular Nav" in the Connect IQ Store (126 Garmin watches, including the
  black-and-white Instinct models).
- **Make a course on your phone:** https://rdszhao.github.io/angular-nav-coursemaker/
  ([source](https://github.com/rdszhao/angular-nav-coursemaker))

![The field on a fenix 7X](docs/store/screenshot-fenix7x.png)

## The idea

On the water you do not want a map. You want to know two things: **where to point**, and **how far
off the line** you have drifted. A compass bearing does not help much when swell, wind and current
push you around, and a map needs you to work out angles yourself.

Angular Nav draws those two answers directly as angles, in one ring at the edge of the screen. **Straight up
is always your actual track over the water**: where the boat is really going, not where the bow
points. Every other angle is the real-world angle from your track, 1:1.

### Reading the screen

| On the screen | What it tells you |
| --- | --- |
| Blue pointer, straight up | Your track over the water. It never moves; the world turns around it. |
| Orange band and ring | Your approach angle. The band runs from the pointer to a ring in the direction of the next waypoint. If the ring is 12° right of the pointer, the waypoint is 12° right of where you are going. Steer to it and the band closes. |
| Violet band and dark bar | How far you are off the line between waypoints (the rhumb line), on the side the line lies: 10° of gauge for each 100 m off, up to 60°. It does not move when you turn. It closes as you get back on the line or reach the waypoint. |
| Violet number at the top | Distance to the next waypoint, always in the same unit: 1.4 km, then 0.95 km. |
| Number on its left | The waypoint behind you. Empty until you reach waypoint 1. |
| Orange number on its right | The waypoint you are heading for, numbered as in the coursemaker. Empty after the finish. |
| Up to three numbers | Your chosen data: speed, lap time, heart rate and others. The first is the largest. They are as large as the space inside the ring allows. |

**When you reach a waypoint** the watch buzzes once, and for 4 seconds the whole screen turns orange
and shows the number of the next waypoint and the side it lies on (right, left or straight). At the
last waypoint it shows FINISH.

The background is white, which reads best in full sun. The Background setting changes it to black.

The two bands share the ring. Where both are on the same side, the part nearer the pointer belongs to
the one that ends first.

### Two examples

**Running downwind, riding bumps.** You hold 20° right of the waypoint on purpose. The orange ring
sits 20° left of the pointer and the orange band shows the angle you are taking. The violet gauge grows
slowly as you move off the line, so you can see how much distance the angle is costing you. Nothing
on the screen calls this an error: taking an angle is your choice.

**Getting back on the line.** You are 200 m right of the line, so the violet gauge shows 20° to the
left (the side the line is on). Point at the waypoint: the orange ring goes to the top, and the violet
gauge slowly closes as you converge on the waypoint.

### Black-and-white watches

On Instinct and Descent G1 watches everything is one colour: the approach band is solid, the gauge is
striped, and the distance under 500 m is shown inverted, and so is the screen when you reach a waypoint.
On watches with the small round window, the ring sits lower left to stay clear of it. Two long times that do
not fit side by side get a line each.

## Using it

### 1. Install and add the field

1. Install **Angular Nav** from the Connect IQ Store (the Connect IQ phone app).
2. On the watch, open your paddle activity (Kayak, SUP, Row or another GPS activity), then its
   settings > Data Screens. Add a screen with **one field** and choose Connect IQ > Angular Nav.

### 2. Make a course

Open https://rdszhao.github.io/angular-nav-coursemaker/ on your phone (add it to your home screen).

- Tap the map to add each waypoint in order. Drag a point to move it; tap it to delete it.
- "Add at my position" drops a waypoint where you stand.
- "Open GPX file" imports a route, waypoints or a recorded track (a track is reduced to its
  corners).
- **Every point is a waypoint**, so you can set your own ideal line. A grey dot is a point under
  10 m from the previous one; the watch skips it.
- The leg table shows each leg's distance and bearing. Buoys and beacons come from OpenSeaMap.
- **Nothing is saved.** Copy the course for the watch before you leave the page.

### 3. Send it to the watch

1. Tap **Copy for watch**.
2. Open the **Connect IQ** app, your watch's apps (My Device), Angular Nav, Settings.
3. Paste into **Course** and save. Sync the watch.

You can also paste GPX text, or a plain list `lat,lon;lat,lon;...` in decimal degrees.

### 4. Race

- Open the activity before the start. The field already points at waypoint 1, but **waypoints only
  count while the timer runs**, so the drive to the start cannot skip any.
- **Press Start when you set off**, at the start line or behind it. The field takes you to waypoint 1
  first; until you get there, the violet gauge measures from where you pressed Start. If you start past
  waypoint 1, it goes straight to 2.
- The field moves to the next waypoint when you come within 40 m of it, pass it, or cut a sharp
  turn wide and start moving away from it. Passing and cutting only count within **2 miles** of the
  waypoint, as a safety line.
- At the finish the field buzzes once and keeps pointing at the last waypoint.

### Settings

| Setting | Default | Notes |
| --- | --- | --- |
| Course | empty | From the coursemaker, GPX text, or `lat,lon;...` |
| Waypoint reached within | 40 m | 5 to 500 m |
| Units | Same as the watch | Or km/h and metres, mph and feet, or knots and nautical miles. The unit beside the distance (km, mi or NM) follows this. |
| Background | White | White is best in sun. Black uses less battery on AMOLED screens. |
| Number of data fields | 3 | 0 to 3 |
| Field 1, 2, 3 | Speed, Lap time, Heart rate | Also average speed, lap speed (average since the last lap press), timer, distance, stroke rate, time to waypoint, distance off rhumb, degrees off rhumb |

### Course size

The field keeps at most 64 waypoints. A longer course is thinned (every other point is dropped, more than
once if needed) and the coursemaker tells you. Courses from the coursemaker are usually a few dozen
waypoints. Older and smaller watches (fenix 6, Forerunner 55, Instinct 2 and others) have little
memory: keep to 64 points there. A much longer course text may not load.

## Development

### Layout

| Path | What it is |
| --- | --- |
| `source/AngularNavView.mc` | Navigation (`compute`, once a second) and drawing (`onUpdate`) |
| `source/Course.mc` | Course reading (GPX or list), waypoints, flat-plane bearing and distance |
| `source/AngularNavApp.mc` | Entry point |
| `source-color/`, `source-mono/` | Colour and black-and-white drawing, picked per device in `monkey.jungle` |
| `resources/` | Settings, strings, launcher icon |
| `manifest.xml` | The 126 supported watches |
| `demo/` | Python renderer for the demo video (simulated paddle, watch and map) |
| `docs/` | Original design mockups, store listing, coursemaker design notes |
| `CLAUDE.md` | The full spec and project state, for anyone continuing the work |

The coursemaker is a separate repository: https://github.com/rdszhao/angular-nav-coursemaker. Its
`js/geo.js` ports the watch's waypoint rules, so the page shows exactly what the watch will use.

### Build

You need the [Connect IQ SDK](https://developer.garmin.com/connect-iq/sdk/) (SDK Manager, a current
SDK and the device files) and a developer key:

    openssl genrsa -out developer_key.pem 4096
    openssl pkcs8 -topk8 -inform PEM -outform DER -in developer_key.pem -out developer_key.der -nocrypt

    SDK="$(cat ~/Library/Application\ Support/Garmin/ConnectIQ/current-sdk.cfg)"
    "$SDK/bin/monkeyc" -d fenix7x -f monkey.jungle -o bin/AngularNav.prg -y developer_key.der -w -O 3z
    open "$SDK/bin/ConnectIQ.app"; "$SDK/bin/monkeydo" bin/AngularNav.prg fenix7x

Always build with `-O 3z` (smallest code): 32 of the supported watches give a data field only about
28 KB for code and data together. In the simulator, play a track with Simulation > Activity Data >
"FIT/GPX Playable File" and press Start so the timer runs.

### How it stays small and safe

- Waypoints are stored as two flat arrays of 32-bit numbers, in metres east and north of the first
  point (about 8 bytes each). All navigation is flat-plane maths on these.
- The course text is scanned in short windows: no whole-text copies and no object per character.
- `compute()` allocates nothing; layout is worked out only when the screen size changes.
- Every activity value is read behind a `has` check, because some watches lack some of them.

### Demo video

`demo/render.py` renders the vertical demo video: the watch screen drawn with the field's own rules,
above a dark map of a simulated paddle off Kailua, O'ahu. The paddle plays about 36 times faster than life and
waits at each waypoint, so the waypoint view can be read.

    cd demo
    python3 tiles.py      # fetches the OpenStreetMap tiles (with pillow installed)
    # fonts: Barlow Condensed (Bold, SemiBold) and Roboto (variable) from Google Fonts into demo/fonts/
    uv run --with pillow --with numpy python3 render.py

Map data © OpenStreetMap contributors.

## License

MIT. See [LICENSE](LICENSE).
