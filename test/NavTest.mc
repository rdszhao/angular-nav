using Toybox.Activity;
using Toybox.Position;
using Toybox.Math;
using Toybox.Test;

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
        var all = [ v.mFg, v.mTrackC, v.mTargetC, v.mRhumbC, v.mArrowC, v.mTargetText ];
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
