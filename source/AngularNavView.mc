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

    // Colours chosen from the 64-colour palette of the fenix 7X display.
    const C_BLACK = 0x000000;
    const C_WHITE = 0xFFFFFF;
    const C_RING = 0xAAAAAA;
    const C_TICK_MAJOR = 0xAAAAAA;
    const C_TICK_MINOR = 0x555555;
    const C_TRACK = 0x55AAFF;
    const C_TARGET = 0xFFAA00;
    const C_TARGET_FILL = 0xAA5500;
    const C_RHUMB = 0xAAAAAA;
    const C_RHUMB_FILL = 0x555555;
    const C_ARROW = 0xFF5555;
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
    var mNextRel = null;     // heading after the waypoint, relative to track (null on the last leg)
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
        mNextRel = mLeg < last ? norm(Math.atan2(xs[mLeg + 1] - tx, ys[mLeg + 1] - ty) - track) : null;
        mHasFix = true;
    }

    // ---------------------------------------------------------------- drawing

    var cx = 140;
    var cy = 140;
    var rad = 140;
    var k = 1.0;        // scale: 1 on the 280 px fenix 7X the design was drawn for
    var outW = 1;       // black outline width

    function px(a, r) {
        return cx + r * Math.sin(a);
    }

    function py(a, r) {
        return cy - r * Math.cos(a);
    }

    // On black-and-white screens every colour but black is drawn white.
    function ink(color) {
        return (MONO && color != C_BLACK) ? C_WHITE : color;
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
        bar(dc, a, r0, r1 + outW, halfW + outW, C_BLACK);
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
        dc.setColor(C_BLACK, MONO ? C_WHITE : C_ALERT);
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

        dc.setColor(C_WHITE, C_BLACK);
        dc.clear();

        // Scale across the top half, down to the horizontal: grey ticks every 10 degrees, longer
        // and lighter every 30. No band behind them (owner's choice); the icons sit in the same
        // outer zone.
        var pen = (2 * k + 0.5).toNumber();
        dc.setPenWidth(pen < 1 ? 1 : pen);
        var r0 = rad - 2 * k;
        for (var deg = -90; deg <= 90; deg += 10) {
            var ta = deg * Math.PI / 180.0;
            var ts = Math.sin(ta);
            var tc = Math.cos(ta);
            var major = deg % 30 == 0;
            var r1 = r0 - (major ? ringW * 0.64 : ringW * 0.36);
            dc.setColor(ink(major ? C_TICK_MAJOR : C_TICK_MINOR), Graphics.COLOR_TRANSPARENT);
            dc.drawLine(cx + r0 * ts, cy - r0 * tc, cx + r1 * ts, cy - r1 * tc);
        }
        dc.setPenWidth(1);

        var lineHalf = (rad * 0.019).toNumber() + 1;   // about 3 px either side on the 7X
        if (lineHalf < 2) {
            lineHalf = 2;
        }

        var lineEnd = r0;            // lines run out under their icons at the edge

        if (mHasFix) {
            // Fills first. Each gap between neighbouring lines takes the colour of the line
            // farther from the track.
            if (mRhumbRel * mTargetRel > 0 && absf(mRhumbRel) < absf(mTargetRel)) {
                fillGap(self, dc, 0, mRhumbRel, inner, C_RHUMB_FILL);
                fillGap(self, dc, mRhumbRel, mTargetRel, inner, C_TARGET_FILL);
            } else {
                fillGap(self, dc, mTargetRel, mTargetRel + norm(mRhumbRel - mTargetRel), inner, C_RHUMB_FILL);
                fillGap(self, dc, 0, mTargetRel, inner, C_TARGET_FILL);
            }

            // Rhumb gauge and its bar icon at the edge.
            rhumbLine(self, dc, mRhumbRel, lineEnd, lineHalf - 1);
            bar(dc, mRhumbRel, inner + outW, rad - outW, 4 * k, C_BLACK);
            bar(dc, mRhumbRel, inner + 3 * k, rad - 3 * k, 2 * k, C_RHUMB);

            // Target line, a little heavier on black-and-white screens.
            outlinedBar(dc, mTargetRel, 0, lineEnd, MONO ? lineHalf + 1 : lineHalf, C_TARGET);
        }

        // Track line, always straight up, and its triangle icon.
        outlinedBar(dc, 0, 0, lineEnd, lineHalf, C_TRACK);
        dc.setColor(C_BLACK, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon([ [cx, cy - rad], [cx - 9 * k, cy - rad + ringW], [cx + 9 * k, cy - rad + ringW] ]);
        dc.setColor(ink(C_TRACK), Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon([ [cx, cy - rad + 5 * k], [cx - 5 * k, cy - rad + ringW - 2 * k], [cx + 5 * k, cy - rad + ringW - 2 * k] ]);

        if (mHasFix) {
            // Target bullseye, drawn over the track icon when they coincide. The disc fills the
            // whole icon zone; the black edge only shows over other lines.
            var bx = px(mTargetRel, rad - ringW / 2.0);
            var by = py(mTargetRel, rad - ringW / 2.0);
            var br = ringW / 2;
            dc.setColor(C_BLACK, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(bx, by, br + outW);
            dc.setColor(ink(C_TARGET), Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(bx, by, br);
            dc.setColor(C_BLACK, Graphics.COLOR_TRANSPARENT);
            dc.fillCircle(bx, by, 2 * k < 1 ? 1 : 2 * k);
        }

        // Arrow at the centre: black outline, then two halves so the notch stays open.
        var s = rad / 260.0;
        var tipY = cy - 38 * s;
        var baseY = cy + 30 * s;
        var notchY = cy + 14 * s;
        var halfBase = 30 * s;
        dc.setColor(C_BLACK, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon([ [cx, tipY - 4 * k], [cx - halfBase - 3 * k, baseY + 2 * k], [cx + halfBase + 3 * k, baseY + 2 * k] ]);
        dc.setColor(ink(C_ARROW), Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon([ [cx, tipY], [cx - halfBase, baseY], [cx, notchY] ]);
        dc.fillPolygon([ [cx, tipY], [cx + halfBase, baseY], [cx, notchY] ]);

        drawNavRow(dc);
        drawSlots(dc);
    }

    // Approach angle, the next-heading arrow and the distance to the waypoint.
    function drawNavRow(dc) {
        var y = cy + rad * 0.235;
        var mid = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        if (!mHasFix) {
            dc.setColor(C_WHITE, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, y, Graphics.FONT_SMALL, mCourse.isValid() ? "NO GPS" : "NO COURSE", mid);
            return;
        }
        var angleText = whole(absf(mTargetRel) * 180.0 / Math.PI) + "°";
        var distText = formatLegDistance(mDist);
        var bigFont = Graphics.FONT_SMALL;
        var smallFont = Graphics.FONT_TINY;
        var wA = dc.getTextWidthInPixels(angleText, bigFont);
        var wD = dc.getTextWidthInPixels(distText, smallFont);
        var unitFont = Graphics.FONT_XTINY;
        var unitText = legUnit(mDist);
        var wU = dc.getTextWidthInPixels(unitText, unitFont);
        var unitGap = 2 * k;
        var arrowW = 14 * k;
        var gap = 14 * k;
        // Number of the waypoint we are heading for, as the course maker numbers it (the first
        // course point is 1). Orange badge, black digits.
        var wpText = (mLeg + 1).format("%d");
        // The box is as tall as the digits of the approach angle and centred on them. Where the
        // digits sit comes from the font's own metrics (the line box is centred on y; digits stand
        // on the baseline, ascent below the top of the line, and are about 0.75 of the ascent
        // tall), so it holds for every watch's fonts. wpH is the digit height of the big font.
        var wpFont = smallFont;
        var ascA = Graphics.getFontAscent(bigFont);
        var wpH = (ascA * 0.75 + 0.5).toNumber();
        var midA = y - dc.getFontHeight(bigFont) / 2.0 + ascA - wpH / 2.0;   // middle of those digits
        var ascW = Graphics.getFontAscent(wpFont);
        var capW = ascW * 0.75;
        var wpY = (midA + capW / 2.0 + dc.getFontHeight(wpFont) / 2.0 - ascW + 0.5).toNumber();
        if (rad < 200) {
            wpY = wpY - 1;      // measured on many watches: the digits sit 1 px low on the smaller fonts
        }
        var wpW = dc.getTextWidthInPixels(wpText, wpFont) + 8 * k;
        if (wpW < wpH) {
            wpW = wpH;
        }
        var wpGap = 10 * k;
        // Row order: approach angle, waypoint badge, arrow, distance. The badge is centred on the
        // screen. The angle is anchored to the left edge of the screen at this row and the
        // distance group to the right edge, so neither moves with the width of the other. On a
        // screen too small for that, they sit against the badge instead.
        var edge = chord(y - cy) - 0.10 * rad;
        var x = cx - wpW / 2;
        var bx = x;
        var angleX = cx - edge;
        if (angleX > bx - wpGap - wA) {
            angleX = bx - wpGap - wA;
        }
        var groupX = cx + edge - (arrowW + 4 * k + wD + unitGap + wU);
        if (groupX < bx + wpW + gap) {
            groupX = bx + wpW + gap;
        }

        var left = Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER;
        dc.setColor(ink(C_TARGET), Graphics.COLOR_TRANSPARENT);
        dc.fillRoundedRectangle(x, (midA - wpH / 2.0 + 0.5).toNumber(), wpW, wpH, wpH / 4);
        dc.setColor(C_BLACK, Graphics.COLOR_TRANSPARENT);
        // The fonts' side bearings put the ink up to 1 px off the middle of the text width:
        // one digit sits right of centre on small screens, two digits on the largest.
        var wpShift = 0;
        if (wpText.length() == 1) {
            wpShift = rad < 150 ? -1 : 0;
        } else {
            wpShift = rad >= 200 ? -1 : 0;
        }
        dc.drawText(x + wpW / 2 + wpShift, wpY, wpFont, wpText, mid);

        dc.setColor(ink(C_TARGET), Graphics.COLOR_TRANSPARENT);
        dc.drawText(angleX, y, bigFont, angleText, left);
        x = groupX;

        var near = mDist < NEAR_WP_M;
        var tone = near ? C_TARGET : C_RING;
        if (mNextRel != null) {
            smallArrow(dc, x + arrowW / 2, y, mNextRel, tone);
        }
        x = x + arrowW + 4 * k;
        if (MONO && near) {
            // no orange on black-and-white screens: show the distance inverted instead
            var fh = dc.getFontHeight(smallFont);
            dc.setColor(C_WHITE, Graphics.COLOR_TRANSPARENT);
            dc.fillRoundedRectangle(x - 2, y - fh / 2, wD + unitGap + wU + 4, fh, 3);
            dc.setColor(C_BLACK, Graphics.COLOR_TRANSPARENT);
        } else {
            dc.setColor(ink(tone), Graphics.COLOR_TRANSPARENT);
        }
        dc.drawText(x, y, smallFont, distText, left);
        // tiny units marker after the distance, a little low so it sits near the baseline
        dc.drawText(x + wD + unitGap, y + 2 * k, unitFont, unitText, left);
    }

    // The unit of the leg distance as formatLegDistance shows it.
    function legUnit(m) {
        if (m >= mUnitM) {
            return mUnits == 1 ? "mi" : (mUnits == 2 ? "NM" : "km");
        }
        return mUnits == 1 ? "ft" : "m";
    }

    // A small arrow centred on (ax, ay) pointing along angle a.
    function smallArrow(dc, ax, ay, a, color) {
        var sn = Math.sin(a);
        var cs = Math.cos(a);
        // points in arrow space (x right, y up the shaft) as x, y pairs, rotated by a
        var shape = [ 0, 7, 5, 1, 1.5, 1, 1.5, -7, -1.5, -7, -1.5, 1, -5, 1 ];
        var pts = new [7];
        for (var i = 0; i < 7; i++) {
            var sx = shape[2 * i];
            var sy = shape[2 * i + 1];
            pts[i] = [ ax + (sx * cs + sy * sn) * k, ay + (sx * sn - sy * cs) * k ];
        }
        dc.setColor(ink(color), Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon(pts);
    }

    // Up to three data fields: two side by side, one centred below.
    function drawSlots(dc) {
        var n = mSlotCount;
        if (n <= 0) {
            return;
        }
        var mid = Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER;
        dc.setColor(C_WHITE, Graphics.COLOR_TRANSPARENT);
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
