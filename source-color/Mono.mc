// Colour screens: the full design.
const MONO = false;

// The gauge of the distance off the rhumb, between angles a0 and a1.
function gaugeFill(v, dc, a0, a1, r) {
    v.wedge(dc, a0, a1, r, v.mRhumbFill);
}
