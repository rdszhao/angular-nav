"""Render the Angular Nav demo video: watch on top, the paddle on a map below.

    python3 render.py --stills     # a few PNG frames in out/ to check the look
    python3 render.py              # the full MP4 in out/angular-nav-demo.mp4

The watch screen follows onUpdate() in source/AngularNavView.mc. Map (c) OpenStreetMap contributors.
"""
import math, os, subprocess, sys
import numpy as np
from PIL import Image, ImageDraw, ImageFont, ImageFilter

import sim
from tiles import tile_xy

W, H, FPS = 1080, 1920, 30
TOTAL = 60.0                  # length of the video
INTRO, OUTRO = 1.2, 1.4       # holds before and after
ALERT_HOLD = 1.3              # the paddle waits this long while the watch shows a waypoint reached
OUT = "out"

# --- palette (the watch's own colours where it matters) ---
BG = (9, 20, 29)
INK = (230, 238, 243)
MUTED = (140, 163, 178)
BLUE = (0x1F, 0x7B, 0xFF)          # the pointer's 0055FF, lighter: it must read on the dark map
ORANGE = (0xFF, 0x55, 0x00)
ORANGE_FILL = (0xA8, 0x3C, 0x08)
VIOLET = (0xAA, 0x55, 0xFF)
VIOLET_FILL = (0x55, 0x2E, 0x88)
# the watch, white background (setTheme() in AngularNavView.mc)
W_TRACK, W_TARGET = (0x00, 0x55, 0xFF), (0xFF, 0x55, 0x00)
W_FILL, W_DARK = (0xAA, 0x55, 0xFF), (0x55, 0x00, 0xAA)
W_TICK, W_ALERT = (0x55, 0x55, 0x55), (0xFF, 0xAA, 0x00)
BLACK = (0, 0, 0)
WHITE = (255, 255, 255)

F = "fonts/"
def roboto(size, weight=700, width=100):
    f = ImageFont.truetype(F + "Roboto-var.ttf", size)
    f.set_variation_by_axes([weight, width])
    return f
def barlow(size, bold=True):
    return ImageFont.truetype(F + ("BarlowCondensed-Bold.ttf" if bold else "BarlowCondensed-SemiBold.ttf"), size)


# ---------------------------------------------------------------- watch screen (280 px units)

RAD = 140.0
CAP = 0.711                   # height of a Roboto digit, in parts of the font size
SIZES = [14 * 1.05 ** i for i in range(46)]
FONTS = {}

def font(size):
    """The watch's Roboto Condensed Bold, by its size on the 280 px screen, drawn 3 times as large."""
    key = round(size * 3)
    if key not in FONTS:
        FONTS[key] = roboto(key, 700, 75)
    return FONTS[key]

def text_w(t, size):
    return font(size).getlength(t) / 3


class Layout:
    """Sizes and places of the numbers: arrange() and place() in AngularNavView.mc."""

    def __init__(self, first, fields):
        self.first, self.rows = first, [[fields[0]], fields[1:]]
        self.step = [0, 0, 0]
        self.base = [0.0] * 3
        gap, rank = 9, [0.7, 1.0, 0.7]
        while True:
            grow = [i for i in (1, 2) if rank[i] < 9 and self.step[i] + 1 < len(SIZES)]
            if not grow:
                break
            i = min(grow, key=lambda i: self.cap(i) / rank[i])
            self.resize(i, 1)
            if not self.place(gap):
                self.resize(i, -1)
                rank[i] = 9
        while gap < 20 and self.place(gap + 1):
            gap += 1
        self.place(gap)

    def size(self, i): return SIZES[self.step[i]]
    def cap(self, i): return CAP * self.size(i)
    def under(self, part): return max([f for f in SIZES if f <= part * self.size(0)], default=SIZES[0])
    def wp(self): return self.under(0.78)
    def unit(self): return self.under(0.5)

    def resize(self, i, by):
        self.step[i] += by
        self.step[0] = self.step[2]         # the distance has the size of the two small fields

    def dist_half(self, dist, unit):
        return (text_w(dist, self.size(0)) + 2 + text_w(unit, self.unit())) / 2

    def row_w(self, texts, i):
        return sum(text_w(t, self.size(i)) for t in texts) + 13 * (len(texts) - 1)

    def place(self, gap):
        reach = lambda half: math.sqrt(107 ** 2 - half ** 2) if half < 107 else 0
        wp, dist, unit = self.first
        half = self.dist_half(dist, unit)
        b = self.cap(0) - min(RAD - 59, reach(half))
        half = reach(half + 9 + text_w(wp, self.wp()))
        b = max(b, CAP * self.wp() - half)
        self.base[0] = b
        ok = b < half
        high, low, b = b + gap, RAD, 0
        for i in (1, 2):
            half = reach(self.row_w(self.rows[i - 1], i) / 2)
            ok = ok and half > 0
            high = max(high, -half - b)
            b += self.cap(i)
            self.base[i] = b
            low = min(low, half - b)
            b += gap
        for i in (1, 2):
            self.base[i] += (high + low) / 2
        return ok and high <= low

LAYOUTS = {}


def draw_watch(st, k, alert=None):
    """The field at 280x280, drawn at k times size, as onUpdate() does on a white background. alert is
    None, or the state of the waypoint view: the turn in radians, or "finish"."""
    S = 280 * k
    im = Image.new("RGB", (S, S), W_ALERT if alert is not None else WHITE)
    d = ImageDraw.Draw(im)
    cx = cy = RAD
    P = lambda a, r: ((cx + r * math.sin(a)) * k, (cy - r * math.cos(a)) * k)

    def put(x, y, t, size, col, anchor="ls"):
        d.text((x * k, y * k), t, font=font(size * k / 3), fill=col, anchor=anchor)

    def disc(p, r, col):
        d.ellipse([p[0] - r * k, p[1] - r * k, p[0] + r * k, p[1] + r * k], fill=col)

    def poly(pts, col):
        d.polygon([(x * k, y * k) for x, y in pts], fill=col)

    if alert is not None:
        draw_alert(st, alert, put, poly)
    else:
        outer, inner = RAD - 2, RAD - 28
        T, R = st["target_rel"], st["rhumb_rel"]
        knob = P(T, outer - 13)

        def wedge(a0, a1, col):
            span = a1 - a0
            if abs(span) < 0.01:
                return
            n = max(2, int(abs(span) / 0.03) + 1)
            d.polygon([(cx * k, cy * k)] + [P(a0 + span * i / n, outer) for i in range(n + 1)], fill=col)

        def mark(a, half, tip, col):
            neck = RAD - 24
            d.polygon([P(a - half / outer, outer), P(a + half / outer, outer), P(a + half / neck, neck),
                       P(a, tip), P(a - half / neck, neck)], fill=col)

        # both gauges share the band; each part has the colour of the mark farther from the track
        a = b = 0
        if R * T > 0:
            if abs(R) > abs(T):
                a = T
            else:
                b = R
        wedge(a, R, W_FILL)
        disc(knob, 15, WHITE)
        wedge(b, T, W_TARGET)
        disc((cx * k, cy * k), inner, WHITE)
        lo, hi = min(0, R, T), max(0, R, T)
        for deg in range(-170, 181, 10):
            t = math.radians(deg)
            if abs(t - R) > 0.052:
                major = deg % 30 == 0
                col = WHITE if lo < t < hi else BLACK if major else W_TICK
                d.line([P(t, outer), P(t, outer - (12 if major else 6))], fill=col, width=3 * k)
        disc(knob, 13, W_TARGET)
        mark(R, 5.5, inner - 5, WHITE)
        mark(R, 3.5, inner - 2, W_DARK)
        # the pointer
        poly([(cx - 3, 0), (cx + 3, 0), (cx + 16, 58), (cx - 16, 58)], WHITE)
        poly([(cx, 1), (cx + 12, 55), (cx, 42), (cx - 12, 55)], W_TRACK)
        disc(knob, 8.5, BLACK)
        disc(knob, 3.4, WHITE)
        draw_numbers(st, put)

    mask = Image.new("L", (S, S), 0)
    ImageDraw.Draw(mask).ellipse([0, 0, S - 1, S - 1], fill=255)
    out = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    out.paste(im, (0, 0), mask)
    return out


def draw_numbers(st, put):
    """The distance between the waypoint behind and the next one, then speed, lap time and heart rate."""
    t = int(st["t"])
    lap = f"{t // 60}:{t % 60:02d}"         # the paddle takes about half an hour
    hr = 138 + int(14 * (1 - math.exp(-t / 300)) + 4 * math.sin(t / 40))
    texts = [f"{st['speed'] * 3.6:.1f}", lap, str(hr)]
    key = lap if len(lap) < 5 else "88:88"
    key = "".join(c if c == ":" else "8" for c in key)
    if key not in LAYOUTS:
        LAYOUTS[key] = Layout(["8", "8.88", "km"], ["88.8", key, "888"])
    lay = LAYOUTS[key]
    y = [RAD + b for b in lay.base]
    km = st["dist"] / 1000
    dist = f"{km:.2f}" if km < 0.995 else f"{km:.1f}"
    x = RAD - lay.dist_half(dist, "km")
    put(x, y[0], dist, lay.size(0), W_DARK)
    put(x + text_w(dist, lay.size(0)) + 2, y[0], "km", lay.unit(), W_DARK)
    side = lay.dist_half("8.88", "km") + 9
    done = st["done"]
    behind = st["leg"] + (1 if done else 0)
    if behind > 0:
        put(RAD - side, y[0], str(behind), lay.wp(), W_TICK, "rs")
    if not done:
        put(RAD + side, y[0], str(st["leg"] + 1), lay.wp(), W_TARGET)
    put(RAD, y[1], texts[0], lay.size(1), BLACK, "ms")
    x = RAD - lay.row_w(texts[1:], 2) / 2
    put(x, y[2], texts[1], lay.size(2), BLACK)
    put(x + text_w(texts[1], lay.size(2)) + 13, y[2], texts[2], lay.size(2), BLACK)


def draw_alert(st, turn, put, poly):
    """The view when a waypoint is reached: drawAlert() in AngularNavView.mc."""
    c = RAD
    if turn == "finish":
        put(c, c, "FINISH", 44, BLACK, "mm")
        return
    num, of = str(st["leg"] + 1), f"/{len(sim.WP)}"
    x = c - (text_w(num, 104) + text_w(of, 44)) / 2
    put(x, c - RAD * 0.42, num, 104, BLACK, "lm")
    put(x + text_w(num, 104), c - RAD * 0.42, of, 44, BLACK, "lm")
    side = 0 if abs(turn) < 0.1745 else 1 if turn > 0 else -1
    t = RAD * 0.22
    y = c + RAD * 0.14
    if side == 0:
        poly([(c, y - t), (c + t, y + t * 0.8), (c - t, y + t * 0.8)], BLACK)
    else:
        back = c - side * t * 0.8
        poly([(c + side * t, y), (back, y - t), (back, y + t)], BLACK)
    put(c, c + RAD * 0.6, "straight" if side == 0 else "right" if side > 0 else "left", 44, BLACK, "mm")


# ---------------------------------------------------------------- watch case

WATCH_C = (540, 600)
SCREEN_R = 270          # on-screen radius of the 280 px display (about 1.93x)

def draw_case():
    k = 2
    S = 760 * k
    im = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    c = S / 2
    # lugs and buttons behind the case
    for ang in (60, 120, 240, 300):
        a = math.radians(ang)
        x, y = c + 335 * k * math.sin(a), c - 335 * k * math.cos(a)
        d.rounded_rectangle([x - 26 * k, y - 26 * k, x + 26 * k, y + 26 * k], radius=10 * k, fill=(46, 50, 55))
    for ang in (50, 130, 230, 270, 310):   # five buttons like a fenix
        a = math.radians(ang)
        x, y = c + 352 * k * math.sin(a), c - 352 * k * math.cos(a)
        d.rounded_rectangle([x - 16 * k, y - 16 * k, x + 16 * k, y + 16 * k], radius=6 * k, fill=(60, 64, 70))
    # case: brushed gunmetal ring with a soft highlight
    rr = 345 * k
    for i in range(40):
        t = i / 39
        col = tuple(int(a + (b - a) * t) for a, b in zip((28, 31, 35), (72, 77, 84)))
        r = rr - i * 1.2 * k
        d.ellipse([c - r, c - r, c + r, c + r], fill=col)
    # bezel ring with engraved minute marks
    r = 318 * k
    d.ellipse([c - r, c - r, c + r, c + r], fill=(22, 24, 27))
    r = (SCREEN_R + 10) * k
    d.ellipse([c - r, c - r, c + r, c + r], fill=(6, 7, 8))
    im = im.resize((760, 760), Image.LANCZOS)
    return im


# ---------------------------------------------------------------- map

MAP_BOX = (40, 1000, 1040, 1590)      # x0, y0, x1, y1 on the frame
MPP = 156543.03392 * math.cos(math.radians(sim.LAT0)) / 2 ** 16   # metres per stitched pixel
X0T, Y0T = 4052, 28774                # stitched image origin in tiles (see tiles.py)

def stitched_px(lat, lon):
    x, y = tile_xy(lat, lon)
    return (x - X0T) * 256, (y - Y0T) * 256

def dark_chart():
    """The stitched OSM tiles restyled as a dark chart: navy water, slate land."""
    a = np.asarray(Image.open("tiles/stitched.png").convert("RGB")).astype(np.float32)
    water = np.linalg.norm(a - np.array([170, 211, 223]), axis=2) < 22
    lum = a @ np.array([0.299, 0.587, 0.114]) / 255.0
    land = np.stack([18 + 52 * lum, 30 + 56 * lum, 40 + 58 * lum], axis=2)
    out = np.where(water[..., None], np.array([11, 33, 48], np.float32), land)
    return Image.fromarray(out.clip(0, 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.6))


SX0, SY0 = stitched_px(sim.LAT0, sim.LON0)

def m_to_s(x, y):
    """Sim metres to stitched-image pixels."""
    return SX0 + x / MPP, SY0 - y / MPP


def fit(points, aspect, pad, min_w=0.0):
    """Centre and width (stitched px) of a view with this aspect (w/h) holding the points."""
    xs = [p[0] for p in points]; ys = [p[1] for p in points]
    w = max(max(xs) - min(xs) + 2 * pad, (max(ys) - min(ys) + 2 * pad) * aspect, min_w)
    return ((min(xs) + max(xs)) / 2, (min(ys) + max(ys)) / 2, w)


# ---------------------------------------------------------------- frame

INSET = (280, 176)    # overview map size, top-left of the map panel

class Renderer:
    def __init__(self, states):
        self.states = states
        self.case = draw_case()
        self.chart = dark_chart()
        self.f_title = barlow(76)
        self.f_sub = roboto(30, 500)
        self.f_leg = roboto(30, 600)
        self.f_attr = roboto(18, 500)
        self.bw, self.bh = MAP_BOX[2] - MAP_BOX[0], MAP_BOX[3] - MAP_BOX[1]
        self.trail = [m_to_s(s["x"], s["y"]) for s in states]
        self.wp = [m_to_s(*w) for w in sim.WP]
        allpts = self.trail + self.wp
        self.whole = fit(allpts, self.bw / self.bh, 150)
        ocx, ocy, ow = fit(allpts, INSET[0] / INSET[1], 120)
        oh = ow * INSET[1] / INSET[0]
        self.ov_box = (ocx - ow / 2, ocy - oh / 2, ocx + ow / 2, ocy + oh / 2)
        self.ov_base = self.chart.transform(INSET, Image.EXTENT, self.ov_box, Image.BILINEAR)
        self.cam = None

    def cam_target(self, st, pos):
        """Frame the paddler and the next waypoint, with room for both fills, below the inset."""
        top = INSET[1] + 30                     # panel band kept for the overview inset
        pts = [m_to_s(*pos), self.wp[st["leg"]]]
        cx, cy, w = fit(pts, self.bw / (self.bh - top), 170, min_w=520)
        w = min(w, self.whole[2])
        h = w * self.bh / self.bw
        cy -= top / 2 / self.bh * h
        cw, ch = self.chart.size                # stay inside the map tiles
        cx = min(max(cx, w / 2), cw - w / 2)
        cy = min(max(cy, h / 2), ch - h / 2)
        return cx, cy, w

    def frame(self, tsec, smooth=False, alert=None):
        """tsec: paddle time in seconds (float). smooth: ease the camera (for consecutive frames).
        alert: the waypoint view (see draw_watch)."""
        st_i = min(int(tsec), len(self.states) - 1)
        st = self.states[st_i]
        nxt = self.states[min(st_i + 1, len(self.states) - 1)]
        f = tsec - st_i
        pos = (st["x"] + (nxt["x"] - st["x"]) * f, st["y"] + (nxt["y"] - st["y"]) * f)
        tgt = self.cam_target(st, pos)
        if smooth and self.cam:
            e = 0.07
            self.cam = (self.cam[0] + (tgt[0] - self.cam[0]) * e, self.cam[1] + (tgt[1] - self.cam[1]) * e,
                        math.exp(math.log(self.cam[2]) + (math.log(tgt[2]) - math.log(self.cam[2])) * e))
        else:
            self.cam = tgt

        im = Image.new("RGB", (W, H), BG)
        d = ImageDraw.Draw(im)
        d.text((W / 2, 150), "ANGULAR NAV", font=self.f_title, fill=INK, anchor="mm")
        d.text((W / 2, 212), "Garmin fēnix 7X data field · Kailua, O‘ahu", font=self.f_sub, fill=MUTED, anchor="mm")
        im.paste(self.case, (WATCH_C[0] - 380, WATCH_C[1] - 380), self.case)
        scr = draw_watch(st, 3, alert).resize((SCREEN_R * 2, SCREEN_R * 2), Image.LANCZOS)
        im.paste(scr, (WATCH_C[0] - SCREEN_R, WATCH_C[1] - SCREEN_R), scr)
        self.draw_map(im, st, pos, st_i)
        y = 1690
        items = [(BLUE, "Your track"), (ORANGE, "To the next waypoint"), (VIOLET, "Rhumb line")]
        widths = [64 + d.textlength(t, font=self.f_leg) for _, t in items]
        x = W / 2 - (sum(widths) + 44 * 2) / 2
        for (col, txt), w_ in zip(items, widths):
            d.line([(x, y), (x + 44, y)], fill=col, width=8)
            d.text((x + 58, y), txt, font=self.f_leg, fill=INK, anchor="lm")
            x += w_ + 44
        return im

    def draw_map(self, im, st, pos, st_i):
        k = 2
        bw, bh = self.bw, self.bh
        cx, cy, w = self.cam
        h = w * bh / bw
        x0, y0 = cx - w / 2, cy - h / 2
        layer = self.chart.transform((bw * k, bh * k), Image.EXTENT, (x0, y0, x0 + w, y0 + h), Image.BILINEAR).convert("RGBA")
        ov = Image.new("RGBA", layer.size, (0, 0, 0, 0))
        d = ImageDraw.Draw(ov)
        L = lambda p: ((p[0] - x0) / w * bw * k, (p[1] - y0) / h * bh * k)
        wp = [L(p) for p in self.wp]
        leg = st["leg"]
        for a, b in zip(wp, wp[1:]):
            dash(d, a, b, (120, 145, 160, 150), 2 * k, 14 * k)
        tr = [L(p) for p in self.trail[: st_i + 1]] + [L(m_to_s(*pos))]
        if len(tr) > 1:
            d.line(tr, fill=(255, 255, 255, 110), width=3 * k, joint="curve")
        me = tr[-1]
        tgt, prev = wp[leg], wp[leg - 1]
        trk = st["track"]
        blue_len = 170 * k
        gap = math.dist(me, tgt)
        # orange fill at you: between your track and the line to the waypoint, out to the blue
        # line's length (or half way to the waypoint when it is close)
        r_o = min(blue_len, gap / 2)
        # violet fill: the triangle between you, the rhumb and the waypoint. Its width at you is your
        # distance off the rhumb (the watch's violet gauge), and it closes to nothing at the waypoint.
        ux, uy = tgt[0] - prev[0], tgt[1] - prev[1]
        ul = math.hypot(ux, uy)
        ux, uy = ux / ul, uy / ul
        along_ = (me[0] - prev[0]) * ux + (me[1] - prev[1]) * uy
        foot = (prev[0] + along_ * ux, prev[1] + along_ * uy)
        d.polygon([me, foot, tgt], fill=VIOLET_FILL + (220,))
        dash(d, me, foot, VIOLET + (255,), 2 * k, 8 * k)
        a_t = math.atan2(tgt[0] - me[0], -(tgt[1] - me[1]))
        sector(d, me, trk, trk + sim.norm(a_t - trk), r_o, ORANGE_FILL + (220,))
        d.line([prev, tgt], fill=VIOLET + (255,), width=5 * k)
        d.line([me, tgt], fill=ORANGE + (255,), width=5 * k)
        # track with an arrowhead
        head = 28 * k
        sx, sy = math.sin(trk), -math.cos(trk)
        tip = (me[0] + blue_len * sx, me[1] + blue_len * sy)
        neck = (tip[0] - head * sx, tip[1] - head * sy)
        d.line([me, neck], fill=BLUE + (255,), width=5 * k)
        hw = 14 * k
        d.polygon([tip, (neck[0] - hw * sy, neck[1] + hw * sx), (neck[0] + hw * sy, neck[1] - hw * sx)], fill=BLUE + (255,))
        for i, p in enumerate(wp):
            lab = str(i + 1)          # as on the watch
            r = 18 * k
            if i == leg:
                d.ellipse([p[0] - r, p[1] - r, p[0] + r, p[1] + r], fill=ORANGE + (255,), outline=BLACK + (255,), width=3 * k)
                d.text(p, lab, font=barlow(28 * k), fill=(255, 255, 255, 255), anchor="mm")
            else:
                done = i < leg
                d.ellipse([p[0] - r, p[1] - r, p[0] + r, p[1] + r], fill=(15, 42, 61, 255),
                          outline=(90, 110, 125, 255) if done else (205, 215, 222, 255), width=3 * k)
                d.text(p, lab, font=barlow(28 * k), fill=(110, 130, 145, 255) if done else (235, 240, 244, 255), anchor="mm")
        canoe(d, me, trk, k * 1.5)
        layer = Image.alpha_composite(layer, ov).resize((bw, bh), Image.LANCZOS)
        self.draw_inset(layer, st, pos, (x0, y0, x0 + w, y0 + h))
        mask = Image.new("L", (bw, bh), 0)
        ImageDraw.Draw(mask).rounded_rectangle([0, 0, bw - 1, bh - 1], radius=28, fill=255)
        im.paste(layer.convert("RGB"), (MAP_BOX[0], MAP_BOX[1]), mask)
        ImageDraw.Draw(im).text((MAP_BOX[2] - 6, MAP_BOX[3] + 12), "Map © OpenStreetMap contributors", font=self.f_attr, fill=(120, 140, 152), anchor="rt")

    def draw_inset(self, layer, st, pos, view):
        """Whole-course overview in the top-left corner, with the current view marked."""
        k = 2
        iw, ih = INSET
        ox0, oy0, ox1, oy1 = self.ov_box
        img = self.ov_base.resize((iw * k, ih * k), Image.BILINEAR).convert("RGBA")
        d = ImageDraw.Draw(img)
        O = lambda p: ((p[0] - ox0) / (ox1 - ox0) * iw * k, (p[1] - oy0) / (oy1 - oy0) * ih * k)
        d.line([O(p) for p in self.wp], fill=(170, 185, 196, 255), width=2 * k)
        st_i = min(int(st["t"]), len(self.trail) - 1)
        d.line([O(p) for p in self.trail[: st_i + 1: 3]] + [O(m_to_s(*pos))], fill=(255, 255, 255, 170), width=2 * k)
        tg = O(self.wp[st["leg"]])
        d.ellipse([tg[0] - 5 * k, tg[1] - 5 * k, tg[0] + 5 * k, tg[1] + 5 * k], fill=ORANGE + (255,))
        me = O(m_to_s(*pos))
        d.ellipse([me[0] - 5 * k, me[1] - 5 * k, me[0] + 5 * k, me[1] + 5 * k], fill=WHITE + (255,), outline=BLACK + (255,), width=k)
        a, b = O(view[:2]), O(view[2:])
        d.rectangle([a, b], outline=(255, 255, 255, 200), width=2 * k)
        img = img.resize((iw, ih), Image.LANCZOS)
        m = Image.new("L", (iw, ih), 0)
        ImageDraw.Draw(m).rounded_rectangle([0, 0, iw - 1, ih - 1], radius=14, fill=255)
        frame_ = Image.new("RGBA", (iw + 4, ih + 4), (0, 0, 0, 0))
        ImageDraw.Draw(frame_).rounded_rectangle([0, 0, iw + 3, ih + 3], radius=16, fill=(200, 212, 220, 255))
        layer.paste(frame_, (14, 14), frame_)
        layer.paste(img, (16, 16), m)


def dash(d, a, b, col, width, step):
    L_ = math.dist(a, b)
    n = max(1, int(L_ / step))
    for i in range(0, n, 2):
        p = (a[0] + (b[0] - a[0]) * i / n, a[1] + (b[1] - a[1]) * i / n)
        q = (a[0] + (b[0] - a[0]) * min(i + 1, n) / n, a[1] + (b[1] - a[1]) * min(i + 1, n) / n)
        d.line([p, q], fill=col, width=width)


def sector(d, c, a0, a1, r, col):
    span = a1 - a0
    if abs(span) < 0.01:
        return
    n = max(2, int(abs(span) / 0.04) + 1)
    d.polygon([c] + [(c[0] + r * math.sin(a0 + span * i / n), c[1] - r * math.cos(a0 + span * i / n)) for i in range(n + 1)], fill=col)


def canoe(d, c, a, k):
    """An OC1 seen from above: long hull, ama out on the left on two iako."""
    sn, cs = math.sin(a), math.cos(a)
    T = lambda x, y: (c[0] + (x * cs + y * sn) * k, c[1] + (x * sn - y * cs) * k)   # x right, y forward
    dark, white = (12, 20, 28, 255), (250, 252, 253, 255)
    hull = [(0, 42), (3, 30), (5, 12), (5, -14), (3.5, -30), (0, -36), (-3.5, -30), (-5, -14), (-5, 12), (-3, 30)]
    ama = [(-24, 26), (-22.5, 14), (-22.5, -8), (-24, -16), (-25.5, -8), (-25.5, 14)]
    for y_ in (12, -4):
        d.line([T(-4, y_), T(-23, y_)], fill=(215, 222, 228, 255), width=max(2, round(2 * k)))
    d.polygon([T(*p) for p in ama], fill=white, outline=dark, width=max(1, round(1.5 * k)))
    d.polygon([T(*p) for p in hull], fill=white, outline=dark, width=max(1, round(2 * k)))
    cx_, cy_ = T(0, 0)
    d.ellipse([cx_ - 4.5 * k, cy_ - 4.5 * k, cx_ + 4.5 * k, cy_ + 4.5 * k], fill=(15, 42, 61, 255))


# ---------------------------------------------------------------- main

def timeline(states):
    """(paddle time in seconds, waypoint view or None) for every frame. The paddle plays faster than life, so
    it waits at each waypoint: the 4 seconds of the waypoint view would be over in 4 frames."""
    last = len(states) - 1.001
    stops = [(i, states[i]["target_rel"]) for i in range(1, len(states)) if states[i]["leg"] != states[i - 1]["leg"]]
    stops += [(i, "finish") for i in range(1, len(states)) if states[i]["done"] and not states[i - 1]["done"]]
    frames = [(0.0, None)] * round(INTRO * FPS)
    hold, outro = round(ALERT_HOLD * FPS), round(OUTRO * FPS)
    n = round(TOTAL * FPS) - len(frames) - outro - hold * len(stops)
    for i in range(n):
        t = i / (n - 1) * last
        while stops and t >= stops[0][0]:
            at, turn = stops.pop(0)
            frames += [(float(at), turn)] * hold
        frames.append((t, None))
    return frames + [(last, None)] * outro


def main():
    os.makedirs(OUT, exist_ok=True)
    states = sim.run()
    r = Renderer(states)
    if "--stills" in sys.argv:
        for t in (60, 330, 700, 900, 1150, 1240, 1600, len(states) - 2):
            r.frame(t).save(f"{OUT}/still_{t:04d}.png")
        for t, turn in sorted({(t, a) for t, a in timeline(states) if a is not None}, key=lambda s: s[0]):
            r.frame(t, alert=turn).save(f"{OUT}/still_{int(t):04d}_reached.png")
        print("stills written")
        return
    times = timeline(states)
    proc = subprocess.Popen(["ffmpeg", "-y", "-loglevel", "error", "-f", "rawvideo", "-pix_fmt", "rgb24",
                             "-s", f"{W}x{H}", "-r", str(FPS), "-i", "-", "-c:v", "libx264", "-preset", "slow",
                             "-crf", "18", "-pix_fmt", "yuv420p", "-movflags", "+faststart",
                             f"{OUT}/angular-nav-demo.mp4"], stdin=subprocess.PIPE)
    for i, (t, alert) in enumerate(times):
        proc.stdin.write(r.frame(t, True, alert).tobytes())
        if i % 150 == 0:
            print(f"frame {i}/{len(times)}", flush=True)
    proc.stdin.close()
    proc.wait()
    print("done", f"{OUT}/angular-nav-demo.mp4")


if __name__ == "__main__":
    main()
