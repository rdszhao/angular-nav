using Toybox.Application;
using Toybox.WatchUi;

class AngularNavApp extends Application.AppBase {

    var mView = null;

    function initialize() {
        AppBase.initialize();
    }

    function getInitialView() {
        mView = new AngularNavView();
        return [ mView ];
    }

    // Called when settings are changed from the phone.
    function onSettingsChanged() {
        if (mView != null) {
            mView.loadSettings();
        }
        WatchUi.requestUpdate();
    }
}
