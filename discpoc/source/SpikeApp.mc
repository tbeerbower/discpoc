import Toybox.Application;
import Toybox.Lang;
import Toybox.WatchUi;

class SpikeApp extends Application.AppBase {

    var spike as Spike?;

    function initialize() {
        AppBase.initialize();
    }

    function onStart(state as Dictionary?) as Void {
        var s = new Spike();
        s.tracker.enable();
        spike = s;
    }

    function onStop(state as Dictionary?) as Void {
        var s = spike;
        if (s != null) {
            s.shutdown();
        }
    }

    function getInitialView() as [Views] or [Views, InputDelegates] {
        return [ new SpikeView(PAGE_DATA), new SpikeDelegate(PAGE_DATA) ];
    }

}

function getApp() as SpikeApp {
    return Application.getApp() as SpikeApp;
}

function getSpike() as Spike {
    return getApp().spike as Spike;
}
