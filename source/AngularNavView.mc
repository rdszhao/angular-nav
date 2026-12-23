using Toybox.WatchUi;
using Toybox.Graphics;
using Toybox.Application;
using Toybox.Math;
using Toybox.Lang;
using Toybox.Activity;
using Toybox.Attention;

// Angular navigation data field.
//
// The top of the field is your actual track over the water. Every other line is drawn at its
// true angle from that track:
//   blue   - your track (always straight up)
//   orange - bearing to the next waypoint; the orange fill is your approach angle
//   grey   - a gauge of your distance off the rhumb line (previous waypoint to next), drawn on
//            the side the rhumb lies
class AngularNavView extends WatchUi.DataField {

    const C_BLACK = 0x000000;
    const C_WHITE = 0xFFFFFF;
    const C_ALERT = 0xFFAA00;   // the full-screen waypoint view

    const NEAR_WP_M = 500.0;
    const ROUNDED_M = 30.0;     // moving this far back out from the closest point counts as rounding
    const SAFETY_M = 3218.7;    // 2 miles: passing and rounding only count this close to a waypoint
    const ALERT_S = 4;          // seconds the full-screen waypoint view stays
    const RHUMB_DEG_PER_100M = 10.0;   // grey gauge: degrees per 100 m off the rhumb
    const RHUMB_MAX_DEG = 60.0;        // grey gauge: largest angle

    // settings
    var mCourse;
    var mArriveRadius = 40;
    var mUnits = 0;
    var mUnitM = 1000.0;     // metres in a km, mile or nautical mile
    var mCourseHash = null;  // hash of the course text last read
    var mSlotCount = 3;
    var mSlots = [1, 3, 5];

    // colours, set by setTheme()
    var mFg;            // text and the longer ticks
    var mBg;            // background, and the outlines of the lines and icons
    var mTrackC;
    var mTargetC;
    var mTargetText;    // the target colour for text: darker on white
    var mTargetFill;
    var mRhumbC;
    var mRhumbFill;
    var mArrowC;
    var mTickMinor;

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
        mTrackC = black ? 0x55AAFF : 0x0055AA;
        mTargetC = black ? 0xFFAA00 : 0xFF5500;
        mTargetText = black ? 0xFFAA00 : 0xAA5500;
        mTargetFill = black ? 0xAA5500 : 0xFFAA55;
        mRhumbC = black ? 0xAAAAAA : 0x555555;
        mRhumbFill = black ? 0x555555 : 0xAAAAAA;
        mArrowC = black ? 0xFF5555 : 0xAA0000;
        mTickMinor = black ? 0xAAAAAA : 0x555555;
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
        if (Attention has :vibrate && Attention has :VibeProfile) {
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
        if ((info has :timerTime ? info.timerTime : null) != null) {
            mTimer = (info has :timerTime ? info.timerTime : null);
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
        var finished = running && mLeg == last && !mDone && (mDist < mArriveRadius ||
                mDist < SAFETY_M && Math.cos(toTarget - rhumb) < 0);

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
        // The grey line is a position gauge, not a direction (owner's choice, 2026-12-11): your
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
    var mScreenR = 140;     // the largest circle on the screen: radius and height of its centre
    var mScreenY = 140;
    var k = 1.0;        // scale: 1 on the 280 px fenix 7X the design was drawn for
    var outW = 1;       // black outline width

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

    // A straight bar from radius r0 to r1 at angle a, halfW either side of the centre line.
    function bar(dc, a, r0, r1, halfW, color) {
        var s = Math.sin(a);
        var c = Math.cos(a);
        var ox = halfW * c;
        var oy = halfW * s;
        var x0 = cx + r0 * s;
        var y0 = cy - r0 * c;
        var x1 = cx + r1 * s;
        var y1 = cy - r1 * c;
        dc.setColor(ink(color), Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon([ [x0 - ox, y0 - oy], [x1 - ox, y1 - oy], [x1 + ox, y1 + oy], [x0 + ox, y0 + oy] ]);
    }

    // A bar with a black outline.
    function outlinedBar(dc, a, r0, r1, halfW, color) {
        bar(dc, a, r0, r1 + outW, halfW + outW, mBg);
        bar(dc, a, r0, r1, halfW, color);
    }

    // Where the dial goes: centred, as large as fits, and clear of a subscreen (the small round
    // window on Instinct watches) when the watch has one. Called only when the field's size changes.
    function onLayout(dc) {
        var w = dc.getWidth();
        var h = dc.getHeight();
        cx = w / 2;
        cy = h / 2;
        rad = (w < h ? w : h) / 2;
        mScreenR = rad;
        mScreenY = cy;
        if (WatchUi has :getSubscreen) {
            var sub = null;
            try {
                sub = WatchUi.getSubscreen();
            } catch (e) {
                sub = null;
            }
            if (sub != null) {
                cy = h * 0.56;
                var sx = sub.x + sub.width / 2.0 - cx;
                var sy = sub.y + sub.height / 2.0 - cy;
                var clear = (Math.sqrt(sx * sx + sy * sy) - sub.width / 2.0 - 2).toNumber();
                if (clear > 0 && clear < rad) {
                    rad = clear;
                }
            }
        }
        k = rad / 140.0;
        outW = (k + 0.5).toNumber();
        if (outW < 1) {
            outW = 1;
        }
    }

    // The full-screen view when a waypoint is reached: the number of the next one, and the side it
    // lies on. Solid colour, so it cannot be taken for the normal screen.
    function drawAlert(dc) {
        var mid = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        var left = Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER;
        // black on orange; the normal screen inverted on black-and-white watches
        dc.setColor(MONO ? mBg : C_BLACK, MONO ? mFg : C_ALERT);
        dc.clear();
        if (mAlertTurn == null) {
            dc.drawText(cx, cy, Graphics.FONT_LARGE, "FINISH", mid);
            return;
        }
        // A big number with a smaller "/12": the number fonts have digits only on some watches.
        var num = (mLeg + 1).format("%d");
        var of = "/" + mCourse.mX.size();
        var ofFont = Graphics.FONT_LARGE;
        var wOf = dc.getTextWidthInPixels(of, ofFont);
        var room = 2 * chord(rad * 0.62);
        var font = Graphics.FONT_NUMBER_HOT;
        if (dc.getTextWidthInPixels(num, font) + wOf > room) {
            font = Graphics.FONT_NUMBER_MEDIUM;
        }
        if (dc.getTextWidthInPixels(num, font) + wOf > room) {
            font = ofFont;
        }
        var wN = dc.getTextWidthInPixels(num, font);
        var x = cx - (wN + wOf) / 2;
        var y = cy - rad * 0.42;
        dc.drawText(x, y, font, num, left);
        dc.drawText(x + wN, y, ofFont, of, left);

        // a triangle pointing to the side of the turn, and the side in words
        var side = absf(mAlertTurn) < 0.1745 ? 0 : (mAlertTurn > 0 ? 1 : -1);     // 10 degrees
        var t = rad * 0.22;
        y = cy + rad * 0.14;
        dc.fillPolygon(side == 0
            ? [ [cx, y - t], [cx + t, y + t * 0.8], [cx - t, y + t * 0.8] ]
            : [ [cx + side * t, y], [cx - side * t * 0.8, y - t], [cx - side * t * 0.8, y + t] ]);
        dc.drawText(cx, cy + rad * 0.6, Graphics.FONT_LARGE, side == 0 ? "straight" : (side > 0 ? "right" : "left"), mid);
    }

    function onUpdate(dc) {
        if (mAlert > 0) {
            drawAlert(dc);
            return;
        }
        var ringW = (rad * 0.108).toNumber();      // 15 px on the 7X
        var inner = rad - ringW;

        dc.setColor(mFg, mBg);
        dc.clear();

        // Scale across the top half, down to the horizontal: grey ticks every 10 degrees, longer
        // and stronger every 30. No band behind them (owner's choice); the icons sit in the same
        // outer zone.
        var pen = (3 * k + 0.5).toNumber();
        dc.setPenWidth(pen < 1 ? 1 : pen);
        var r0 = rad - 2 * k;
        for (var deg = -90; deg <= 90; deg += 10) {
            var ta = deg * Math.PI / 180.0;
            var ts = Math.sin(ta);
            var tc = Math.cos(ta);
            var major = deg % 30 == 0;
            var r1 = r0 - (major ? ringW * 0.64 : ringW * 0.36);
            dc.setColor(ink(major ? mFg : mTickMinor), Graphics.COLOR_TRANSPARENT);
            dc.drawLine(cx + r0 * ts, cy - r0 * tc, cx + r1 * ts, cy - r1 * tc);
        }
        dc.setPenWidth(1);

        var lineHalf = (rad * 0.025).toNumber() + 1;   // about 4 px either side on the 7X
        if (lineHalf < 2) {
            lineHalf = 2;
        }

        var lineEnd = r0;            // lines run out under their icons at the edge

        if (mHasFix) {
            // Fills first. Each gap between neighbouring lines takes the colour of the line
            // farther from the track.
            if (mRhumbRel * mTargetRel > 0 && absf(mRhumbRel) < absf(mTargetRel)) {
                fillGap(self, dc, 0, mRhumbRel, inner, mRhumbFill);
                fillGap(self, dc, mRhumbRel, mTargetRel, inner, mTargetFill);
            } else {
                fillGap(self, dc, mTargetRel, mTargetRel + norm(mRhumbRel - mTargetRel), inner, mRhumbFill);
                fillGap(self, dc, 0, mTargetRel, inner, mTargetFill);
            }

            // Rhumb gauge and its bar icon at the edge.
            rhumbLine(self, dc, mRhumbRel, lineEnd, lineHalf - 1);
            bar(dc, mRhumbRel, inner + outW, rad - outW, 4 * k, mBg);
            bar(dc, mRhumbRel, inner + 3 * k, rad - 3 * k, 2 * k, mRhumbC);

            // Target line, a little heavier on black-and-white screens.
            outlinedBar(dc, mTargetRel, 0, lineEnd, MONO ? lineHalf + 1 : lineHalf, mTargetC);
        }

        // Track line, always straight up, and its triangle icon.
        outlinedBar(dc, 0, 0, lineEnd, lineHalf, mTrackC);
        dc.setColor(mBg, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon([ [cx, cy - rad], [cx - 9 * k, cy - rad + ringW], [cx + 9 * k, cy - rad + ringW] ]);
        dc.setColor(ink(mTrackC), Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon([ [cx, cy - rad + 5 * k], [cx - 5 * k, cy - rad + ringW - 2 * k], [cx + 5 * k, cy - rad + ringW - 2 * k] ]);

        if (mHasFix) {
            // Target bullseye, drawn over the track icon when they coincide. The disc fills the
            // whole icon zone; the black edge only shows over other lines.
            var bx = px(mTargetRel, rad - ringW / 2.0);
            var by = py(mTargetRel, rad - ringW / 2.0);
            var br = ringW / 2;
            dc.setColor(mBg, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(bx, by, br + outW);
            dc.setColor(ink(mTargetC), Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(bx, by, br);
            dc.setColor(mBg, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(bx, by, 2 * k < 1 ? 1 : 2 * k);
        }

        // Arrow at the centre: black outline, then two halves so the notch stays open.
        var s = rad / 260.0;
        var tipY = cy - 38 * s;
        var baseY = cy + 30 * s;
        var notchY = cy + 14 * s;
        var halfBase = 30 * s;
        dc.setColor(mBg, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon([ [cx, tipY - 4 * k], [cx - halfBase - 3 * k, baseY + 2 * k], [cx + halfBase + 3 * k, baseY + 2 * k] ]);
        dc.setColor(ink(mArrowC), Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon([ [cx, tipY], [cx - halfBase, baseY], [cx, notchY] ]);
        dc.fillPolygon([ [cx, tipY], [cx + halfBase, baseY], [cx, notchY] ]);

        drawNavRow(dc);
        drawSlots(dc);
    }

    // Approach angle, waypoint number and the distance to the waypoint.
    function drawNavRow(dc) {
        var y = cy + rad * 0.235;
        var mid = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        if (!mHasFix) {
            dc.setColor(mFg, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, y, Graphics.FONT_SMALL, mCourse.isValid() ? "NO GPS" : "NO COURSE", mid);
            return;
        }
        var angleText = whole(absf(mTargetRel) * 180.0 / Math.PI) + "°";
        var distText = formatLegDistance(mDist);
        var bigFont = Graphics.FONT_SMALL;
        var smallFont = Graphics.FONT_SMALL;
        var unitFont = Graphics.FONT_XTINY;
        var unitGap = 2 * k;
        var gap = 8 * k;        // either side of the waypoint number
        // half the width of the screen at this row (the dial is smaller than the screen on watches
        // with a subscreen)
        var dy = y - mScreenY;
        var edge = Math.sqrt(mScreenR * mScreenR - dy * dy) - 0.10 * rad;
        // Number of the waypoint we are heading for and the number of waypoints, as the course
        // maker numbers them (the first course point is 1).
        var total = mCourse.mX.size();
        var wpText = (mLeg + 1) + "/" + total;
        // The waypoint number and the distance use the larger font when the row has room for it,
        // and the number of waypoints is left out when there is no room even in the smaller one.
        // Measured with the widest texts the row can show, so the layout does not change on the
        // water.
        var fits = navFits(dc, edge - gap, total, bigFont, smallFont);
        if (!fits) {
            smallFont = Graphics.FONT_TINY;
            fits = navFits(dc, edge - gap, total, bigFont, smallFont);
        }
        if (!fits) {
            wpText = (mLeg + 1).format("%d");
        }
        var wA = dc.getTextWidthInPixels(angleText, bigFont);
        var wD = dc.getTextWidthInPixels(distText, smallFont);
        var unitText = legUnit(mDist);
        var wU = dc.getTextWidthInPixels(unitText, unitFont);
        var wpHalf = dc.getTextWidthInPixels(wpText, smallFont) / 2.0;
        // Row order: approach angle, waypoint number, distance. The waypoint number is centred on
        // the screen. The angle is anchored to the left edge of the screen at this row and the
        // distance to the right edge, so neither moves with the width of the other. On a screen
        // too small for that, they sit against the waypoint number instead.
        var angleX = cx - edge;
        if (angleX > cx - wpHalf - gap - wA) {
            angleX = cx - wpHalf - gap - wA;
        }
        var x = cx + edge - (wD + unitGap + wU);
        if (x < cx + wpHalf + gap) {
            x = cx + wpHalf + gap;
        }

        var left = Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER;
        dc.setColor(ink(mTargetText), Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, y, smallFont, wpText, mid);
        // black on white: the angle is the number read most, and orange is weak on white in sun
        dc.setColor(mBg == C_WHITE ? mFg : ink(mTargetText), Graphics.COLOR_TRANSPARENT);
        dc.drawText(angleX, y, bigFont, angleText, left);

        var near = mDist < NEAR_WP_M;
        var tone = near ? mTargetText : mFg;
        if (MONO && near) {
            // no orange on black-and-white screens: show the distance inverted instead
            var fh = dc.getFontHeight(smallFont);
            dc.setColor(mFg, Graphics.COLOR_TRANSPARENT);
            dc.fillRoundedRectangle(x - 2, y - fh / 2, wD + unitGap + wU + 4, fh, 3);
            dc.setColor(mBg, Graphics.COLOR_TRANSPARENT);
        } else {
            dc.setColor(ink(tone), Graphics.COLOR_TRANSPARENT);
        }
        dc.drawText(x, y, smallFont, distText, left);
        // tiny units marker after the distance, a little low so it sits near the baseline
        dc.drawText(x + wD + unitGap, y + 2 * k, unitFont, unitText, left);
    }

    // Whether the widest nav row fits: half is the room from the screen's centre to either side.
    function navFits(dc, half, total, bigFont, font) {
        half -= dc.getTextWidthInPixels(total + "/" + total, font) / 2;
        return dc.getTextWidthInPixels("180°", bigFont) <= half &&
            dc.getTextWidthInPixels(mUnits == 1 ? "5250" : "99.9", font) + 2 * k +
            dc.getTextWidthInPixels("km", Graphics.FONT_XTINY) <= half;
    }

    // The unit of the leg distance as formatLegDistance shows it.
    function legUnit(m) {
        if (m >= mUnitM) {
            return mUnits == 1 ? "mi" : (mUnits == 2 ? "NM" : "km");
        }
        return mUnits == 1 ? "ft" : "m";
    }

    // Up to three data fields: two side by side, one centred below.
    function drawSlots(dc) {
        var n = mSlotCount;
        if (n <= 0) {
            return;
        }
        var mid = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        dc.setColor(mFg, Graphics.COLOR_TRANSPARENT);
        var a = slotText(mSlots[0]);
        if (n == 1) {
            var f1 = fitFont(dc, a, null, 0, 0.60,
                [ Graphics.FONT_NUMBER_HOT, Graphics.FONT_NUMBER_MEDIUM, Graphics.FONT_NUMBER_MILD ]);
            dc.drawText(cx, cy + rad * 0.60, f1, a, mid);
            return;
        }
        var b = slotText(mSlots[1]);
        var y = 0.48;
        var f;
        if (n == 2) {
            f = fitFont(dc, a, b, 0.55, 0, [ Graphics.FONT_NUMBER_MEDIUM, Graphics.FONT_NUMBER_MILD, null ]);
            if (f == null) {
                // too long for the number fonts: use the wider row higher up, as with three fields
                f = fitFont(dc, a, b, y, 0, [ Graphics.FONT_LARGE, Graphics.FONT_MEDIUM, Graphics.FONT_SMALL ]);
            } else {
                y = 0.55;
            }
        } else {
            var c = slotText(mSlots[2]);
            f = fitFont(dc, a, b, y, 0,
                [ Graphics.FONT_NUMBER_MILD, Graphics.FONT_LARGE, Graphics.FONT_MEDIUM, Graphics.FONT_SMALL ]);
            var fc = fitFont(dc, c, null, 0, 0.755, [ f, Graphics.FONT_LARGE, Graphics.FONT_MEDIUM, Graphics.FONT_SMALL ]);
            if (fc != f) {
                f = fitFont(dc, a, b, y, 0, [ fc, Graphics.FONT_SMALL ]);
            }
            dc.drawText(cx, cy + rad * 0.755, f, c, mid);
        }
        dc.drawText(cx - rad * 0.42, cy + rad * y, f, a, mid);
        dc.drawText(cx + rad * 0.42, cy + rad * y, f, b, mid);
    }

    // The largest of fonts (largest first) in which the text fits. With b, a and b are a
    // side-by-side pair centred 0.42 rad either side at pairY (fraction of rad below centre):
    // they must not touch and must stay inside the round edge. Without b, a is centred at
    // soloY. Long values, such as a lap time over an hour, step the whole set down.
    function fitFont(dc, a, b, pairY, soloY, fonts) {
        var off = rad * 0.42;
        for (var i = 0; i < fonts.size() - 1; i++) {
            var f = fonts[i];
            var half = dc.getFontHeight(f) / 2.0;
            var wa = dc.getTextWidthInPixels(a, f);
            if (b != null) {
                var wb = dc.getTextWidthInPixels(b, f);
                var room = chord(rad * pairY + half * 0.5) - off - 1;
                if ((wa + wb) / 2 + 8 * k <= 2 * off && wa / 2 <= room && wb / 2 <= room) {
                    return f;
                }
            } else if (wa / 2 <= chord(rad * soloY + half * 0.5) - 1) {
                return f;
            }
        }
        return fonts[fonts.size() - 1];
    }

    // Half-width of the screen at dy below the centre.
    function chord(dy) {
        if (dy >= rad) {
            return 0;
        }
        return Math.sqrt(rad * rad - dy * dy);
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

    // Distance to the waypoint: km, miles or nautical miles with a decimal when far; whole
    // metres (feet in statute units) when close.
    function formatLegDistance(m) {
        if (m >= mUnitM) {
            return (m / mUnitM).format("%.1f");
        }
        if (mUnits == 1) {
            return (((m * 3.28084) / 50).toNumber() * 50).format("%d");
        }
        return ((m / 10).toNumber() * 10).format("%d");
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
