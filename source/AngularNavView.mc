using Toybox.WatchUi;
using Toybox.Graphics;
using Toybox.Application;
using Toybox.Math;
using Toybox.Lang;
using Toybox.Activity;
using Toybox.Attention;

// Angular navigation data field.
//
// The top of the field is your actual track over the water. One band at the edge shows everything
// else at its true angle from that track:
//   blue pointer - your track (always straight up)
//   orange       - the approach angle, up to a ring at the bearing to the next waypoint
//   violet       - a gauge of your distance off the rhumb line (previous waypoint to next), up to
//                  a bar, on the side the rhumb lies
// The middle is free for the numbers.
class AngularNavView extends WatchUi.DataField {

    const C_BLACK = 0x000000;
    const C_WHITE = 0xFFFFFF;
    const C_ALERT = 0xFFAA00;   // the full-screen waypoint view

    const UNIT_STEPS = 14;      // of the scalable fonts: about half the size
    const WP_GAP = 9;           // between the distance and the waypoint numbers
    const GAP = 13;             // between two numbers side by side, on the fenix 7X
    const NEAR_WP_M = 500.0;    // black-and-white watches show a distance under this inverted
    const ROUNDED_M = 30.0;     // moving this far back out from the closest point counts as rounding
    const SAFETY_M = 3218.7;    // 2 miles: passing and rounding only count this close to a waypoint
    const FINISH_M = 200.0;     // the finish counts as passed only this close to it
    const ALERT_S = 4;          // seconds the full-screen waypoint view stays
    const RHUMB_DEG_PER_100M = 10.0;   // gauge: degrees per 100 m off the rhumb
    const RHUMB_MAX_DEG = 60.0;        // gauge: largest angle


    // settings
    var mCourse;
    var mArriveRadius = 40;
    var mUnits = 0;
    var mUnitM = 1000.0;     // metres in a km, mile or nautical mile
    var mCourseHash = null;  // hash of the course text last read
    var mSlotCount = 3;
    var mSlots = [1, 3, 5];

    // colours, set by setTheme()
    var mFg;            // text, the longer ticks and the waypoint ring
    var mBg;            // background, and the gaps around the marks
    var mTrackC;
    var mTargetC;
    var mRhumbC;        // the bar at the end of the gauge
    var mRhumbFill;
    var mDistC;         // the distance to the waypoint
    var mTickC;         // the shorter ticks

    // navigation state
    var mLeg = 0;            // index of the waypoint we are heading for (0 is waypoint 1)
    var mMinDist = 1.0e9;    // closest we have been to that waypoint
    var mStartX = null;      // where the activity started, metres east and north (null: not yet)
    var mStartY = 0.0;
    var mDone = false;       // the finish has been reached
    var mAlert = 0;          // seconds left of the full-screen waypoint view (0: not shown)
    var mAlertTurn = null;   // the turn it shows, radians, right positive (null: the finish)
    var mHasFix = false;
    var mTargetRel = 0.0;    // bearing to the waypoint, relative to track
    var mRhumbRel = 0.0;     // grey gauge: distance off the rhumb as an angle (see compute)
    var mDist = 0.0;         // metres to the waypoint
    var mOffMetres = 0.0;    // metres off the rhumb line
    var mOffDeg = 0.0;       // degrees between rhumb and bearing to the waypoint
    var mTrackX = 0.0;       // smoothed track, kept as a unit vector
    var mTrackY = 0.0;
    var mHaveTrack = false;

    // metrics
    var mSpeed = null;
    var mAvgSpeed = null;
    var mTimer = 0;
    var mLapStart = 0;
    var mLapStartDist = 0.0;  // elapsed distance at the start of the lap (null: not known)
    var mLapPending = false;
    var mHeartRate = null;
    var mDistance = null;
    var mCadence = null;

    function initialize() {
        DataField.initialize();
        mCourse = new Course();
        loadSettings();
    }

    function prop(key) {
        try {
            return Application.Properties.getValue(key);
        } catch (e) {
            return null;
        }
    }

    // A whole-number setting. Text and decimals are converted; anything else gives fallback.
    function num(key, fallback) {
        var v = prop(key);
        if (v != null && v has :toNumber) {
            v = v.toNumber();
        }
        return v instanceof Lang.Number ? v : fallback;
    }

    function loadSettings() {
        mArriveRadius = num("arriveRadius", 40);
        setTheme(num("background", 0));
        // 0 follows the watch's own distance setting (metric or statute); 1 statute, 2 nautical,
        // 3 metric are chosen in the settings
        mUnits = num("units", 0);
        if (mUnits == 0) {
            var ds = System.getDeviceSettings();
            mUnits = ds.distanceUnits == System.UNIT_STATUTE ? 1 : 3;
        }
        mUnitM = mUnits == 1 ? 1609.344 : (mUnits == 2 ? 1852.0 : 1000.0);
        var n = num("slotCount", 3);
        mSlotCount = n < 0 ? 0 : (n > 3 ? 3 : n);
        mSlots = [ num("slot1", 1), num("slot2", 3), num("slot3", 5) ];
        // Read the course again only when it has changed, so changing another setting mid-race
        // does not send the field back to the first waypoint.
        var text = prop("course");
        if (text == null) {
            text = "";
        }
        n = text.hashCode();
        if (n != mCourseHash) {
            mCourseHash = n;
            mCourse.load(text);
            resetProgress();
        }
    }

    // Colours from the 64-colour palette of the fenix 7X display. 1 is a black background; anything
    // else is white, which these reflective screens show best in full sun.
    function setTheme(background) {
        var black = background == 1;
        mFg = black ? C_WHITE : C_BLACK;
        mBg = black ? C_BLACK : C_WHITE;
        mTrackC = black ? 0x00AAFF : 0x0055FF;
        mTargetC = 0xFF5500;
        mRhumbC = black ? C_WHITE : 0x5500AA;
        mRhumbFill = 0xAA55FF;
        mDistC = black ? mRhumbFill : mRhumbC;     // the dark violet cannot be read on black
        mTickC = black ? 0xAAAAAA : 0x555555;
    }

    // Back to the start of the course.
    function resetProgress() {
        mLeg = 0;
        mMinDist = 1.0e9;
        mStartX = null;
        mDone = false;
        mAlert = 0;
    }

    // A waypoint has just been reached: one long buzz and the full-screen view. turn is the way to
    // the new waypoint relative to the track, or null at the finish.
    function raiseAlert(turn) {
        mAlert = ALERT_S;
        mAlertTurn = turn;
        if (Attention has :vibrate) {
            Attention.vibrate([ new Attention.VibeProfile(100, 1500) ]);
        }
    }

    function onTimerLap() {
        mLapPending = true;
    }

    function onTimerReset() {
        mLapStart = 0;
        mLapStartDist = 0.0;
        mLapPending = false;
        resetProgress();
    }

    // Called once a second with the current activity data.
    function compute(info) {
        if (mAlert > 0) {
            mAlert = mAlert - 1;    // before anything can return early, so the view always closes
        }
        mSpeed = (info has :currentSpeed ? info.currentSpeed : null);
        mAvgSpeed = (info has :averageSpeed ? info.averageSpeed : null);
        mHeartRate = (info has :currentHeartRate ? info.currentHeartRate : null);
        mDistance = (info has :elapsedDistance ? info.elapsedDistance : null);
        mCadence = (info has :currentCadence ? info.currentCadence : null);
        var time = (info has :timerTime ? info.timerTime : null);
        if (time != null) {
            mTimer = time;
        }
        if (mLapPending) {
            mLapStart = mTimer;
            mLapStartDist = mDistance;
            mLapPending = false;
        }

        mHasFix = false;
        var loc = (info has :currentLocation ? info.currentLocation : null);
        // accuracy 0 (QUALITY_NOT_AVAILABLE): no position yet, whatever the location says
        if (!mCourse.isValid() || loc == null || (info has :currentLocationAccuracy ? info.currentLocationAccuracy : null) == 0) {
            return;
        }
        loc = loc.toRadians();
        var xs = mCourse.mX;
        var ys = mCourse.mY;
        var x = mCourse.east(loc[1]);
        var y = mCourse.north(loc[0]);
        loc = null;

        // Move on to the next waypoint when this one is reached or passed.
        var last = xs.size() - 1;   // mLeg is 0 to last: it goes back to 0 whenever the course changes
        var guard = 0;
        // Waypoints only count while the activity timer runs: before Start (say, on the drive to
        // the start with the activity open) and while paused, the field keeps pointing at the
        // waypoint it was heading for.
        var running = (info has :timerState ? info.timerState : null) == Activity.TIMER_STATE_ON;
        var first = running && mStartX == null;
        var reached = false;
        if (first) {
            mStartX = x;
            mStartY = y;
        }
        while (running && mLeg < last && guard < 50) {
            var tx = xs[mLeg];
            var ty = ys[mLeg];
            var d = hyp(tx - x, ty - y);
            if (d < mMinDist) {
                mMinDist = d;
            }
            var toB = Math.atan2(tx - x, ty - y);
            // the leg after this waypoint; waypoint 1 has no leg before it, so it takes this one too
            var outB = Math.atan2(xs[mLeg + 1] - tx, ys[mLeg + 1] - ty);
            var inC = Math.cos(toB - (mLeg == 0 ? outB : Math.atan2(tx - xs[mLeg - 1], ty - ys[mLeg - 1])));
            // "passed" = the waypoint is now behind the line drawn square across the leg at it.
            // "rounded" = on the next leg's side of the line that halves the angle at the waypoint,
            // and moving away from it again. This catches a sharp change of direction cut wide,
            // where the square line is never crossed. Moving away is required so a wide approach
            // on the inside does not count.
            // Both rules only apply within the safety line (2 miles) of the waypoint, so a position
            // far away can never skip waypoints.
            if (d < mArriveRadius || d < SAFETY_M && (inC < 0 ||
                    (inC + Math.cos(toB - outB) < 0 &&
                    d > mMinDist + ROUNDED_M))) {
                // starting out past a waypoint is not reaching it: move on without the alert
                reached = !first || d < mArriveRadius;
                mLeg = mLeg + 1;
                mMinDist = 1.0e9;
            } else {
                break;
            }
            guard = guard + 1;
        }

        var tx = xs[mLeg];
        var ty = ys[mLeg];
        var toTarget = Math.atan2(tx - x, ty - y);
        // The line to waypoint 1 runs from where the activity started; before Start there is none.
        var rhumb = toTarget;
        if (mLeg > 0) {
            rhumb = Math.atan2(tx - xs[mLeg - 1], ty - ys[mLeg - 1]);
        } else if (mStartX != null) {
            rhumb = Math.atan2(tx - mStartX, ty - mStartY);
        }
        mDist = hyp(tx - x, ty - y);
        // The finish has no next waypoint to move on to, so passing it wide must not use up its alert:
        // it only counts close by.
        var finished = running && mLeg == last && !mDone && (mDist < mArriveRadius ||
                mDist < FINISH_M && Math.cos(toTarget - rhumb) < 0);

        // Track over the water. Below walking pace GPS track is noise, so fall back to the
        // compass, and failing that keep the last good value. A track of exactly 0 is treated as
        // missing: the simulator reports 0 during FIT playback.
        var trk = (info has :track ? info.track : null);
        if (trk == null || trk == 0.0 || mSpeed == null || mSpeed <= 0.7) {
            trk = (info has :currentHeading ? info.currentHeading : null);
        }
        if (trk != null) {
            var sx = Math.sin(trk);
            var sy = Math.cos(trk);
            if (mHaveTrack) {
                mTrackX = 0.5 * mTrackX + 0.5 * sx;
                mTrackY = 0.5 * mTrackY + 0.5 * sy;
            } else {
                mTrackX = sx;
                mTrackY = sy;
                mHaveTrack = true;
            }
        }
        var track = mHaveTrack ? Math.atan2(mTrackX, mTrackY) : rhumb;

        mTargetRel = norm(toTarget - track);
        if (finished) {
            mDone = true;
            raiseAlert(null);
        } else if (reached) {
            raiseAlert(mTargetRel);
        }
        var off = norm(toTarget - rhumb);
        // The violet band is a position gauge, not a direction (owner's choice, 2026-12-11): your
        // distance off the rhumb, drawn from straight up on the side the rhumb lies, at
        // RHUMB_DEG_PER_100M degrees per 100 m and at most RHUMB_MAX_DEG. It does not move when you
        // turn, and it closes to zero as you reach the waypoint. A positive off means you are left
        // of the rhumb, so the rhumb lies to your right.
        var offM = mDist * Math.sin(off);
        var gauge = offM * RHUMB_DEG_PER_100M / 100.0;
        if (gauge > RHUMB_MAX_DEG) {
            gauge = RHUMB_MAX_DEG;
        }
        if (gauge < -RHUMB_MAX_DEG) {
            gauge = -RHUMB_MAX_DEG;
        }
        mRhumbRel = gauge * Math.PI / 180.0;
        mOffDeg = absf(off) * 180.0 / Math.PI;
        mOffMetres = absf(offM);
        mHasFix = true;
    }

    // ---------------------------------------------------------------- drawing

    var cx = 140;
    var cy = 140;
    var rad = 140;
    var mInside = 110;  // radius of the free circle inside the band
    var k = 1.0;        // scale: 1 on the 280 px fenix 7X the design was drawn for
    var mFonts;         // for all the numbers, smallest first
    var mUnitFont;      // null with scalable fonts: about half the size of the distance
    var mKey = "";      // the kind of texts the rows are arranged for
    var mTied = false;  // the distance has the size of the two small fields
    var mStack = false; // no room for two fields side by side
    var mStep;          // for each row: its place in the list of fonts
    var mBase;          // for each row: the height of its baseline

    function px(a, r) {
        return cx + r * Math.sin(a);
    }

    function py(a, r) {
        return cy - r * Math.cos(a);
    }

    // On black-and-white screens everything but the background is drawn in the text colour.
    function ink(color) {
        return (MONO && color != mBg) ? mFg : color;
    }


    // A line of this width along the radius at angle a, from r0 to r1.
    function bar(dc, a, r0, r1, width, color) {
        pen(dc, color);
        dc.setPenWidth(width < 1 ? 1 : (width + 0.5).toNumber());
        dc.drawLine(px(a, r0), py(a, r0), px(a, r1), py(a, r1));
        dc.setPenWidth(1);
    }

    function min(a, b) {
        return a < b ? a : b;
    }

    // Draw in a colour from here on. (A function because the full call takes more code each time.)
    function pen(dc, color) {
        dc.setColor(ink(color), Graphics.COLOR_TRANSPARENT);
    }

    // A filled triangle. The triangles go through here because the point arrays take a lot of code.
    function tri(dc, color, x0, y0, x1, y1, x2, y2) {
        pen(dc, color);
        dc.fillPolygon([ [x0, y0], [x1, y1], [x2, y2] ]);
    }

    // Where the dial goes: centred, as large as fits, and clear of a subscreen (the small round
    // window on Instinct watches) when the watch has one. Called only when the field's size changes.
    function onLayout(dc) {
        var w = dc.getWidth();
        var h = dc.getHeight();
        cx = w / 2;
        cy = h / 2;
        rad = (w < h ? w : h) / 2;
        if (WatchUi has :getSubscreen) {
            var sub = null;
            try {
                sub = WatchUi.getSubscreen();
            } catch (e) {
                sub = null;
            }
            if (sub != null) {
                // Slide the dial into the lower left corner: the largest circle that stays clear of
                // the round window.
                var sx = sub.x + sub.width / 2.0;
                var sy = sub.y + sub.height / 2.0;
                rad += 1;
                do {
                    rad -= 1;
                    cx = rad + 2;
                    cy = h - rad - 2;
                } while (rad > 20 && Math.sqrt((sx - cx) * (sx - cx) + (sy - cy) * (sy - cy)) < rad + sub.width / 2.0 + 2);
            }
        }
        k = rad / 140.0;
        mInside = rad - (k < 0.55 ? 30 : 33) * k;  // the band ends at 28
        mKey = "";
        mFonts = scaledFonts();
        mUnitFont = null;
        if (mFonts == null) {
            mUnitFont = Graphics.FONT_XTINY;
            // the standard fonts, FONT_XTINY to FONT_LARGE and then the four number fonts
            mFonts = [ 0, 1, 2, 3, 4, 5, 6, 7, 8 ];
        }
    }

    // Scalable fonts, each 5% larger than the one before, or null when the watch has none.
    function scaledFonts() {
        if (!(Graphics has :getVectorFont)) {
            return null;
        }
        var fonts = new [46];
        var size = 14 * k;
        for (var i = 0; i < fonts.size(); i++) {
            fonts[i] = Graphics.getVectorFont({ :face => [ "RobotoCondensedBold", "RobotoCondensedRegular" ], :size => size.toNumber() });
            if (fonts[i] == null) {
                return null;
            }
            size *= 1.05;
        }
        return fonts;
    }

    // ---------------------------------------------------------------- rows of numbers

    // The height of a digit, at most. Measured on all screen types: up to 0.8 of the ascent, 0.7 in fonts
    // with a large descent, and all of it in the number fonts of the fenix 5, which have no descent.
    function capHeight(font) {
        var a = Graphics.getFontAscent(font);
        var d = Graphics.getFontDescent(font);
        return d == 0 ? a : (d > 0.35 * a ? 0.7 : 0.8) * a;
    }

    function rowFont(i) {
        return mFonts[mStep[i]];
    }

    // The largest font with digits up to this part of the height of the distance.
    function under(part) {
        var i = mStep[0];
        while (i > 0 && capHeight(mFonts[i]) > part * capHeight(rowFont(0))) {
            i -= 1;
        }
        return mFonts[i];
    }

    function wpFont() {
        return under(0.78);
    }

    function unitFont() {
        return mUnitFont == null ? under(0.5) : mUnitFont;
    }

    // The least space between two rows.
    function minGap() {
        return k < 0.55 ? 3 : 9 * k;
    }

    // Half the width of the distance with its unit, in the middle of the first line.
    function distHalf(dc, dist, unit) {
        return (dc.getTextWidthInPixels(dist, rowFont(0)) + 2 * k + dc.getTextWidthInPixels(unit, unitFont())) / 2;
    }

    // A row of fields is one text, or two side by side.
    function rowWidth(dc, row, i) {
        var w = dc.getTextWidthInPixels(row[0], rowFont(i));
        return row[1] == null ? w : w + dc.getTextWidthInPixels(row[1], rowFont(i)) + GAP * k;
    }

    // How far above or below the centre a text of this half width can reach inside the band.
    function reach(half) {
        return half < mInside ? Math.sqrt(mInside * mInside - half * half) : 0;
    }

    // Puts the rows under each other, with at least this space between them, in the free circle. The
    // first line goes as near to the pointer as its width allows, the fields in the middle of the
    // space under it. False when they do not fit.
    function place(dc, rows, gap) {
        var y = cy;
        var first = rows[0];
        var cap = capHeight(rowFont(0));
        var half = distHalf(dc, first[1], first[2]);
        var b = cap - min(rad - 59 * k, reach(half));
        // the waypoint numbers are lower than the distance, so their corners are checked by themselves
        var font = wpFont();
        half = reach(half + WP_GAP * k + dc.getTextWidthInPixels(first[0], font));
        b = -min(-b, half - capHeight(font));
        mBase[0] = y + b;
        var ok = b < half;

        var high = y + b + gap;
        var low = y + rad;
        b = 0;
        for (var i = 1; i < rows.size(); i++) {
            half = reach(rowWidth(dc, rows[i], i) / 2);
            ok = ok && half > 0;
            high = -min(-high, b + half - y);
            b += capHeight(rowFont(i));
            mBase[i] = b;
            low = min(low, y + half - b);
            b += gap;
        }
        for (var i = 1; i < rows.size(); i++) {
            mBase[i] += (high + low) / 2;
        }
        return ok && high <= low;
    }

    // One font larger or smaller. The distance has the size of the small fields.
    function resize(i, by) {
        mStep[i] += by;
        if (mTied) {
            mStep[0] = mStep[2];
        }
    }

    // Whether there is a larger font for a row. The two small fields stay under the size of the first one.
    function mayGrow(i) {
        return mStep[i] + 1 < (mTied && i == 2 ? mStep[1] : mFonts.size()) && !(mTied && i == 0);
    }

    // Makes the rows as large as the space allows. The row that is smallest for its rank grows
    // first, one font at a time, until no row can grow. False when even the smallest do not fit.
    function arrange(dc, rows) {
        var n = rows.size();
        mTied = n > 2 && rows[2][1] != null;
        mStep = [ 0, 0, 0, 0 ];
        mBase = [ 0, 0, 0, 0 ];
        var gap = minGap();
        var ok = place(dc, rows, gap);
        // Twice, because a larger distance can make the waypoint numbers beside it narrower: then a row that
        // was full has space again.
        for (var pass = 0; ok && pass < 2; pass++) {
            // the first field is the largest
            var rank = [ 0.7, 1.0, mTied ? 0.7 : 1.0, 1.0 ];
            while (true) {
                var next = -1;
                var size = 0;
                for (var i = 0; i < n; i++) {
                    var h = capHeight(rowFont(i)) / rank[i];
                    if (rank[i] < 9 && mayGrow(i) && (next < 0 || h < size)) {
                        next = i;
                        size = h;
                    }
                }
                if (next < 0) {
                    break;
                }
                resize(next, 1);
                if (!place(dc, rows, gap)) {
                    resize(next, -1);
                    rank[next] = 9;     // full
                }
            }
        }
        // the height that is left goes between the rows
        while (gap < 20 * k && place(dc, rows, gap + 1)) {
            gap += 1;
        }
        place(dc, rows, gap);
        return ok;
    }

    // Arranges the first line (waypoint number, distance, unit) and the data fields, and gives the
    // rows. When two fields do not fit side by side even in the smallest font, each gets its own row.
    function arrangeAll(dc, first, fields) {
        var rows = null;
        for (var pass = 0; pass < 2; pass++) {
            mStack = pass == 1;
            rows = [ first ];
            for (var j = 0; j < fields.size(); j++) {
                if (j == 2 && !mStack) {
                    rows[2][1] = fields[2];
                } else {
                    rows.add([ fields[j], null ]);
                }
            }
            if (arrange(dc, rows)) {
                break;
            }
        }
        return rows;
    }

    // The widest text of the same kind: the digits as 8, and at least as long as least. Rows are arranged
    // for this, so their size does not change with every value.
    function wide(text, least) {
        if (text.length() < least.length()) {
            return least;
        }
        var out = "";
        for (var i = 0; i < text.length(); i++) {
            var c = text.substring(i, i + 1);
            out += ".:".find(c) != null ? c : "8";
        }
        return out;
    }

    // Draws a text at x on the baseline of row i, and gives the x of its right end.
    function put(dc, x, i, font, text) {
        dc.drawText(x, mBase[i] - Graphics.getFontAscent(font), font, text, Graphics.TEXT_JUSTIFY_LEFT);
        return x + dc.getTextWidthInPixels(text, font);
    }

    // The full-screen view when a waypoint is reached: the number of the next one, and the side it
    // lies on. Solid colour, so it cannot be taken for the normal screen.
    function drawAlert(dc) {
        var x0 = cx;
        var y0 = cy;
        var u = rad;
        var dark = MONO ? mBg : C_BLACK;
        var big = Graphics.FONT_LARGE;
        var mid = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        var left = Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER;
        // black on orange; the normal screen inverted on black-and-white watches
        dc.setColor(dark, MONO ? mFg : C_ALERT);
        dc.clear();
        if (mAlertTurn == null) {
            dc.drawText(x0, y0, big, "FINISH", mid);
            return;
        }
        // A big number with a smaller "/12": the number fonts have digits only on some watches.
        var num = (mLeg + 1).format("%d");
        var of = "/" + mCourse.mX.size();
        var wOf = dc.getTextWidthInPixels(of, big);
        var font = Graphics.FONT_NUMBER_HOT;
        if (dc.getTextWidthInPixels(num, font) + wOf > 1.55 * u) {     // the dial's width up there
            font = Graphics.FONT_NUMBER_MEDIUM;
        }
        var wN = dc.getTextWidthInPixels(num, font);
        var x = x0 - (wN + wOf) / 2;
        var y = y0 - u * 0.42;
        dc.drawText(x, y, font, num, left);
        dc.drawText(x + wN, y, big, of, left);

        // a triangle pointing to the side of the turn, and the side in words
        var side = absf(mAlertTurn) < 0.1745 ? 0 : (mAlertTurn > 0 ? 1 : -1);     // 10 degrees
        var t = u * 0.22;
        y = y0 + u * 0.14;
        if (side == 0) {
            tri(dc, dark, x0, y - t, x0 + t, y + t * 0.8, x0 - t, y + t * 0.8);
        } else {
            var back = x0 - side * t * 0.8;
            tri(dc, dark, x0 + side * t, y, back, y - t, back, y + t);
        }
        dc.drawText(x0, y0 + u * 0.6, big, side == 0 ? "straight" : (side > 0 ? "right" : "left"), mid);
    }

    function onUpdate(dc) {
        if (mAlert > 0) {
            drawAlert(dc);
            return;
        }
        // local copies take less code than fields each time
        var u = k;
        var x = cx;
        var y = cy;
        var bg = mBg;
        var target = mTargetRel;
        var rhumb = mRhumbRel;
        var outer = rad - 2 * u;
        var inner = outer - 26 * u;
        var bx = px(target, outer - 13 * u);
        var by = py(target, outer - 13 * u);

        dc.setColor(mFg, bg);
        dc.clear();

        var from = 0;       // the ticks between these angles are on the band
        var to = 0;
        if (mHasFix) {
            // Both gauges start at the track and share the band. Each part takes the colour of the
            // mark farther from the track, so the nearer one is cut off the farther one. The parts
            // are wedges from the centre: a disc in the background colour then leaves the band.
            var a = 0;
            var b = 0;
            if (rhumb * target > 0) {
                if (absf(rhumb) > absf(target)) {
                    a = target;
                } else {
                    b = rhumb;
                }
            }
            gaugeFill(self, dc, a, rhumb, outer);
            disc(dc, bx, by, 15 * u, bg);
            wedge(dc, b, target, outer, mTargetC);
            disc(dc, x, y, inner, bg);
            // both parts, or on black-and-white watches only the solid one
            if (MONO) {
                a = b;
            } else {
                a = rhumb;
                b = 0;
            }
            from = min(b, min(a, target));
            to = -min(-b, min(-a, -target));
        }

        // Scale: ticks every 10 degrees, longer and stronger every 30, also on top of the band, there in
        // the background colour.
        for (var deg = -170; deg <= 180; deg += 10) {
            var a = deg * Math.PI / 180.0;
            var major = deg % 30 == 0;
            // a tick partly under the bar of the gauge would leave crumbs beside it
            if (!mHasFix || absf(a - rhumb) > 0.052) {
                bar(dc, a, outer, outer - (major ? 12 : 6) * u, 3 * u, a > from && a < to ? bg : (major ? mFg : mTickC));
            }
        }

        if (mHasFix) {
            // the orange band ends round, with its middle at the bearing to the waypoint
            disc(dc, bx, by, 13 * u, mTargetC);
            mark(dc, rhumb, 5.5 * u, inner - 5 * u, bg);
            mark(dc, rhumb, 3.5 * u, inner - 2 * u, mRhumbC);
        }

        // Track: a GPS pointer straight up, with a gap in the background colour around it.
        y -= rad;
        pen(dc, bg);
        dc.fillPolygon([ [x - 3 * u, y], [x + 3 * u, y], [x + 16 * u, y + 58 * u], [x - 16 * u, y + 58 * u] ]);
        for (var side = -12; side < 13; side += 24) {       // two halves leave the notch open
            tri(dc, mTrackC, x, y + u, x + side * u, y + 55 * u, x, y + 42 * u);
        }

        if (mHasFix) {
            // The waypoint ring goes on top of everything. A black-and-white band needs it inverted.
            disc(dc, bx, by, 8.5 * u, MONO ? bg : mFg);
            disc(dc, bx, by, 3.4 * u, MONO ? mFg : bg);
        }

        drawNumbers(dc);
    }

    // The bar at the end of the gauge at angle a: this much to each side, with a point towards the centre. A
    // polygon, because every watch cuts the ends of thick lines in its own way.
    function mark(dc, a, half, tip, color) {
        var pts = new [5];
        for (var i = 0; i < 5; i++) {
            var side = i < 2 ? -half : (i > 2 ? half : 0);
            var r = i == 2 ? tip : (i % 4 == 0 ? rad - 2 * k : rad - 24 * k);
            pts[i] = [ px(a + side / r, r), py(a + side / r, r) ];
        }
        pen(dc, color);
        dc.fillPolygon(pts);
    }

    function disc(dc, x, y, r, color) {
        pen(dc, color);
        dc.fillCircle(x, y, r);
    }

    // A filled wedge from the centre between angles a0 and a1. Drawn as a fan of slices of up to 6
    // steps: the points of one wide wedge would take over 2 KB, which small watches do not have.
    function wedge(dc, a0, a1, r, color) {
        var span = a1 - a0;
        if (absf(span) < 0.01) {
            return;
        }
        var steps = (absf(span) / 0.09).toNumber() + 1;
        pen(dc, color);
        for (var from = 0; from < steps; from += 6) {
            var n = steps - from < 6 ? steps - from : 6;
            var pts = new [n + 2];
            pts[0] = [cx, cy];
            for (var i = 0; i <= n; i++) {
                var a = a0 + span * (from + i) / steps;
                pts[i + 1] = [ px(a, r), py(a, r) ];
            }
            dc.fillPolygon(pts);
        }
    }

    // The first line, and up to three data fields. Three: the first one large, two side by side below
    // it. Two: one above the other.
    function drawNumbers(dc) {
        // The sizes are for the widest texts of this kind, so they stay the same on the water.
        var first = [ mLeg > 8 ? "88" : "8", "8.88", mUnits == 1 ? "mi" : (mUnits == 2 ? "NM" : "km") ];
        var dist = formatLegDistance(mDist);
        var n = mSlotCount;
        var texts = new [n];
        var fields = new [n];
        var key = first[0];
        for (var i = 0; i < n; i++) {
            texts[i] = slotText(mSlots[i]);
            fields[i] = wide(texts[i], texts[i].find(".") != null ? "88.8" : "888");
            key += " " + fields[i];
        }
        if (!key.equals(mKey)) {
            mKey = key;
            arrangeAll(dc, first, fields);
        }

        if (mHasFix) {
            drawFirstLine(dc, dist, first[2], distHalf(dc, first[1], first[2]) + WP_GAP * k);
        } else {
            // in words: only the text fonts have letters
            pen(dc, mFg);
            var text = mCourse.isValid() ? "NO GPS" : "NO COURSE";
            put(dc, cx - dc.getTextWidthInPixels(text, Graphics.FONT_SMALL) / 2, 0, Graphics.FONT_SMALL, text);
        }

        pen(dc, mFg);
        for (var i = 0; i < n && (i < 2 || mStack); i++) {
            var row = [ texts[i], i == 1 && mTied ? texts[2] : null ];
            var font = rowFont(i + 1);
            var x = put(dc, cx - rowWidth(dc, row, i + 1) / 2, i + 1, font, row[0]);
            if (row[1] != null) {
                put(dc, x + GAP * k, i + 1, font, row[1]);
            }
        }
    }

    // The distance to the next waypoint in the middle, the number of the waypoint behind on its left and of
    // the next one on its right, both this far from the middle. Waypoints are numbered as the course
    // maker does: the first course point is 1.
    function drawFirstLine(dc, dist, unit, side) {
        var half = distHalf(dc, dist, unit);
        pen(dc, mDistC);
        if (MONO && mDist < NEAR_WP_M) {
            // no colours on these screens: a short distance is shown inverted
            var h = capHeight(rowFont(0));
            dc.fillRectangle(cx - half - 2, mBase[0] - h - 1, 2 * half + 4, h + 3);
            pen(dc, mBg);
        }
        var x = put(dc, cx - half, 0, rowFont(0), dist);
        put(dc, x + 2 * k, 0, unitFont(), unit);

        var font = wpFont();
        if (behind() != null) {
            var text = behind().toString();
            pen(dc, mTickC);
            put(dc, cx - side - dc.getTextWidthInPixels(text, font), 0, font, text);
        }
        if (ahead() != null) {
            pen(dc, mTargetC);
            put(dc, cx + side, 0, font, ahead().toString());
        }
    }

    // The number of the last waypoint reached, or null before the first.
    function behind() {
        var n = mDone ? mLeg + 1 : mLeg;
        return n > 0 ? n : null;
    }

    // The number of the next waypoint, or null after the finish.
    function ahead() {
        return mDone ? null : mLeg + 1;
    }

    // ---------------------------------------------------------------- formatting

    // A value rounded to a whole number, as text.
    function whole(v) {
        return (v + 0.5).toNumber().format("%d");
    }

    function formatDuration(ms) {
        if (ms == null || ms < 0) {
            return "--";
        }
        var secs = (ms / 1000).toNumber();
        var hrs = secs / 3600;
        var mins = (secs % 3600) / 60;
        var s = secs % 60;
        if (hrs > 0) {
            return hrs.format("%d") + ":" + mins.format("%02d") + ":" + s.format("%02d");
        }
        return mins.format("%d") + ":" + s.format("%02d");
    }

    // Distance to the waypoint, always in km, miles or nautical miles: hundredths under 1,
    // tenths under 100, and at most 999, so it is never wider than "8.88".
    function formatLegDistance(m) {
        m = m / mUnitM;
        return min(m, 999).format(m < 0.995 ? "%.2f" : (m < 99.95 ? "%.1f" : "%.0f"));
    }

    // Average speed since the last lap press (or since the start), in metres per second.
    function lapSpeed() {
        var secs = (mTimer - mLapStart) / 1000.0;
        if (mDistance == null || mLapStartDist == null || secs < 1) {
            return null;
        }
        return (mDistance - mLapStartDist) / secs;
    }

    function slotText(id) {
        if (id == 1 || id == 2 || id == 11) {
            var v = id == 1 ? mSpeed : (id == 2 ? mAvgSpeed : lapSpeed());
            return v == null ? "--" : (v * 3600 / mUnitM).format("%.1f");
        }
        if (id == 3 || id == 4) {
            return formatDuration(id == 3 ? mTimer - mLapStart : mTimer);
        }
        if (id == 5 || id == 7) {
            var w = id == 5 ? mHeartRate : mCadence;
            return w == null ? "--" : whole(w);
        }
        if (id == 6) {
            return mDistance == null ? "--" : (mDistance / mUnitM).format("%.2f");
        }
        if (id < 8 || id > 10) {
            return "";
        }
        if (!mHasFix) {
            return "--";
        }
        if (id == 9) {
            // metres off the rhumb, or feet in statute units
            return whole(mUnits == 1 ? mOffMetres * 3.28084 : mOffMetres);
        }
        if (id == 10) {
            return whole(mOffDeg);
        }
        // time to the waypoint at the speed you are making good towards it
        var vmg = mSpeed == null ? 0 : mSpeed * Math.cos(mTargetRel);
        return vmg < 0.3 ? "--" : formatDuration(mDist / vmg * 1000);
    }
}
