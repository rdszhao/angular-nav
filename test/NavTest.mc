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
