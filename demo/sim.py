"""Simulate a paddle round the demo course, and the data field's navigation at each second.

The navigation is a direct port of compute() in source/AngularNavView.mc, so the watch in the
video shows what the field would show. Positions are metres east/north of the start.
"""
import math
from course import WAYPOINTS

R = 6371000.0
LAT0, LON0 = WAYPOINTS[0]


def to_xy(lat, lon):
    return ((lon - LON0) * math.radians(1) * R * math.cos(math.radians(LAT0)), (lat - LAT0) * math.radians(1) * R)


def to_ll(x, y):
    return LAT0 + math.degrees(y / R), LON0 + math.degrees(x / (R * math.cos(math.radians(LAT0))))


WP = [to_xy(*w) for w in WAYPOINTS]


def brg(a, b):
    return math.atan2(b[0] - a[0], b[1] - a[1])


def dist(a, b):
    return math.hypot(b[0] - a[0], b[1] - a[1])


def norm(a):
    while a > math.pi:
        a -= 2 * math.pi
    while a < -math.pi:
        a += 2 * math.pi
    return a


def along(a, b, f, side_m):
    """Point a fraction f from a to b, pushed side_m to the right of the line (negative = left)."""
    x, y = a[0] + (b[0] - a[0]) * f, a[1] + (b[1] - a[1]) * f
    h = brg(a, b) + math.pi / 2
    return (x + side_m * math.sin(h), y + side_m * math.cos(h))


# The line the paddler actually steers: guide points with a pass distance each.
S, W1, W2, W3, F = WP
GUIDE = [
    along(S, W1, 0.5, -40),        # leg 1: a little north of the rhumb, clear of Flat Island
    along(S, W1, 1.0, 15),         # round waypoint 1 close
    along(W1, W2, 0.30, 260),      # leg 2: downwind run, well right of the rhumb to ride the bumps
    along(W1, W2, 0.62, 300),
    along(W1, W2, 0.88, -90),      # cross back over the rhumb
    along(W1, W2, 1.0, -20),       # round waypoint 2
    along(W2, W3, 0.5, -60),
    along(W2, W3, 1.0, -120),      # cut waypoint 3 wide on the inside
    along(W3, F, 0.45, -160),      # leg 4: home, north of the rhumb
    along(W3, F, 0.85, -40),
    F,
]


def paddle():
    """Yield one state per second: position, true heading over the water, speed."""
    x, y = S
    heading = brg(S, GUIDE[0])
    g = 0
    t = 0
    while True:
        target = GUIDE[g]
        if dist((x, y), target) < (12 if g == len(GUIDE) - 1 else 30):
            g += 1
            if g == len(GUIDE):
                return
            target = GUIDE[g]
        want = brg((x, y), target)
        turn = max(-math.radians(7), min(math.radians(7), norm(want - heading)))
        heading = norm(heading + turn)
        # a slow drift either side of where the paddler steers. Fast swell yaw is left out: at the
        # video's speed-up it would make every line on the watch flicker.
        wobble = math.radians(2) * math.sin(t / 60)
        course = heading + wobble
        speed = 3.4 + 0.35 * math.sin(t / 23) + 0.15 * math.sin(t / 3.7)
        yield {"t": t, "x": x, "y": y, "track": course, "speed": speed}
        x += speed * math.sin(course)
        y += speed * math.cos(course)
        t += 1


class Field:
    """Port of compute() in AngularNavView.mc."""

    def __init__(self, arrive=40.0, rounded_m=30.0):
        self.leg = 0              # target index; 0 is waypoint 1
        self.start = None         # where the activity started
        self.min_dist = 1e9
        self.tx = self.ty = 0.0
        self.have_track = False
        self.done = False         # the finish has been reached
        self.arrive = arrive
        self.rounded_m = rounded_m

    def compute(self, pos, track, speed):
        last = len(WP) - 1
        guard = 0
        if self.start is None:
            self.start = pos
        while self.leg < last and guard < 50:
            t = WP[self.leg]
            out_b = brg(t, WP[self.leg + 1])
            leg_b = out_b if self.leg == 0 else brg(WP[self.leg - 1], t)
            to_b = brg(pos, t)
            d = dist(pos, t)
            self.min_dist = min(self.min_dist, d)
            passed = math.cos(to_b - leg_b) < 0
            rounded = math.cos(to_b - leg_b) + math.cos(to_b - out_b) < 0 and d > self.min_dist + self.rounded_m
            if d < self.arrive or passed or rounded:
                self.leg += 1
                self.min_dist = 1e9
            else:
                break
            guard += 1
        target = WP[self.leg]
        self.done = self.done or (self.leg == last and dist(pos, target) < self.arrive)
        rhumb = brg(self.start if self.leg == 0 else WP[self.leg - 1], target)
        to_target = brg(pos, target)
        if speed > 0.7:
            sx, sy = math.sin(track), math.cos(track)
            if self.have_track:
                self.tx, self.ty = 0.5 * self.tx + 0.5 * sx, 0.5 * self.ty + 0.5 * sy
            else:
                self.tx, self.ty, self.have_track = sx, sy, True
        trk = math.atan2(self.tx, self.ty) if self.have_track else rhumb
        return {
            "leg": self.leg,
            "done": self.done,
            "target_rel": norm(to_target - trk),
            # violet gauge: distance off the rhumb, 10 degrees per 100 m up to 60, on the rhumb's side
            "rhumb_rel": math.radians(max(-60.0, min(60.0, dist(pos, target) * math.sin(norm(to_target - rhumb)) * 0.1))),
            "dist": dist(pos, target),
            "track": trk,
        }


def run():
    field = Field()
    out = []
    for s in paddle():
        s.update(field.compute((s["x"], s["y"]), s["track"], s["speed"]))
        out.append(s)
    return out


if __name__ == "__main__":
    states = run()
    print(len(states), "seconds,", round(sum(s["speed"] for s in states)), "m")
    prev = None
    for s in states:
        if s["leg"] != prev:
            print(f"t={s['t']:5d}  leg {s['leg']}  dist {s['dist']:.0f} m")
            prev = s["leg"]
    worst = max(abs(math.degrees(s["target_rel"])) for s in states)
    print("largest approach angle", round(worst), "deg")
