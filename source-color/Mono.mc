using Toybox.Graphics;

// Colour screens: the full design.
const MONO = false;

// A filled wedge from the centre between angles a0 and a1. Drawn as a fan of slices of up to 6
// steps: the points of one wide wedge would take over 2 KB, which small watches do not have.
function fillGap(v, dc, a0, a1, r, color) {
    var span = a1 - a0;
    if (absf(span) < 0.01) {
        return;
    }
    var steps = (absf(span) / 0.09).toNumber() + 1;
    dc.setColor(color, Graphics.COLOR_TRANSPARENT);
    for (var from = 0; from < steps; from += 6) {
        var n = steps - from < 6 ? steps - from : 6;
        var pts = new [n + 2];
        pts[0] = [v.cx, v.cy];
        for (var i = 0; i <= n; i++) {
            var a = a0 + span * (from + i) / steps;
            pts[i + 1] = [ v.px(a, r), v.py(a, r) ];
        }
        dc.fillPolygon(pts);
    }
}

// The rhumb gauge: a solid grey line with an outline.
function rhumbLine(v, dc, a, r1, halfW) {
    v.outlinedBar(dc, a, 0, r1, halfW, v.mRhumbC);
}
