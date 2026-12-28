# Course maker: finer wind in California

Date: 2026-12-23. The owner asked: "get finer detail on california. go through all steps". Small change to
`2026-12-23-wind-layer-design.md`; everything there still holds unless changed here.

**Changed later the same day (owner: "yes go ahead"):** Auto uses ECMWF from 48 hours ahead, because it was closer to the
stations, although its grid is 9 km. NBM fills 18 to 48 hours and stays in the list for local detail after that.

## Intent

See local wind (gaps, lee, bays) when placing waypoints in California. The rest of the mainland USA gets the same models.

## What was found

- Auto used Open-Meteo's `best_match`. In California that is HRRR (3 km) for 48 hours, then GFS (13 km).
- No public forecast below 2.5 km was found that this page can use. NOAA's RRFS has a 1.5 km nest, but it is one 5 by 5
  degree box placed on demand, in GRIB2 files. CW3E's 1 km San Francisco Bay run was found only as plots, for research
  use. CeNCOOS lists COAMPS at 4 km. The NWS Monterey WRF page refused the request, so its 1 km data was not checked.
- Arrows skipped grid cells: at zoom 12 they stood 0.04 degrees apart, on a grid of about 0.03.
- Mean vector error in knots against 8 NDBC stations (46026, FTPC1, RCMC1, 46042, 46025, AGXC1, 46086, 46053), 30 days to
  2026-12-24, 5,458 station hours, the same hours for every model (Open-Meteo Previous Runs API):

| Days ahead | HRRR | RRFS | NBM | GFS | ECMWF |
| --- | --- | --- | --- | --- | --- |
| 0 | 3.45 | 4.91 | 4.99 | 4.89 | 4.15 |
| 1 | 6.46 | 5.80 | 5.43 | 5.50 | 4.81 |
| 2 | | 6.35 | 5.68 | 5.83 | 5.02 |
| 3 | | | 6.06 | 6.21 | 5.47 |
| 4 | | | 6.84 | 6.62 | 6.07 |
| 5 | | | 7.79 | 8.01 | 7.33 |
| 7 | | | 9.10 | 9.16 | 9.39 |

  Limits: one winter month, few stations, and scores at single points favour smooth models. It says nothing about summer
  sea breezes. Day 0 is mostly the newest run, so it favours HRRR, which runs every hour.

## Approaches

1. **Only reorder Auto and tighten the arrows** (picked). No new source, no server. 2.5 to 3 km to day 11.
2. **ECMWF after day 1.** Closest to the stations up to day 5, but 9 km: the opposite of what was asked. It stays one tap away.
3. **A scheduled job that reads the 1.5 km nest.** The nest is often elsewhere, and somebody must run the job.

## Design

- Auto in the mainland USA: HRRR for the next 18 hours (its hourly runs reach that far), then NBM to 48 hours, then ECMWF, then `best_match`. RRFS stays
  in the list, but not in Auto: NBM is finer and scored better.
- As in Hawaii, a model must hold every waypoint and the middle of the map.
- Arrow steps are 0.02 and 0.03 degrees and their doublings, chosen separately north-south and east-west, about 56 px apart at least and
  never closer than the grid. At zoom 12 every NBM cell shows. Hawaii gets this too.
- At most 80 arrows and 40 leg positions in one request (it was 60 and 40).

## Tests

Auto's order and its 18 hours, the outline of the mainland, arrow spacing at California's latitude, separate PacIOOS strides, the
browser checks, and a live check in San Francisco Bay and Southern California.
