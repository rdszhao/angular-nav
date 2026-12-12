# Course maker - design

Approved by the owner on 2026-12-11 ("looks great. shoot.").

## Intent

The owner races preset ocean courses in an outrigger canoe with the Angular Nav data field on a
fenix 7X. They want to make or change a course **entirely on the phone**, with no computer, and
get it into the field with one copy and one paste. The field ships as a private beta app on the
Connect IQ store, so its settings are editable in the Garmin Connect phone app.

## Goals

- Make a course quickly by tapping points on a map, or by standing at a point.
- See the turns exactly as the watch will treat them (same simplification and turn rule).
- Keep a list of named courses on the phone.
- Import a `.gpx` file from the phone (for example a race organiser's file) and edit it.
- One button copies the course in the field's format, with a short guide to pasting it.

## Non-goals

- No server, no accounts, no syncing between devices.
- No automatic transfer into Garmin Connect (no public API for that). The paste stays.
- No changes to how the data field reads a course: the output is the existing plain list format
  `lat,lon;lat,lon;...` in decimal degrees.

## Anti-goals

- Any step that needs a computer on race day.
- A page that shows turns the watch would not use, or hides turns it would use.

## Constraints

- A claude.ai artifact cannot load map tiles or use location, so the page is hosted on GitHub
  Pages under the owner's account (`rdszhao`), as a public repository. The page holds no data;
  saved courses live in the phone browser's local storage.
- The Course setting allows 16,000 characters. Five decimal places (about 1 m) keep each point
  near 20 characters.
- The page must work one-handed on a phone, outdoors, in bright light.

## Approaches considered

- **A. Phone web page, then paste (picked).** Keeps every element of the approved watch design
  (rhumb line, heading-after-turn arrow) and can be fully tested before racing. Cost: one paste
  per course.
- **B. Garmin's own courses.** No paste, but the field cannot see the point after the next one,
  so the heading-after-turn arrow would go, and "next point" behaviour on hand-drawn courses can
  only be confirmed on the water.
- **C. Field downloads the course.** Needs a server and a background service in the field for
  the sake of removing one paste. Dropped.

## The design (as approved)

Screen, top to bottom: course name and a course list menu; the map with the course; "Add at my
position" and "Undo"; a leg table (from, to, distance, bearing); total distance and turn count;
"Copy for watch" with a short paste guide under it.

- Tap the map to add the next point at the end. Drag a point to move it. Tap a point to delete it.
- "Add at my position" adds a point at the phone's GPS position.
- Map: OpenStreetMap base with the OpenSeaMap seamark overlay (buoys and beacons).
- Points are labelled Start, 1, 2, ..., Finish. A bend under the turn angle (20 degrees) is shown
  as a small grey dot, not a numbered turn, using the same 25 m simplification and turn rule as
  `source/Course.mc`.
- Courses: save by name, open, rename, delete. Stored on the phone.
- GPX import: route points, else track points, else waypoints (same order as the field), reduced
  to corners with the 25 m simplification, then editable.
- "Copy for watch" copies the point list (5 decimals).

## Left to the builder

Visual styling, the map library (Leaflet is the default choice), the exact paste guide wording
(checked against the current Garmin Connect app menu names where possible), and how the turn
angle used for the preview is set (default 20, matching the watch default).
