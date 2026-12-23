# Angular Nav

[![Course maker: make a course on your phone](https://img.shields.io/badge/course%20maker-open%20on%20your%20phone-f59a00?style=for-the-badge)](https://rdszhao.github.io/angnav-courses/)

A Garmin Connect IQ data field for paddlers who race or train on preset ocean courses. It shows
where the next waypoint is and how far you are off the line, as **angles you can read at a glance**,
with no map to interpret.

- **Install:** search for "Angular Nav" in the Connect IQ Store (126 Garmin watches, including the
  black-and-white Instinct models).
- **Make a course on your phone:** https://rdszhao.github.io/angnav-courses/
  ([source](https://github.com/rdszhao/angnav-courses))

![The field on a fenix 7X](docs/store/screenshot-fenix7x.png)

## The idea

On the water you do not want a map. You want to know two things: **where to point**, and **how far
off the line** you have drifted. A compass bearing does not help much when swell, wind and current
push you around, and a map needs you to work out angles yourself.

Angular Nav draws those two answers directly as angles from the centre of the screen. **Straight up
is always your actual track over the water**: where the boat is really going, not where the bow
points. Every other angle is the real-world angle from your track, 1:1.

### Reading the screen

| On the screen | What it tells you |
| --- | --- |
| Blue line, straight up | Your track over the water. It never moves; the world turns around it. |
| Orange line and bullseye | The direction of the next waypoint. If it is 12° right of the blue line, the waypoint is 12° right of where you are going. |
| Orange fill | Your approach angle: the gap between where you are going and the waypoint. Steer onto the orange line and the fill closes. |
| Grey line | How far you are off the line between waypoints (the rhumb line), on the side the line lies: 10° of gauge for each 100 m off, up to 60°. |
| Grey fill | The same distance off the line. It does not move when you turn. It closes as you get back on the line or reach the waypoint. |
| Number on the left, in degrees | Your approach angle. |
| Orange number in the middle | The waypoint you are heading for and the number of waypoints, such as 3/12, numbered as in the course maker. On a small screen, only the first number. |
| Number on the right | Distance to the next waypoint. It turns orange under 500 m. |
| Up to three large numbers | Your chosen data: speed, lap time, heart rate and others. |

**When you reach a waypoint** the watch buzzes once, and for 4 seconds the whole screen turns orange
and shows the number of the next waypoint and the side it lies on (right, left or straight). At the
last waypoint it shows FINISH.

The background is white, which reads best in full sun. The Background setting changes it to black.

Each gap between two neighbouring lines is filled in the colour of the line farther from your
track.

### Two examples

**Running downwind, riding bumps.** You hold 20° right of the waypoint on purpose. The orange line
sits 20° left of centre and the orange fill shows the angle you are taking. The grey gauge grows
slowly as you move off the line, so you can see how much distance the angle is costing you. Nothing
on the screen calls this an error: taking an angle is your choice.

**Getting back on the line.** You are 200 m right of the line, so the grey gauge shows 20° to the
left (the side the line is on). Point at the waypoint: the orange line goes to the top, and the grey
gauge slowly closes as you converge on the waypoint.

### Black-and-white watches

On Instinct and Descent G1 watches everything is one colour: the target line is heavier, the grey gauge
is dashed, the approach fill is hatched, the gauge fill is dotted, and the distance under 500 m is
shown inverted, and so is the screen when you reach a waypoint. On watches with the small round window, the dial sits lower to stay clear of it.

## Using it

### 1. Install and add the field

1. Install **Angular Nav** from the Connect IQ Store (the Connect IQ phone app).
2. On the watch, open your paddle activity (Kayak, SUP, Row or another GPS activity), then its
   settings > Data Screens. Add a screen with **one field** and choose Connect IQ > Angular Nav.

### 2. Make a course

Open https://rdszhao.github.io/angnav-courses/ on your phone (add it to your home screen).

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
  first; until you get there, the grey gauge measures from where you pressed Start. If you start past
  waypoint 1, it goes straight to 2.
- The field moves to the next waypoint when you come within 40 m of it, pass it, or cut a sharp
  turn wide and start moving away from it. Passing and cutting only count within **2 miles** of the
  waypoint, as a safety line.
- At the finish the field buzzes once and keeps pointing at the last waypoint.

### Settings

| Setting | Default | Notes |
| --- | --- | --- |
| Course | empty | From the course maker, GPX text, or `lat,lon;...` |
| Waypoint reached within | 40 m | 5 to 500 m |
| Units | Same as the watch | Or km/h and metres, mph and feet, or knots and nautical miles. The small unit beside the distance follows this. |
| Background | White | White is best in sun. Black uses less battery on AMOLED screens. |
| Number of data fields | 3 | 0 to 3 |
| Field 1, 2, 3 | Speed, Lap time, Heart rate | Also average speed, lap speed (average since the last lap press), timer, distance, stroke rate, time to waypoint, distance off rhumb, degrees off rhumb |

### Course size

The field keeps at most 99 waypoints, so the number always fits two digits. A longer course is
thinned (every other point is dropped) and the course maker tells you. Courses from the course
maker are usually a few dozen waypoints. Older and smaller watches (fenix 6, Forerunner 55, Instinct 2
and others) have little memory: keep the course text under about 3,500 characters there (about 175
points), or the field cannot load it.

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
| `docs/` | Original design mockups, store listing, course-maker design notes |
| `CLAUDE.md` | The full spec and project state, for anyone continuing the work |

The course maker is a separate repository: https://github.com/rdszhao/angnav-courses. Its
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
above a dark map of a simulated paddle off Kailua, O'ahu.

    cd demo
    python3 tiles.py      # fetches the OpenStreetMap tiles (with pillow installed)
    # fonts: Barlow Condensed (Bold, SemiBold) and Roboto (variable) from Google Fonts into demo/fonts/
    uv run --with pillow --with numpy python3 render.py

Map data © OpenStreetMap contributors.

## License

MIT. See [LICENSE](LICENSE).
