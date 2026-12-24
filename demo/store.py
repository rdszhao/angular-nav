"""Make the pictures and the wide video for the Connect IQ store page.

    uv run --no-project --with pillow --with numpy python store.py            # pictures, in ../docs/store/media/
    uv run --no-project --with pillow --with numpy python store.py --video    # also out/angular-nav-wide.mp4 and .gif

The watch is drawn by render.py, as in the demo video. media/src/course-maker.png is a capture of the public
course maker page (390 x 780 at 2x). Screenshots stay under 150 KB: no store screenshot seen is larger.
"""
import math, os, subprocess, sys
from PIL import Image, ImageDraw, ImageFilter

import render as R
import sim

MEDIA = "../docs/store/media/"
NAVY, PANEL = R.BG, (15, 42, 61)


def state(target, rhumb, dist, leg=2, speed=3.5, t=272, done=False):
    return dict(target_rel=math.radians(target), rhumb_rel=math.radians(rhumb), dist=dist, leg=leg,
                speed=speed, t=t, done=done)


def dial(st, size, alert=None, black=False):
    """The watch screen, size px across. black: setTheme() with the black background."""
    keep = {n: getattr(R, n) for n in ("WHITE", "BLACK", "W_TRACK", "W_DARK", "W_TICK", "draw_numbers")}
    if black:
        R.WHITE, R.BLACK = keep["BLACK"], keep["WHITE"]
        R.W_TRACK, R.W_DARK, R.W_TICK = (0, 0xAA, 0xFF), keep["WHITE"], (0xAA,) * 3
        def numbers(st, put):
            R.W_DARK = R.W_FILL            # the distance is the light violet, the bar stays white
            keep["draw_numbers"](st, put)
        R.draw_numbers = numbers
    try:
        im = R.draw_watch(st, max(3, math.ceil(size * 2 / 280)), alert)
    finally:
        for n, v in keep.items():
            setattr(R, n, v)
    return im.resize((size, size), Image.LANCZOS)


def watch(im, c, r, *a, **k):
    """A watch with its case, the screen r px in radius, centred on c."""
    s = round(760 * r / R.SCREEN_R)
    case = R.draw_case().resize((s, s), Image.LANCZOS)
    im.paste(case, (round(c[0] - s / 2), round(c[1] - s / 2)), case)
    d = dial(*a, 2 * r, **k)
    im.paste(d, (c[0] - r, c[1] - r), d)


def caption(im, text, size=44, y=44):
    while R.barlow(size).getlength(text) > im.width - 44:
        size -= 1
    ImageDraw.Draw(im).text((im.width / 2, y), text, font=R.barlow(size), fill=R.INK, anchor="mm")


def legend(im, items, y, size=19, gap=22):
    d, f = ImageDraw.Draw(im), R.roboto(size, 600)
    w = [size * 1.6 + d.textlength(t, font=f) for _, t in items]
    x = (im.width - sum(w) - gap * (len(items) - 1)) / 2
    for (col, t), wi in zip(items, w):
        d.line([(x, y), (x + size * 1.1, y)], fill=col, width=max(4, size // 4))
        d.text((x + size * 1.6, y), t, font=f, fill=R.INK, anchor="lm")
        x += wi + gap


LEGEND = [(R.BLUE, "Your track"), (R.ORANGE, "To the next waypoint"), (R.VIOLET, "Rhumb line")]


def square(text):
    im = Image.new("RGB", (500, 500), NAVY)
    caption(im, text)
    return im


def map_panel(rend, t, size, box=(0, 0)):
    """The map of the demo video at paddle time t, w x h."""
    im = Image.new("RGB", (size[0], size[1] + 40), NAVY)
    set_map((0, 0, size[0], size[1]), rend)
    st = rend.states[t]
    rend.cam = rend.cam_target(st, (st["x"], st["y"]))
    rend.draw_map(im, st, (st["x"], st["y"]), t)
    return im


def set_map(box, rend):
    R.MAP_BOX = box
    rend.bw, rend.bh = box[2] - box[0], box[3] - box[1]
    rend.whole = R.fit(rend.trail + rend.wp, rend.bw / rend.bh, 150)


def screenshots(rend):
    a = square("STEER BY ANGLES")
    watch(a, (250, 264), 146, state(52, 20, 1200))
    legend(a, LEGEND, 472, 17, 16)

    b = square("SEE HOW FAR YOU ARE OFF THE LINE")
    big = map_panel(rend, 480, (1000, 640))
    m = big.resize((500, 340), Image.LANCZOS)
    b.paste(m.crop((0, 0, 500, 340)), (0, 90))
    watch(b, (388, 200), 78, rend.states[480])
    legend(b, LEGEND, 470, 17, 16)

    c = square("BUZZ AND TURN AT EACH WAYPOINT")
    watch(c, (250, 280), 152, state(70, 20, 1200), alert=math.radians(70))

    d = square("MAKE YOUR COURSE ON YOUR PHONE")
    shot = Image.open(MEDIA + "src/course-maker.png").convert("RGB")
    h = 392; w = round(shot.width * h / shot.height)
    shot = shot.resize((w, h), Image.LANCZOS)
    x = 250 - w // 2
    dr = ImageDraw.Draw(d)
    dr.rounded_rectangle([x - 9, 82, x + w + 8, 82 + h + 17], radius=24, fill=(46, 50, 55))
    mask = Image.new("L", shot.size, 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, w - 1, h - 1], radius=16, fill=255)
    d.paste(shot, (x, 91), mask)

    e = square("WHITE FOR FULL SUN, OR BLACK")
    st = state(-38, 24, 860, leg=3)
    watch(e, (140, 215), 102, st)
    watch(e, (360, 356), 102, st, black=True)
    for n, im in enumerate((a, b, c, d, e), 1):
        yield f"screenshot-{n}.png", im


def hero(rend, w, h):
    """The course on the chart behind the name, with the watch on the right."""
    im = Image.new("RGB", (w, h), NAVY)
    set_map((0, 0, w, h), rend)
    st = rend.states[480]
    cx, cy, vw = R.fit([R.m_to_s(st["x"], st["y"])] + rend.wp[1:4], w / h, 60)
    rend.cam = (cx, cy, vw)
    chart = rend.chart.transform((w, h), Image.EXTENT, (cx - vw / 2, cy - vw * h / w / 2, cx + vw / 2, cy + vw * h / w / 2), Image.BILINEAR)
    im = Image.blend(im, chart, 0.55)
    ov = Image.new("RGBA", (w * 2, h * 2), (0, 0, 0, 0))
    d = ImageDraw.Draw(ov)
    P = lambda p: ((p[0] - cx + vw / 2) / vw * w * 2, (p[1] - cy + vw * h / w / 2) / vw * w * 2)
    d.line([P(p) for p in rend.wp], fill=R.VIOLET + (130,), width=8)
    for p in map(P, rend.wp):
        d.ellipse([p[0] - 14, p[1] - 14, p[0] + 14, p[1] + 14], fill=R.VIOLET + (190,))
    ov = ov.resize((w, h), Image.LANCZOS)
    im.paste(ov, (0, 0), ov)
    shade = Image.linear_gradient("L").rotate(90).resize((w, h))          # dark behind the words
    im = Image.composite(im, Image.new("RGB", (w, h), NAVY), shade.point(lambda v: min(255, int(v * 1.25))))
    r = round(h * 0.345)
    watch(im, (round(w * 0.745), h // 2), r, state(52, 20, 1200))
    d = ImageDraw.Draw(im)
    x = round(w * 0.055)
    d.text((x, h * 0.40), "ANGULAR NAV", font=R.barlow(round(h * 0.17)), fill=R.INK, anchor="lm")
    d.text((x, h * 0.55), "Paddle ocean courses by angles", font=R.roboto(round(h * 0.047), 500), fill=(190, 206, 217), anchor="lm")
    d.text((x, h - 22), "Map © OpenStreetMap contributors", font=R.roboto(16, 500), fill=(120, 140, 152), anchor="lm")
    return im


def icon():
    """500 x 500, no text, no black or transparent background (Garmin's icon rules)."""
    k = 3
    im = Image.new("RGB", (500 * k, 500 * k), PANEL)
    d = ImageDraw.Draw(im)
    c = 250 * k
    P = lambda a, r: (c + r * k * math.sin(math.radians(a)), c - r * k * math.cos(math.radians(a)))
    disc = lambda p, r, col: d.ellipse([p[0] - r * k, p[1] - r * k, p[0] + r * k, p[1] + r * k], fill=col)
    band = lambda a, b, col: d.polygon([P(a + (b - a) * i / 60, 226) for i in range(61)] + [P(b - (b - a) * i / 60, 158) for i in range(61)], fill=col)
    disc((c, c), 226, R.WHITE)
    band(0, 72, R.W_TARGET)
    disc(P(72, 192), 34, R.W_TARGET)
    band(-40, 0, R.W_FILL)
    d.polygon([P(-43, 226), P(-37, 226), P(-36, 158), P(-40, 146), P(-44, 158)], fill=R.W_DARK)
    for a in range(0, 360, 30):
        if not (-44 < a < 90 or a > 316):
            d.line([P(a, 226), P(a, 196)], fill=R.BLACK, width=9 * k)
    disc(P(72, 192), 21, R.BLACK)
    disc(P(72, 192), 9, R.WHITE)
    pt = lambda x, y: ((250 + x) * k, (250 + y) * k)
    d.polygon([pt(0, -122), pt(84, 118), pt(0, 62), pt(-84, 118)], fill=R.W_TRACK)
    return im.resize((500, 500), Image.LANCZOS)


class Wide(R.Renderer):
    """The demo video as 1920 x 1080: the watch on the left, the map on the right."""
    def __init__(self, states):
        super().__init__(states)
        set_map((830, 190, 1860, 890), self)

    def frame(self, tsec, smooth=False, alert=None):
        keep = R.W, R.H, R.WATCH_C
        im = super().frame(tsec, smooth, alert).crop((0, 0, 1, 1))      # moves the camera
        im = Image.new("RGB", (1920, 1080), NAVY)
        d = ImageDraw.Draw(im)
        i = min(int(tsec), len(self.states) - 1)
        st, nxt, f = self.states[i], self.states[min(i + 1, len(self.states) - 1)], tsec - i
        pos = tuple(st[a] + (nxt[a] - st[a]) * f for a in "xy")
        im.paste(self.case, (420 - 380, 540 - 380), self.case)
        scr = R.draw_watch(st, 3, alert).resize((540, 540), Image.LANCZOS)
        im.paste(scr, (150, 270), scr)
        d.text((830, 116), "ANGULAR NAV", font=self.f_title, fill=R.INK, anchor="lm")
        d.text((1860, 124), "Garmin fēnix 7X data field · Kailua, O‘ahu", font=self.f_sub, fill=R.MUTED, anchor="rm")
        self.draw_map(im, st, pos, i)
        x = 830
        for col, t in LEGEND:
            d.line([(x, 975), (x + 44, 975)], fill=col, width=8)
            d.text((x + 58, 975), t, font=self.f_leg, fill=R.INK, anchor="lm")
            x += 58 + d.textlength(t, font=self.f_leg) + 60
        return im


def video(states):
    w = Wide(states)
    times = R.timeline(states)
    out = "out/angular-nav-wide.mp4"
    p = subprocess.Popen(["ffmpeg", "-y", "-loglevel", "error", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", "1920x1080",
                          "-r", str(R.FPS), "-i", "-", "-c:v", "libx264", "-preset", "slow", "-crf", "18",
                          "-pix_fmt", "yuv420p", "-movflags", "+faststart", out], stdin=subprocess.PIPE)
    for t, alert in times:
        p.stdin.write(w.frame(t, True, alert).tobytes())
    p.stdin.close()
    assert p.wait() == 0
    # the ten seconds round the second waypoint reached, for a README or a chat
    at = [i for i, (_, a) in enumerate(times) if a not in (None, "finish")]
    second = next(i for i, j in zip(at[1:], at) if i - j > 1) / R.FPS
    subprocess.check_call(["ffmpeg", "-y", "-loglevel", "error", "-ss", f"{second - 6:.2f}", "-t", "10", "-i", out, "-vf",
                           "fps=12,scale=960:-1:flags=lanczos,split[a][b];[a]palettegen=max_colors=96[p];[b][p]paletteuse=dither=none",
                           MEDIA + "angular-nav.gif"])
    print("written", out)


def main():
    os.makedirs(MEDIA + "src", exist_ok=True)
    states = sim.run()
    rend = R.Renderer(states)
    pics = list(screenshots(rend)) + [("hero-1440x720.png", hero(rend, 1440, 720)),
                                      ("video-thumbnail-1280x720.png", hero(rend, 1280, 720)), ("icon-500.png", icon())]
    for name, im in pics:
        im.save(MEDIA + name, optimize=True)
        kb = os.path.getsize(MEDIA + name) / 1024
        print(f"{name} {im.width}x{im.height} {kb:.0f} KB")
        assert not name.startswith("screenshot") or kb < 150, name
    if "--still" in sys.argv:
        w = Wide(states)
        w.frame(480).save("out/wide_still.png")
        w.frame(1248, alert=1.2).save("out/wide_still_alert.png")
    if "--video" in sys.argv:
        video(states)


if __name__ == "__main__":
    main()
