# Connect IQ Store listing

Live page: https://apps.garmin.com/apps/ab4e2382-f154-4e1d-a4fb-cd50e5bef7f1

Copy each block into the field of the same name. Limits seen in public listings (2026-12-24, Garmin does not
publish them): name 50 characters, description and What's New 4000 each, 5 screenshots, each under 150 KB,
one video link (nearly all YouTube). Garmin's brand page gives the icon (500 x 500) and hero (1440 x 720) sizes.

**Name** (as in the store; the watch shows "Angular Nav")

```
Angular Ocean Navigation
```

**Description**

```
Angular Nav is a full-screen data field for paddlers racing or training on preset ocean courses. It shows where to point, how far off the line you are, and how far to the next waypoint.

Straight up is your track over the water. Every angle on the screen is the real angle.

THE SCREEN
- Blue pointer: your track.
- Orange band: your approach angle. The ring at its end is the bearing to the next waypoint.
- Violet band: how far you are off the line between waypoints, 10 degrees for each 100 m, on the side where the line lies. It closes as you get back on the line or reach the waypoint.
- Top line: the waypoint behind you, the distance to the next waypoint, and the next waypoint.
- Up to three data fields, as large as the space allows: speed, average speed, lap speed, lap time, timer, heart rate, distance, stroke rate, time to waypoint, distance or degrees off the line.

AT EACH WAYPOINT
The watch buzzes. The full screen shows the next number and which way to turn.

MAKE A COURSE
1. On your phone, open https://rdszhao.github.io/angular-nav-coursemaker/
2. Tap the waypoints on the map, or open a GPX file.
3. Tap "Copy for watch".
4. In the Connect IQ app, open the settings of this data field and paste into Course.
A course holds up to 64 waypoints.

ON THE WATCH
Add the field to a Kayak activity (or any GPS activity) as a single full-screen field. Start the timer: waypoints only count while it runs, and only within 2 miles of each one. You can open the activity on the drive to the start.

SETTINGS
- Background: white for full sun, or black.
- Units: same as the watch, km, miles, or knots and nautical miles.
- The number of data fields, and what each one shows.
- How close counts as a waypoint reached.

Black-and-white watches (Instinct, Descent G1) get a version with patterns instead of colours.

This field is an aid. Keep your own lookout, and do not use it as your only means of navigation.
```

**What's New (2.0.0)**

```
- New screen: the approach and off-line gauges share one band at the edge, and the middle is free for larger numbers.
- White background for full sun. Black is a setting.
- At each waypoint the watch buzzes and the full screen shows the next number and which way to turn.
- Numbering starts at waypoint 1, also when you start behind the course.
- The distance stays in km, miles or nautical miles, with hundredths below 1.
- A course holds up to 64 waypoints. The watch thins a longer one and keeps the finish.
```

**Category:** Navigation (or Water sports, if the form offers it)

**Website:** https://github.com/rdszhao/angular-nav

## Pictures (`docs/store/media/`, made by `demo/store.py`)

| Field | File |
| --- | --- |
| Screenshot 1 | `screenshot-1.png` the screen and its colours |
| Screenshot 2 | `screenshot-2.png` the screen and the same moment on a map |
| Screenshot 3 | `screenshot-3.png` a waypoint reached |
| Screenshot 4 | `screenshot-4.png` the coursemaker on a phone |
| Screenshot 5 | `screenshot-5.png` white and black background |
| Hero image | `hero-1440x720.png` |
| Icon | `icon-500.png` in the new look (the live one is still the first design) |

Plain simulator captures, if Garmin asks for them: `docs/store/screenshot-*.png`.

## Video

Upload `demo/out/angular-nav-wide.mp4` (1920 x 1080, 60 s) to YouTube with `video-thumbnail-1280x720.png`, then
paste its link into the video field. `demo/out/angular-nav-demo.mp4` is the same paddle upright, for Instagram.
`angular-nav.gif` is ten seconds of it.

YouTube title:

```
Angular Nav: paddle ocean courses by angles (Garmin data field)
```

YouTube description:

```
A 6 km training loop off Kailua, Oʻahu, with the watch screen and the map side by side.

Blue: your track. Orange: the bearing to the next waypoint. Violet: how far you are off the line.

Get the data field: https://apps.garmin.com/apps/ab4e2382-f154-4e1d-a4fb-cd50e5bef7f1
Make a course: https://rdszhao.github.io/angular-nav-coursemaker/
Code: https://github.com/rdszhao/angular-nav

The paddle is simulated. Map © OpenStreetMap contributors.
```
