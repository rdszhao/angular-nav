using Toybox.Graphics;
using Toybox.Math;

// Black-and-white screens (Instinct, Descent G1): patterns instead of colours.
const MONO = true;

// Fills between angles a0 and a1: radial hatching for the approach angle, dots for the rhumb
// gauge.
function fillGap(v, dc, a0, a1, r, color) {
    var span = a1 - a0;
    var hatch = color == AngularNavView.C_TARGET_FILL;
    var n = (absf(span) / (hatch ? 0.12 : 0.1)).toNumber();
    dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
    for (var i = 1; i <= n; i++) {
        var a = a0 + span * i / (n + 1);
        var s = r * Math.sin(a);
        var c = r * Math.cos(a);
        if (hatch) {
            dc.drawLine(v.cx + 0.3 * s, v.cy - 0.3 * c, v.cx + s, v.cy - c);
        } else {
            for (var f = 0.45; f < 1.0; f += 0.18) {
                dc.fillCircle(v.cx + f * s, v.cy - f * c, v.outW);
            }
        }
    }
}

// The rhumb gauge: a dashed white line with a black outline.
function rhumbLine(v, dc, a, r1, halfW) {
    var r0 = v.rad * 0.25;
    var dash = (r1 - r0) / 7.0;
    for (var i = 0; i < 7; i += 2) {
        v.outlinedBar(dc, a, r0 + dash * i, r0 + dash * (i + 1), halfW, Graphics.COLOR_WHITE);
    }
}
