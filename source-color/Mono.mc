using Toybox.Graphics;

// Colour screens: the full design.
const MONO = false;

// A filled wedge from the centre between angles a0 and a1.
function fillGap(v, dc, a0, a1, r, color) {
    var span = a1 - a0;
    if (absf(span) < 0.01) {
        return;
    }
    var steps = (absf(span) / 0.09).toNumber() + 1;
    if (steps > 60) {
        steps = 60;
    }
    var pts = new [steps + 2];
    pts[0] = [v.cx, v.cy];
    for (var i = 0; i <= steps; i++) {
        var a = a0 + span * i / steps;
        pts[i + 1] = [ v.px(a, r), v.py(a, r) ];
    }
    dc.setColor(color, Graphics.COLOR_TRANSPARENT);
    dc.fillPolygon(pts);
}

// The rhumb gauge: a solid grey line with a black outline.
function rhumbLine(v, dc, a, r1, halfW) {
    v.outlinedBar(dc, a, 0, r1, halfW, AngularNavView.C_RHUMB);
}
