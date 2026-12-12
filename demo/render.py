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
RUN_SECONDS = 56.2            # the paddle plays over this much video (60 s in all)
INTRO, OUTRO = 1.2, 2.6       # holds before and after
OUT = "out"

# --- palette (the watch's own colours where it matters) ---
BG = (9, 20, 29)
INK = (230, 238, 243)
MUTED = (140, 163, 178)
BLUE = (0x55, 0xAA, 0xFF)
ORANGE = (0xFF, 0xAA, 0x00)
ORANGE_FILL = (0xAA, 0x55, 0x00)
GREY = (0xAA, 0xAA, 0xAA)
GREY_FILL = (0x55, 0x55, 0x55)
RED = (0xFF, 0x55, 0x55)
BLACK = (0, 0, 0)
WHITE = (255, 255, 255)

F = "fonts/"
def roboto(size, weight=700):
    f = ImageFont.truetype(F + "Roboto-var.ttf", size)
    f.set_variation_by_axes([weight, 100])   # axes: weight, width
    return f
def barlow(size, bold=True):
    return ImageFont.truetype(F + ("BarlowCondensed-Bold.ttf" if bold else "BarlowCondensed-SemiBold.ttf"), size)


# ---------------------------------------------------------------- watch screen (280 px units)

def draw_watch(st, k):
    """The field at 280x280, drawn at k times size. st is a sim state (or None for no fix)."""
    S = 280 * k
    im = Image.new("RGB", (S, S), BLACK)
    d = ImageDraw.Draw(im)
    cx = cy = 140.0
    rad = 140.0
    ring_w = 15
    inner = rad - ring_w
    P = lambda a, r: ((cx + r * math.sin(a)) * k, (cy - r * math.cos(a)) * k)

    def bar(a, r0, r1, half, col):
        ox, oy = half * math.cos(a) * k, half * math.sin(a) * k
        x0, y0 = P(a, r0); x1, y1 = P(a, r1)
        d.polygon([(x0 - ox, y0 - oy), (x1 - ox, y1 - oy), (x1 + ox, y1 + oy), (x0 + ox, y0 + oy)], fill=col)

    def outlined(a, r0, r1, half, col):
        bar(a, r0, r1 + 1, half + 1, BLACK)
        bar(a, r0, r1, half, col)

    def wedge(a0, a1, r, col):
        span = a1 - a0
        if abs(span) < 0.01:
            return
        n = max(2, int(abs(span) / 0.03) + 1)
        d.polygon([(cx * k, cy * k)] + [P(a0 + span * i / n, r) for i in range(n + 1)], fill=col)

    # scale: grey ticks every 10 degrees down to the horizontal
    for deg in range(-90, 91, 10):
        a = math.radians(deg)
        major = deg % 30 == 0
        ln = ring_w * (0.64 if major else 0.36)
        d.line([P(a, rad - 2), P(a, rad - 2 - ln)], fill=GREY if major else GREY_FILL, width=2 * k)

    line_half = 3
    line_end = rad - 2
    if st:
        T, Rr = st["target_rel"], st["rhumb_rel"]
        if Rr * T > 0 and abs(Rr) < abs(T):
            wedge(0, Rr, inner, GREY_FILL); wedge(Rr, T, inner, ORANGE_FILL)
        else:
            wedge(T, T + sim.norm(Rr - T), inner, GREY_FILL); wedge(0, T, inner, ORANGE_FILL)
        outlined(Rr, 0, line_end, line_half - 1, GREY)
        bar(Rr, inner + 1, rad - 1, 4, BLACK)
        bar(Rr, inner + 3, rad - 3, 2, GREY)
        outlined(T, 0, line_end, line_half, ORANGE)
    outlined(0, 0, line_end, line_half, BLUE)
    d.polygon([(cx * k, (cy - rad) * k), ((cx - 9) * k, (cy - rad + ring_w) * k), ((cx + 9) * k, (cy - rad + ring_w) * k)], fill=BLACK)
    d.polygon([(cx * k, (cy - rad + 5) * k), ((cx - 5) * k, (cy - rad + ring_w - 2) * k), ((cx + 5) * k, (cy - rad + ring_w - 2) * k)], fill=BLUE)
    if st:
        bx, by = P(st["target_rel"], rad - ring_w / 2)
        for r, col in ((8, BLACK), (7, ORANGE), (2, BLACK)):
            d.ellipse([bx - r * k, by - r * k, bx + r * k, by + r * k], fill=col)

    # red notched arrow
    s = rad / 260
    tip, base, notch, hb = cy - 38 * s, cy + 30 * s, cy + 14 * s, 30 * s
    sc = lambda pts: [(x * k, y * k) for x, y in pts]
    d.polygon(sc([(cx, tip - 4), (cx - hb - 3, base + 2), (cx + hb + 3, base + 2)]), fill=BLACK)
    d.polygon(sc([(cx, tip), (cx - hb, base), (cx, notch)]), fill=RED)
    d.polygon(sc([(cx, tip), (cx + hb, base), (cx, notch)]), fill=RED)

    if st:
        # nav row
        y = cy + rad * 0.235
        f_big, f_small = roboto(28 * k), roboto(21 * k)
        angle = f"{round(abs(math.degrees(st['target_rel'])))}°"
        m = st["dist"]
        dist_txt = f"{m / 1000:.1f}" if m >= 1000 else str(int(m / 10) * 10)
        wa = d.textlength(angle, font=f_big) / k
        wd = d.textlength(dist_txt, font=f_small) / k
        arrow_w, gap = 14, 14
        x = cx - (wa + gap + arrow_w + 4 + wd) / 2
        d.text((x * k, y * k), angle, font=f_big, fill=ORANGE, anchor="lm")
        x += wa + gap
        tone = ORANGE if m < 500 else GREY
        if st["next_rel"] is not None:
            a = st["next_rel"]; sn, cs = math.sin(a), math.cos(a)
            ax = x + arrow_w / 2
            shape = [(0, 7), (5, 1), (1.5, 1), (1.5, -7), (-1.5, -7), (-1.5, 1), (-5, 1)]
            d.polygon([((ax + px * cs + py * sn) * k, (y + px * sn - py * cs) * k) for px, py in shape], fill=tone)
        x += arrow_w + 4
        d.text((x * k, y * k), dist_txt, font=f_small, fill=tone, anchor="lm")
        # three data fields: speed, lap time, heart rate
        fn = barlow(41 * k)
        t = int(st["t"])
        lap = f"{t // 60}:{t % 60:02d}" if t < 3600 else f"{t // 3600}:{t % 3600 // 60:02d}:{t % 60:02d}"
        hr = 138 + int(14 * (1 - math.exp(-t / 300)) + 4 * math.sin(t / 40))
        for txt, (fx, fy) in ((f"{st['speed'] * 3.6:.1f}", (cx - rad * 0.42, cy + rad * 0.48)),
                              (lap, (cx + rad * 0.42, cy + rad * 0.48)),
                              (str(hr), (cx, cy + rad * 0.755))):
            d.text((fx * k, fy * k), txt, font=fn, fill=WHITE, anchor="mm")
    else:
        d.text((cx * k, (cy + rad * 0.235) * k), "NO GPS", font=roboto(21 * k), fill=WHITE, anchor="mm")

    mask = Image.new("L", (S, S), 0)
    ImageDraw.Draw(mask).ellipse([0, 0, S - 1, S - 1], fill=255)
    out = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    out.paste(im, (0, 0), mask)
    return out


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

    def frame(self, tsec, smooth=False):
        """tsec: paddle time in seconds (float). smooth: ease the camera (for consecutive frames)."""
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
        scr = draw_watch(st, 3).resize((SCREEN_R * 2, SCREEN_R * 2), Image.LANCZOS)
        im.paste(scr, (WATCH_C[0] - SCREEN_R, WATCH_C[1] - SCREEN_R), scr)
        self.draw_map(im, st, pos, st_i)
        y = 1690
        items = [(BLUE, "Your track"), (ORANGE, "To the next waypoint"), (GREY, "Rhumb line")]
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
        # grey fill: the triangle between you, the rhumb and the waypoint. Its width at you is your
        # distance off the rhumb (the watch's grey gauge), and it closes to nothing at the waypoint.
        ux, uy = tgt[0] - prev[0], tgt[1] - prev[1]
        ul = math.hypot(ux, uy)
        ux, uy = ux / ul, uy / ul
        along_ = (me[0] - prev[0]) * ux + (me[1] - prev[1]) * uy
        foot = (prev[0] + along_ * ux, prev[1] + along_ * uy)
        d.polygon([me, foot, tgt], fill=GREY_FILL + (220,))
        dash(d, me, foot, GREY + (255,), 2 * k, 8 * k)
        a_t = math.atan2(tgt[0] - me[0], -(tgt[1] - me[1]))
        sector(d, me, trk, trk + sim.norm(a_t - trk), r_o, ORANGE_FILL + (220,))
        d.line([prev, tgt], fill=GREY + (255,), width=5 * k)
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
            lab = "S" if i == 0 else "F" if i == len(wp) - 1 else str(i)
            r = 18 * k
            if i == leg:
                d.ellipse([p[0] - r, p[1] - r, p[0] + r, p[1] + r], fill=ORANGE + (255,), outline=BLACK + (255,), width=3 * k)
                d.text(p, lab, font=barlow(28 * k), fill=(40, 24, 0, 255), anchor="mm")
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

def timeline(n_states):
    """Paddle time in seconds for every frame, with holds at both ends."""
    frames = []
    for i in range(round(INTRO * FPS)):
        frames.append(0.0)
    n = round(RUN_SECONDS * FPS)
    for i in range(n):
        frames.append(i / (n - 1) * (n_states - 1.001))
    for i in range(round(OUTRO * FPS)):
        frames.append(n_states - 1.001)
    return frames


def main():
    os.makedirs(OUT, exist_ok=True)
    states = sim.run()
    r = Renderer(states)
    if "--stills" in sys.argv:
        for t in (60, 330, 700, 900, 1150, 1240, 1600, len(states) - 2):
            r.frame(t).save(f"{OUT}/still_{t:04d}.png")
        print("stills written")
        return
    times = timeline(len(states))
    proc = subprocess.Popen(["ffmpeg", "-y", "-loglevel", "error", "-f", "rawvideo", "-pix_fmt", "rgb24",
                             "-s", f"{W}x{H}", "-r", str(FPS), "-i", "-", "-c:v", "libx264", "-preset", "slow",
                             "-crf", "18", "-pix_fmt", "yuv420p", "-movflags", "+faststart",
                             f"{OUT}/angular-nav-demo.mp4"], stdin=subprocess.PIPE)
    for i, t in enumerate(times):
        proc.stdin.write(r.frame(t, smooth=True).tobytes())
        if i % 150 == 0:
            print(f"frame {i}/{len(times)}", flush=True)
    proc.stdin.close()
    proc.wait()
    print("done", f"{OUT}/angular-nav-demo.mp4")


if __name__ == "__main__":
    main()
