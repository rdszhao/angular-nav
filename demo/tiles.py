"""Fetch and stitch OpenStreetMap tiles for the demo area (zoom 16). Map data (c) OpenStreetMap contributors."""
import math, os, time, urllib.request
from PIL import Image

Z = 16
BBOX = (21.372, -157.738, 21.418, -157.682)   # south, west, north, east

def tile_xy(lat, lon, z=Z):
    n = 2 ** z
    x = (lon + 180) / 360 * n
    y = (1 - math.asinh(math.tan(math.radians(lat))) / math.pi) / 2 * n
    return x, y

def fetch():
    s, w, n, e = BBOX
    x0, y0 = map(int, tile_xy(n, w)); x1, y1 = map(int, tile_xy(s, e))
    for x in range(x0, x1 + 1):
        for y in range(y0, y1 + 1):
            path = f"tiles/{Z}_{x}_{y}.png"
            if os.path.exists(path):
                continue
            req = urllib.request.Request(f"https://tile.openstreetmap.org/{Z}/{x}/{y}.png",
                                         headers={"User-Agent": "angnav-demo-video/1.0 (one-off render; rdszhao)"})
            open(path, "wb").write(urllib.request.urlopen(req, timeout=20).read())
            time.sleep(0.3)
    return x0, y0, x1, y1

def stitch():
    x0, y0, x1, y1 = fetch()
    im = Image.new("RGB", ((x1 - x0 + 1) * 256, (y1 - y0 + 1) * 256))
    for x in range(x0, x1 + 1):
        for y in range(y0, y1 + 1):
            im.paste(Image.open(f"tiles/{Z}_{x}_{y}.png").convert("RGB"), ((x - x0) * 256, (y - y0) * 256))
    im.save("tiles/stitched.png")
    return x0, y0

if __name__ == "__main__":
    print(stitch())
