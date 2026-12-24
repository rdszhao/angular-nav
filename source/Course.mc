using Toybox.Math;
using Toybox.System;

// The course as a list of waypoints. Accepts GPX or a plain point list. Every point is a
// waypoint, except one under 10 m from the previous one; a recorded GPX track is first cut down to
// its corners.
//
// Memory: waypoints are kept as two flat arrays of 32-bit Floats, metres east (x) and north (y) of
// the first point, about 8 bytes each. Positions are converted with east() and north(). Bearings
// are radians clockwise from north on this flat plane, which is what the field has always used.
class Course {

    const EARTH_R = 6371000.0d;
    const DEG = 0.017453292519943295d;  // radians per degree
    const SIMPLIFY_TOL2 = 625.0;        // recorded tracks: wiggles under 25 m (squared) are ignored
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

    // text is either GPX (route points, track points or waypoints) or a plain list
    // "lat,lon;lat,lon;..." in decimal degrees.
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

        // GPX: the lat and lon attributes of each point element. Route points are used if the file
        // has any, otherwise track points (a recorded track), otherwise waypoints.
        var gpx = text.find("<") != null;
        var open = "<wpt";
        var track = false;
        if (text.find("<rtept") != null) {
            open = "<rtept";
        } else if (text.find("<trkpt") != null) {
            open = "<trkpt";
            track = true;
        }
        var close = gpx ? ">" : ";";

        // Each point runs from its start (the open tag, or the start of a list pair) to close.
        var n = text.length();
        var p = 0;
        while (p < n) {
            var end = p + WIN < n ? p + WIN : n;
            var w = text.substring(p, end);
            var i = gpx ? w.find(open) : 0;
            if (i == null) {
                if (end == n) {
                    break;
                }
                p = end - 6;        // overlap, so a tag cut by the window edge is found next time
                continue;
            }
            w = w.substring(i, w.length());
            var e = w.find(close);
            if (e == null) {
                if (end < n) {
                    // the point runs past the window: read again from its start, or skip it if
                    // it is longer than a window
                    p = i > 0 ? p + i : end - 6;
                    continue;
                }
                if (gpx) {
                    break;          // unclosed tag at the end
                }
                e = w.length();     // last pair of a list
            }
            if (gpx) {
                feed(attr(w, "lat=", e), attr(w, "lon=", e));
            } else {
                feed(value(w), attr(w, ",", e));
            }
            p += i + e + 1;
        }
        text = null;

        // the finish is always the last point in the file
        n = mX.size();
        if (n > 0 && hyp(mX[n - 1] - mLastX, mY[n - 1] - mLastY) > 1.0) {
            if (n == MOST) {        // full: the finish takes the place of the last one
                mX = mX.slice(0, n - 1);
                mY = mY.slice(0, n - 1);
            }
            mX.add(mLastX);
            mY.add(mLastY);
        }
        if (track && mX.size() > 2) {
            corners();
        }
        if (mX.size() < 2) {
            mX = [];
            mY = [];
        }
    }

    // The number after key in w, if key comes before position to.
    function attr(w, key, to) {
        var i = w.find(key);
        return i == null || i > to ? null : value(w.substring(i + key.length(), w.length()));
    }

    // The number at the start of w, after an optional quote or space, or null.
    function value(w) {
        var v = w.toDouble();
        if (v == null && w.length() > 1) {
            v = w.substring(1, w.length()).toDouble();
        }
        return v;
    }

    // A recorded track reduced to the corners of its line (Douglas-Peucker). Each span between
    // two kept points is split at its farthest point until none is over the tolerance, working
    // left to right, so it needs no stack: only one byte per point.
    function corners() {
        var n = mX.size();
        var keep = new [n]b;
        keep[0] = 1;
        keep[n - 1] = 1;
        var a = 0;
        while (a < n - 1) {
            var b = a + 1;
            while (keep[b] == 0) {
                b++;
            }
            var ax = mX[a];
            var ay = mY[a];
            var vx = mX[b] - ax;
            var vy = mY[b] - ay;
            var len2 = vx * vx + vy * vy;
            len2 = len2 > 0 ? 1.0 / len2 : 0.0;
            var worst = SIMPLIFY_TOL2;
            var at = -1;
            for (var k = a + 1; k < b; k++) {
                // squared distance from point k to the segment a-b
                var qx = mX[k] - ax;
                var qy = mY[k] - ay;
                var t = (qx * vx + qy * vy) * len2;
                if (t < 0) {
                    t = 0;
                } else if (t > 1) {
                    t = 1;
                }
                qx -= t * vx;
                qy -= t * vy;
                t = qx * qx + qy * qy;
                if (t > worst) {
                    worst = t;
                    at = k;
                }
            }
            if (at < 0) {
                a = b;
            } else {
                keep[at] = 1;
            }
        }
        pick(keep);
    }

    // Keep the points flagged in keep, or every other point when keep is null.
    function pick(keep) {
        var j = 0;
        for (var i = 0; i < mX.size(); i++) {
            if (keep == null ? i % 2 == 0 : keep[i] > 0) {
                mX[j] = mX[i];
                mY[j] = mY[i];
                j++;
            }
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
            pick(null);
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
