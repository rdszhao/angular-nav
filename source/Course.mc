using Toybox.Math;
using Toybox.System;

// The course as a list of waypoints, read from a plain point list. Every point is a waypoint,
// except one under 10 m from the previous one.
//
// Memory: waypoints are kept as two flat arrays of 32-bit Floats, metres east (x) and north (y) of
// the first point, about 8 bytes each. Positions are converted with east() and north(). Bearings
// are radians clockwise from north on this flat plane, which is what the field has always used.
class Course {

    const EARTH_R = 6371000.0d;
    const DEG = 0.017453292519943295d;  // radians per degree
    const MOST = 64;                    // most waypoints kept: older watches have little memory
    const WIN = 256;                    // characters read at a time; longer than any point

    var mX = [];        // waypoints, metres east of the origin
    var mY = [];        // waypoints, metres north of the origin
    var mLat0 = 0.0d;   // origin, radians
    var mLon0 = 0.0d;
    var mCos0 = 1.0d;

    // working state while a course is being read
    var mSpacing = 10.0;
    var mLastX = null;
    var mLastY = 0.0;

    function initialize() {
    }

    // text is a plain list "lat,lon;lat,lon;..." in decimal degrees.
    //
    // The text is read in short windows with the native find() and toDouble(): the cost is a few
    // hundred bytecodes per point, not per character (the watchdog allows 120,000 in all on older
    // watches), and there is never a second copy of the whole text.
    function load(text) {
        mX = [];
        mY = [];
        mSpacing = 10.0;
        mLastX = null;
        text = text.toString();
        if (text.find("<") != null) {   // GPX or other markup: some of its numbers could pass as points
            return;
        }

        var n = text.length();
        var p = 0;
        while (p < n) {
            var end = p + WIN < n ? p + WIN : n;
            var w = text.substring(p, end);
            var e = w.find(";");
            if (e == null) {
                if (end < n) {
                    p = end;        // longer than any point: skip it
                    continue;
                }
                e = w.length();     // the last point
            }
            var c = w.find(",");
            if (c != null && c < e) {
                feed(value(w), value(w.substring(c + 1, w.length())));
            }
            p += e + 1;
        }
        text = null;

        // the finish is always the last point in the list
        n = mX.size();
        if (n > 0 && hyp(mX[n - 1] - mLastX, mY[n - 1] - mLastY) > 1.0) {
            if (n == MOST) {        // full: the finish takes the place of the last one
                mX = mX.slice(0, n - 1);
                mY = mY.slice(0, n - 1);
            }
            mX.add(mLastX);
            mY.add(mLastY);
        }
        if (mX.size() < 2) {
            mX = [];
            mY = [];
        }
    }

    // The number at the start of w, after an optional space, or null.
    function value(w) {
        var v = w.toDouble();
        if (v == null && w.length() > 1) {
            v = w.substring(1, w.length()).toDouble();
        }
        return v;
    }

    // Keep every other point.
    function thin() {
        var j = 0;
        for (var i = 0; i < mX.size(); i += 2) {
            mX[j] = mX[i];
            mY[j] = mY[i];
            j++;
        }
        mX = mX.slice(0, j);
        mY = mY.slice(0, j);
    }

    // Store the next course point (decimal degrees), thinning as needed to stay within memory.
    function feed(lat, lon) {
        // the negated test also turns away NaN
        if (lat == null || lon == null || !(lat >= -90 && lat <= 90 && lon >= -180 && lon <= 180)) {
            return;
        }
        var la = lat * DEG;
        var lo = lon * DEG;
        if (mLastX == null) {
            mLat0 = la;
            mLon0 = lo;
            mCos0 = Math.cos(la);
        }
        var x = east(lo);
        var y = north(la);
        mLastX = x;
        mLastY = y;
        var n = mX.size();
        if (n > 0 && hyp(mX[n - 1] - x, mY[n - 1] - y) < mSpacing) {
            return;
        }
        mX.add(x);
        mY.add(y);
        if (n >= MOST) {
            thin();
            mSpacing = mSpacing * 2;
        }
    }

    function isValid() {
        return mX.size() >= 2;
    }

    // Longitude in radians as metres east of the origin, the short way round the antimeridian.
    function east(lo) {
        return (norm(lo - mLon0) * mCos0 * EARTH_R).toFloat();
    }

    // Latitude in radians as metres north of the origin.
    function north(la) {
        return ((la - mLat0) * EARTH_R).toFloat();
    }
}

function hyp(dx, dy) {
    return Math.sqrt(dx * dx + dy * dy);
}

function absf(x) {
    return x < 0 ? -x : x;
}

// Wrap an angle into -PI..PI. Every caller passes the difference of two angles in -PI..PI, so
// one step is enough (and NaN cannot loop).
function norm(a) {
    if (a > Math.PI) {
        return a - 2 * Math.PI;
    }
    if (a < -Math.PI) {
        return a + 2 * Math.PI;
    }
    return a;
}
