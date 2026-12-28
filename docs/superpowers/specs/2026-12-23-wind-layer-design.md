# Course maker: wind forecast layer

Date: 2026-12-23. Status: approved by the owner 2026-12-23 ("continue through with
everything including deployment") and built.

"Owner" marks what the owner asked for. "Proposed" marks a call made while writing this, which the
owner can change.

## Intent

Paddlers place waypoints to use the wind. Today they must look at the wind in another app and hold it
in their head while they tap the course. This layer shows the forecast wind on the course maker map
and on each leg, for the day and hour they plan to paddle, so they can place waypoints with it.

## Goals

- **Owner:** a "show wind" switch. The page loads wind only after the user turns it on.
- **Owner:** the user chooses the day, the hour and the forecast model.
- **Owner:** the day choices show the wind for each day.
- **Owner:** the main use is the placement of waypoints.
- **Owner:** the USA and Hawaii come first. It works worldwide, at the finest detail available in each
  place, even if that is coarser.

## Non-goals

- Nothing about wind goes to the watch, into Copy for watch, or into a share link.
- No current, swell, tide or rain. No advice about safety or about where to put a waypoint.
- No estimate of when the paddler reaches each leg. All legs show the wind of the one chosen hour.
- No animated wind.

## What would make it a failure

- A request for wind while the switch is off.
- Arrows closer together than the model's real grid, which would invent detail.
- A model or an hour on screen that is not the one the numbers came from.
- Wind that hides the course, or that makes tapping, dragging or the leg line worse.

## Constraints

- The page stays static: no server, no API key, no build step, nothing saved (no localStorage or
  cookies). The wind choices last while the page is open, like the units.
- It is used mostly on a phone (390 px wide), outdoors, one-handed. Light and dark themes both work.
- Open-Meteo's free tier: 600 calls a minute, 5,000 an hour, 10,000 a day. Each location in a request
  costs one call (measured: 40 locations, cost 40). Its terms allow non-profit pages without
  advertisements. Its pricing page calls the free tier "for evaluation and prototyping", so this
  is a known risk.
- Credit is required beside the data: "Weather data by Open-Meteo.com" with a link, and PacIOOS
  when its model is on screen.
- Work happens on a branch of the `angnav-courses` repo that starts at `origin/main`, not at the
  local `main`. The local `main` holds two unpushed commits (the limit of 64 waypoints) that must
  wait for the store release. A push of `main` publishes the page, so it needs the owner's yes.

## Approaches

1. **Open-Meteo only.** One data reader. Hawaii gets 9 km data.
2. **Open-Meteo plus PacIOOS, read straight from the browser.** Hawaii gets 1.7 to 6 km data. Costs: a
   second data reader, no gusts from PacIOOS, and slower loads there (0.8 to 7 seconds measured).
3. **Our own scheduled job that prepares model files.** Fast page, but somebody must maintain it.

**Picked: 2** (owner, 2026-12-23), because Hawaii matters most and the page keeps having no server.

## What the user sees

```
[Wind on]  Model: Auto (PacIOOS O'ahu, 1.7 km)
 Thu 24      Fri 25      Sat 26
 12-18 kn    10-15 kn    8-12 kn
 ENE         E           E
 Hour: ----o-------- 10:00
 Leg 1 → 2   3.2 km   058°   14 kn, from ahead left
```

**Switch.** A "Show wind" button in the lower left corner of the map (on a phone the right side has no room). It is off when the page
opens. Off removes the arrows, the wind controls and the leg wind, and cancels a request in progress.
On again, in the same session, brings back the same choices. (Proposed: the place of the button.)

**Controls** (day, hour, model) appear only when the switch is on. They stay reachable when the panel
is folded, because that is when people place waypoints. The map keeps at least 200 px of height.

**Days.** One choice for each day the chosen model covers, starting today. Each shows the lowest and
highest wind speed between 06:00 and 18:00 and the average direction as a compass point.
Today counts only the hours that are left. If fewer than one of those hours is left, today shows the
rest of the day. The place for this summary is the middle of the course, or the middle of the map when
there is no course. (Proposed: the hours and the place.)

**Hour.** Whole hours, in the local time of the place on the map, not of the phone. The first choice is
the current hour. Past hours cannot be chosen. A change of hour within a loaded day sends no request.

**Arrows.** Each points where the wind blows **to**, is coloured by speed, and has the speed in knots
beside it, so colour is never the only sign. They sit at the model's real grid points, evenly thinned to
a readable number for the zoom (about 40 at most on a phone). Zoomed in past the grid, there are fewer
arrows, not invented ones. They sit under the course line and the waypoints and take no taps.

**Legs.** Each row of the leg table adds the speed, the gust when the model has one above the speed, and where the wind
comes from relative to the leg's bearing, in eight words: ahead, ahead right, right, behind right,
behind, behind left, left, ahead left. The value is from the grid point nearest the middle of the leg,
also for legs outside the view. (Proposed by Claude, shown to the owner in the sketch.)

**Speeds** are always knots. The distance units do not change them. (Proposed.)

**Model.** The list holds "Auto" and only the models that cover the place. Each line gives the name, the
grid size and how many days ahead it goes. The page always names the model that is on screen.

## Models

| Choice | Source and id | Grid | Range measured 2026-12-23 | Cover |
| --- | --- | --- | --- | --- |
| PacIOOS O'ahu | ERDDAP `wrf_oa` | 1.7 km | about 2 days | 21.06 to 21.915, -158.575 to -157.45 |
| PacIOOS Maui to O'ahu | ERDDAP `wrf_mo` | 2 km | about 6 days | 20.2 to 21.892, -159.12 to -155.64 |
| PacIOOS Hawaii | ERDDAP `wrf_hi` | 6 km | about 6 days | 16.755 to 24.29, -164.47 to -151.75 |
| HRRR | Open-Meteo `gfs_hrrr` | 3 km | about 2 days | mainland USA |
| RRFS | Open-Meteo `ncep_rrfs_conus` | 3 km | about 3 days | mainland USA |
| NBM | Open-Meteo `ncep_nbm_conus` | 2.5 km | about 11 days | mainland USA |
| Best local model | Open-Meteo `best_match` | varies | 16 days | worldwide |
| ECMWF | Open-Meteo `ecmwf_ifs` | 9 km | 15 days | worldwide |
| GFS | Open-Meteo `gfs_global` | 13 km | 16 days | worldwide |
| ICON | Open-Meteo `icon_global` | 13 km | about 7 days | worldwide |

**Auto**, for the chosen day and hour:

- In Hawaii: the first of `wrf_oa`, `wrf_mo`, `wrf_hi` that contains every waypoint and the middle of the
  map and has that hour, then `best_match`. One model fills the whole screen. So a Ka'iwi Channel course uses `wrf_mo`, because it leaves the O'ahu grid.
- Elsewhere: `best_match`, which picks the finest local model by itself. Measured: about 2.5 km near
  San Diego and Vancouver, 2 km or finer in the Solent and Brittany, 5 km near Tokyo, and 9 km near
  Sydney. The page calls it "Best local model" and gives no grid size, because it can change by hour.
- With no course, the middle of the map decides instead of the waypoints.
- The day list under Auto runs as far as its longest model. Each hour in a day's
  summary uses the model that Auto would use for that hour, so it agrees with the hour slider.

A model the user picked by hand stays until they change it. If it does not cover the new place or the
chosen hour, the page says so and offers Auto. It never changes the model without a message.

## Requests

- None while the switch is off. While on: at first, on a change of day or model, and when the map stops
  on an area that is not loaded, after a pause of about 600 ms. Results stay in memory for the session.
- A drag of a waypoint sends nothing until it ends.
- At most 100 locations in one Open-Meteo request. A new request cancels the old one, and a late answer
  is ignored (the pattern in `js/search.js`).
- Requests carry only positions, times and the model. Positions are rounded to 2 decimals (about 1 km).

Facts found by testing, for the builder:

- Open-Meteo: `cell_selection=sea`, `wind_speed_unit=kn`, `timezone=auto` and `timeformat=unixtime`
  all work, as does `start_date` with `end_date`. The answer holds the real grid point, so duplicates can
  be dropped by position. One location gives an object, several give an array.
- With one model, one location outside its cover fails the whole request ("No data is available for this
  location"). With several models, one without cover is left out silently, and if one model remains its
  keys have no model suffix. Hours past the end of a model are `null`.
- PacIOOS ERDDAP: base `https://pae-paha.pacioos.hawaii.edu/erddap/griddap/`, variables `Uwind` and
  `Vwind` in m/s at 10 m, dimensions time, latitude, longitude. It allows browser requests, takes a
  stride, and answers `.json` or `.csv0`. Times are UTC. Hawaii is UTC-10 all year.
- A PacIOOS request past the end of the grid or of the time range answers 404 with a text that starts
  "Error {". The whole O'ahu grid for one day is 1.4 MB on the wire, so ask only for the area needed, with
  a stride when zoomed out.

## When something goes wrong

- Loading: the wind controls show it, and the last arrows stay only if they are for the same hour and
  model. A slow load never blocks work on the course.
- No connection, an error, a rate limit, or no answer in 20 seconds: a short message in the wind controls
  with "Try again". The course and all other tools keep working.
- Under Auto, if PacIOOS fails, the page uses `best_match` and says so.

## Tests

- Unit tests with a stubbed `fetch`: both data readers, direction from U and V, relative wind words
  (also across north), the day summary, Auto's choice, time zones, thinning, late answers.
- Page tests: no wind request before the switch, none after it is off, none on a change of hour.
- Browser checks at 390x844 and 1280x800 with both sources stubbed, dark mode by eye, and one live check
  over O'ahu, the mainland and one place abroad.
- `README.md` in the course maker says that only place searches and map tiles are sent out. Change it to
  include wind. Update the course maker section of `CLAUDE.md` in the main repo.

## Left to the builder

Module layout, the look of the arrows and their colour steps, the exact layout of the controls, thinning
method, cache keys, request format, and how leg values are fetched for legs outside the view.
