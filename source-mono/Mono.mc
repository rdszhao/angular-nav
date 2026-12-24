// Black-and-white screens (Instinct, Descent G1): patterns instead of colours.
const MONO = true;

// The gauge of the distance off the rhumb, between angles a0 and a1: stripes, where the approach
// angle is solid.
function gaugeFill(v, dc, a0, a1, r) {
    var span = a1 - a0;
    var n = (absf(span) / 0.1).toNumber();
    for (var i = 1; i <= n; i++) {
        v.bar(dc, a0 + span * i / (n + 1), 0, r, 0.036 * r, v.mFg);
    }
}
