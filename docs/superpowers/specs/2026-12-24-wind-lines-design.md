# Moving wind lines on the course maker

**Intent.** The owner asked for the Windy API. It costs 990 EUR a year for a public page, public pages may not use its ECMWF,
and it needs its own Leaflet 1.4 map. The owner chose the look without the service: moving lines on our own map.

**Goals.** See the flow of the wind around headlands and channels at a glance. No new requests, no cost, no change to taps,
waypoints, arrows or numbers. **Not goals:** waves, currents, a colour map, a setting.

## Approaches
1. A link to Windy. Free, but the course does not show there.
2. The Windy map in the page. Paid, no ECMWF, and the course tools must move to it.
3. **Chosen by the owner:** our own lines, from the forecast already loaded.

## How
- `js/windflow.js`, a canvas in its own pane under the arrows and the course; it takes no taps.
- The wind between forecast points is blended from the points near it. It adds no detail: the arrows stay the real values.
  Where no point is near (about two spacings), there are no lines.
- Lines go where the wind goes, faster and darker with more wind. In a calm nothing moves.
- About 30 frames a second. Nothing runs while wind is off or the page is hidden. A phone set to reduce motion gets no lines.
- No canvas in the browser: arrows only, as before.

## Checks
Unit tests: direction, speed, blend, gaps, calm, start and stop. Browser: lines draw and move, taps still add points, nothing
runs after the switch is off. Frame time on a slowed processor.
