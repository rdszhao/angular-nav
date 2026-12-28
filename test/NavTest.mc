using Toybox.Activity;
using Toybox.Position;
using Toybox.Math;
using Toybox.Test;
using Toybox.Graphics;
using Toybox.System;

// Only test.jungle includes this folder, so nothing here reaches the field itself. Functions marked
// (:test) are the tests; the rest are helpers.

// The Activity.Info fields that compute() reads.
class FakeInfo {
    var currentLocation = null;
    var currentLocationAccuracy = 4;
    var timerState = Activity.TIMER_STATE_ON;
    var timerTime = 1000;
    var track = 0.0001;         // north; exactly 0 counts as missing
    var currentHeading = 0.0;
    var currentSpeed = 3.0;

    function initialize() {
    }
}

// Three waypoints: the start, 1000 m north of it, then 1000 m east of that.
function navView() {
    var v = new AngularNavView();
    var m = 180.0d / Math.PI / 6371000.0d;      // degrees per metre
    var lat = (21.0d + 1000 * m).format("%.7f");
    var lon = (-157.0d + 1000 * m / Math.cos(21.0d * Math.PI / 180)).format("%.7f");
    v.mCourse.load("21.0,-157.0;" + lat + ",-157.0;" + lat + "," + lon);
    v.mArriveRadius = 40;
    v.resetProgress();
    return v;
}

// An update at a position in metres east and north of the first waypoint.
function infoAt(east, north) {
    var m = 180.0d / Math.PI / 6371000.0d;
    var info = new FakeInfo();
    info.currentLocation = new Position.Location({
        :latitude => 21.0d + north * m,
        :longitude => -157.0d + east * m / Math.cos(21.0d * Math.PI / 180),
        :format => :degrees
    });
    return info;
}

function at(v, east, north) {
    v.compute(infoAt(east, north));
}

function near(a, b, tol) {
    return absf(a - b) <= tol;
}

(:test)
function startsBehind(logger) {
    var v = navView();
    at(v, 0, -500);
    logger.debug("leg " + v.mLeg + " dist " + v.mDist);
    return v.mLeg == 0 && near(v.mDist, 500, 1);
}

(:test)
function reachesFirst(logger) {
    var v = navView();
    at(v, 0, -500);
    at(v, 0, -30);
    logger.debug("leg " + v.mLeg);
    return v.mLeg == 1;
}

(:test)
function startsPast(logger) {
    var v = navView();
    at(v, 0, 200);
    logger.debug("leg " + v.mLeg);
    return v.mLeg == 1;
}

(:test)
function crossesWide(logger) {
    var v = navView();
    at(v, 100, -200);
    var before = v.mLeg;
    at(v, 100, 5);
    logger.debug("leg " + before + " then " + v.mLeg);
    return before == 0 && v.mLeg == 1;
}

(:test)
function farAwayStays(logger) {
    var v = navView();
    at(v, 0, 5000);
    logger.debug("leg " + v.mLeg);
    return v.mLeg == 0;
}

(:test)
function timerOff(logger) {
    var v = navView();
    var info = infoAt(0, 200);
    info.timerState = Activity.TIMER_STATE_OFF;
    v.compute(info);
    logger.debug("leg " + v.mLeg + " gauge " + v.mRhumbRel);
    return v.mLeg == 0 && v.mRhumbRel == 0;
}

(:test)
function gaugeFromStart(logger) {
    var v = navView();
    at(v, 200, -500);
    at(v, 200, -250);           // 92.8 m off the line from the start position to waypoint 1
    logger.debug("off " + v.mOffMetres);
    return near(v.mOffMetres, 92.8, 1);
}

(:test)
function settingsKeepProgress(logger) {
    var v = navView();
    var text = v.prop("course");
    v.mCourseHash = (text == null ? "" : text).hashCode();
    at(v, 0, -500);
    at(v, 0, -30);
    v.loadSettings();
    v.loadSettings();
    logger.debug("leg " + v.mLeg);
    return v.mLeg == 1 && v.mStartX != null;
}

(:test)
function resetGoesBack(logger) {
    var v = navView();
    at(v, 0, -500);
    at(v, 0, -30);
    v.onTimerReset();
    logger.debug("leg " + v.mLeg);
    return v.mLeg == 0 && v.mStartX == null;
}

// Start behind, reach waypoint 1, then waypoint 2, where the course turns right.
function toSecondLeg() {
    var v = navView();
    at(v, 0, -500);
    at(v, 0, -30);
    at(v, 0, 500);
    at(v, 0, 970);
    return v;
}

(:test)
function alertOnReach(logger) {
    var v = toSecondLeg();
    logger.debug("alert " + v.mAlert + " leg " + v.mLeg + " turn " + v.mAlertTurn);
    return v.mAlert == 4 && v.mLeg == 2 && v.mAlertTurn > 1.0;
}

(:test)
function alertCloses(logger) {
    var v = toSecondLeg();
    var before = v.mAlert;
    for (var i = 0; i < 4; i++) {
        v.compute(new FakeInfo());      // no location: the GPS dropped out
    }
    logger.debug("alert " + before + " then " + v.mAlert);
    return before == 4 && v.mAlert == 0;
}

(:test)
function silentStartPast(logger) {
    var v = navView();
    at(v, 0, 200);
    logger.debug("leg " + v.mLeg + " alert " + v.mAlert);
    return v.mLeg == 1 && v.mAlert == 0;
}

(:test)
function startOnLineAlerts(logger) {
    var v = navView();
    at(v, 0, 10);
    logger.debug("leg " + v.mLeg + " alert " + v.mAlert);
    return v.mLeg == 1 && v.mAlert == 4;
}

(:test)
function finishOnce(logger) {
    var v = toSecondLeg();
    at(v, 1000, 1000);
    var first = v.mAlert == 4 && v.mAlertTurn == null && v.mDone;
    for (var i = 0; i < 5; i++) {
        at(v, 900, 1000);
    }
    at(v, 1000, 1000);
    logger.debug("first " + first + " done " + v.mDone + " alert " + v.mAlert);
    return first && v.mDone && v.mAlertTurn == null && v.mAlert == 0;
}

(:test)
function finishPassedWide(logger) {
    var v = toSecondLeg();
    at(v, 990, 1100);
    var before = v.mDone;
    at(v, 1010, 1100);
    logger.debug("done " + before + " then " + v.mDone);
    return !before && v.mDone;
}

(:test)
function resetClearsAlert(logger) {
    var v = toSecondLeg();
    at(v, 1000, 1000);
    var before = v.mDone && v.mAlert > 0;
    v.onTimerReset();
    logger.debug("before " + before + " alert " + v.mAlert + " done " + v.mDone);
    return before && v.mAlert == 0 && !v.mDone;
}

(:test)
function whiteBackgroundByDefault(logger) {
    var v = navView();
    logger.debug("paper " + v.mBg + " ink " + v.mFg);
    return v.mBg == 0xFFFFFF && v.mFg == 0x000000;
}

(:test)
function blackBackground(logger) {
    var v = navView();
    v.setTheme(1);
    logger.debug("paper " + v.mBg + " ink " + v.mFg);
    return v.mBg == 0x000000 && v.mFg == 0xFFFFFF;
}

// Black-and-white watches: everything that is not background is drawn in the text colour.
(:test)
function inkIsNeverBackground(logger) {
    var v = navView();
    for (var t = 0; t < 2; t++) {
        v.setTheme(t);
        var all = [ v.mFg, v.mTrackC, v.mTargetC, v.mRhumbC, v.mRhumbFill, v.mDistC ];
        for (var i = 0; i < all.size(); i++) {
            if (v.ink(all[i]) == v.mBg || MONO && v.ink(all[i]) != v.mFg) {
                logger.debug("theme " + t + " colour " + i);
                return false;
            }
        }
    }
    return true;
}

// Level with the finish but 800 m wide of it is not finishing; arriving there afterwards is.
(:test)
function finishNotFarWide(logger) {
    var v = toSecondLeg();
    at(v, 990, 1800);
    at(v, 1010, 1800);
    var early = v.mDone;
    at(v, 1000, 1000);
    logger.debug("early " + early + " done " + v.mDone + " alert " + v.mAlert);
    return !early && v.mDone && v.mAlert == 4;
}

// A short last leg, 3 km north then 300 m west, approached 600 m wide on the far side.
(:test)
function finishNotOnShortLastLeg(logger) {
    var v = navView();
    v.mCourse.mX = [0.0, 0.0, -300.0];
    v.mCourse.mY = [0.0, 3000.0, 3000.0];
    at(v, 0, 0);
    at(v, -600, 2900);
    at(v, -600, 3010);
    var early = v.mDone;
    var leg = v.mLeg;
    at(v, -300, 3000);
    logger.debug("early " + early + " leg " + leg + " done " + v.mDone);
    return leg == 2 && !early && v.mDone && v.mAlertTurn == null;
}

// The distance is drawn in the violet of the gauge: the dark shade of the bar on white. The bar is
// white on a black background, so there the distance takes the shade of the fill.
(:test)
function distanceMatchesGauge(logger) {
    var v = navView();
    var white = v.mDistC == 0x5500AA && v.mDistC == v.mRhumbC;
    v.setTheme(1);
    logger.debug("white " + white + " black " + v.mDistC);
    return white && v.mDistC == v.mRhumbFill && v.mDistC == 0xAA55FF;
}

function layoutDc(v, size) {
    var o = { :width => size, :height => size };
    var b = Graphics has :createBufferedBitmap ? Graphics.createBufferedBitmap(o).get() : new Graphics.BufferedBitmap(o);
    var dc = b.getDc();
    v.onLayout(dc);
    return dc;
}

// The first line and the data fields, from the shortest kind of text to the longest.
function textSets() {
    return [
        [ ["8", "8.88", "km"], ["88.8", "8:88", "888"] ],
        [ ["88", "8.88", "km"], ["88.8", "88:88", "888"] ],
        [ ["88", "8.88", "km"], ["88.8", "8:88:88", "888"] ],
        [ ["88", "8.88", "km"], ["8:88:88", "8:88:88", "8:88:88"] ],
        [ ["88", "8.88", "NM"], ["888", "888"] ],
        [ ["88", "8.88", "km"], ["8:88:88", "8:88:88"] ],
        [ ["88", "8.88", "km"], ["8:88:88"] ],
        [ ["88", "8.88", "km"], [] ]
    ];
}

// Whether a text of this half width, with its baseline at y and digits of this height, is inside the band.
function clear(v, half, y, cap) {
    var far = v.cy - (y - cap) > y - v.cy ? v.cy - (y - cap) : y - v.cy;
    return Math.sqrt(half * half + far * far) < v.rad - 28 * v.k;
}

// Every text stays inside the band and under the pointer, and no row touches the next one.
(:test)
function rowsDoNotOverlap(logger) {
    var v = navView();
    var dc = layoutDc(v, System.getDeviceSettings().screenWidth);
    var sets = textSets();
    var ok = true;
    for (var n = 0; n < sets.size(); n++) {
        var rows = v.arrangeAll(dc, sets[n][0], sets[n][1]);
        var above = v.cy - v.rad + 55 * v.k;        // the foot of the pointer
        for (var i = 0; i < rows.size(); i++) {
            var cap = v.capHeight(v.rowFont(i));
            var y = v.mBase[i];
            var good = y - cap >= above + 2;
            if (i == 0) {
                var half = v.distHalf(dc, rows[0][1], rows[0][2]);
                good = good && clear(v, half, y, cap)
                    && clear(v, half + v.WP_GAP * v.k + dc.getTextWidthInPixels(rows[0][0], v.wpFont()), y, v.capHeight(v.wpFont()));
            } else {
                good = good && clear(v, v.rowWidth(dc, rows[i], i) / 2, y, cap);
            }
            logger.debug(n + "." + i + " cap " + cap.format("%d") + " base " + (y - v.cy).format("%d") + (good ? "" : " BAD"));
            ok = ok && good;
            above = y;
        }
    }
    return ok;
}

// The rows fill the space: no row could take the next larger font.
(:test)
function rowsFillTheSpace(logger) {
    var v = navView();
    var dc = layoutDc(v, System.getDeviceSettings().screenWidth);
    var sets = textSets();
    for (var n = 0; n < sets.size(); n++) {
        var rows = v.arrangeAll(dc, sets[n][0], sets[n][1]);
        for (var i = 0; i < rows.size(); i++) {
            if (v.mayGrow(i)) {
                v.resize(i, 1);
                if (v.place(dc, rows, v.minGap())) {
                    logger.debug(n + "." + i + " could be larger");
                    return false;
                }
                v.resize(i, -1);
            }
        }
    }
    return true;
}

// The size follows the kind of text, not the digits, so it does not change from second to second.
(:test)
function templatesKeepSize(logger) {
    var v = navView();
    return v.wide("9.4", "88.8").equals("88.8") && v.wide("12.6", "88.8").equals("88.8")
        && v.wide("4:32", "888").equals("8:88") && v.wide("99", "888").equals("888")
        && v.wide("1:16:02", "888").equals("8:88:88");
}

// The first field is the largest number. The distance has the size of the two small fields.
(:test)
function sizesKeepTheirOrder(logger) {
    var v = navView();
    var dc = layoutDc(v, System.getDeviceSettings().screenWidth);
    var fields = [ ["88.8", "8:88", "888"], ["88.8", "88:88", "888"], ["88.8", "8:88:88", "888"] ];
    for (var n = 0; n < fields.size(); n++) {
        v.arrangeAll(dc, ["88", "8.88", "km"], fields[n]);
        logger.debug(n + ": distance " + v.mStep[0] + " first " + v.mStep[1] + " small " + v.mStep[2]);
        // on the smallest screens long texts get a row each, and the distance its own size
        if (!v.mStack && (v.mStep[1] <= v.mStep[2] || v.mStep[0] != v.mStep[2])) {
            return false;
        }
    }
    return true;
}

// The waypoint behind is on the left and the next one on the right. Nothing is behind you before you
// reach waypoint 1, and nothing is next after the finish.
(:test)
function numbersBesideDistance(logger) {
    var v = navView();
    var last = v.mCourse.mX.size();
    v.mLeg = 0;
    var ok = v.behind() == null && v.ahead() == 1;
    v.mLeg = 1;
    ok = ok && v.behind() == 1 && v.ahead() == 2;
    v.mLeg = last - 1;
    ok = ok && v.behind() == last - 1 && v.ahead() == last;
    v.mDone = true;
    logger.debug("after the finish: " + v.behind() + " and " + v.ahead());
    return ok && v.behind() == last && v.ahead() == null;
}

// The distance stays in km, miles or nautical miles: hundredths under 1, tenths from there.
(:test)
function distanceKeepsUnit(logger) {
    var v = navView();
    v.mUnitM = 1000.0;
    var texts = [ v.formatLegDistance(950.0), v.formatLegDistance(84.0), v.formatLegDistance(1444.0),
        v.formatLegDistance(996.0), v.formatLegDistance(12440.0),
        v.formatLegDistance(150400.0), v.formatLegDistance(5.0e6) ];
    logger.debug(texts.toString());
    return texts[0].equals("0.95") && texts[1].equals("0.08") && texts[2].equals("1.4")
        && texts[3].equals("1.0") && texts[4].equals("12.4")
        && texts[5].equals("150") && texts[6].equals("999");
}

// A course of n points, 300 m apart.
function longCourse(n) {
    var text = "";
    for (var i = 0; i < n; i++) {
        text += (21.3 + i * 0.0027).format("%.5f") + ",-157.8;";
    }
    var c = new Course();
    c.load(text);
    return c.mX;
}

// The field keeps 64 waypoints. Of a longer course it keeps every other one, and always the finish.
(:test)
function keeps64Waypoints(logger) {
    var most = longCourse(64).size();
    var ys = longCourse(66);
    logger.debug("64 gives " + most + ", 66 gives " + ys.size());
    return most == 64 && ys.size() == 34;
}

// GPX text is not a course: the field reads only the plain list. The last text has a list inside a name.
(:test)
function gpxIsNotRead(logger) {
    var texts = [
        "<gpx><rte><rtept lat=\"21.3\" lon=\"-157.8\"/><rtept lat=\"21.4\" lon=\"-157.8\"/></rte></gpx>",
        "<gpx><trk><trkseg><trkpt lat=\"21.3\" lon=\"-157.8\"/><trkpt lat=\"21.4\" lon=\"-157.8\"/></trkseg></trk></gpx>",
        "<gpx><wpt lat='21.3' lon='-157.8'></wpt><wpt lat='21.4' lon='-157.8'></wpt></gpx>",
        "<gpx><name>A;21.3,-157.8;21.4,-157.8;</name></gpx>"
    ];
    var ok = true;
    for (var i = 0; i < texts.size(); i++) {
        var c = navView().mCourse;      // it holds a course, which must go
        c.load(texts[i]);
        logger.debug(i + " gives " + c.mX.size());
        ok = ok && !c.isValid();
    }
    return ok;
}

// A list may have a space after a comma or a semicolon, and an entry that is not a point is skipped.
(:test)
function listWithSpaces(logger) {
    var c = new Course();
    c.load("21.3, -157.8; 21.4, -157.8;start;21.5,-157.8");
    logger.debug(c.mX.size() + " waypoints, the last " + c.mY[c.mY.size() - 1] + " m north");
    return c.mX.size() == 3 && near(c.mY[2], 22239, 2);
}
