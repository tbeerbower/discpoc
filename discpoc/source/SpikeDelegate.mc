import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

// Buttons. START begins the round, and during it pauses the round and opens
// the Resume / Save / Discard menu. BACK/LAP ends the hole at the basket (and
// exits before the round). DOWN undoes the last throw or basket. UP does
// nothing, except fake a throw in simulator builds. Swipes and taps do
// nothing.
//
// A tap on the screen reaches the app as a select, the same as START, but
// without a key press before it. A select only counts as START when the
// START key was pressed just before, so touching the screen does nothing.
var startPressedAt as Number = -100000;
const START_SELECT_MS = 500;

class SpikeDelegate extends WatchUi.BehaviorDelegate {

    function initialize() {
        BehaviorDelegate.initialize();
    }

    function onKey(evt as WatchUi.KeyEvent) as Boolean {
        var key = evt.getKey();
        if (key == WatchUi.KEY_DOWN) {
            getSpike().undo();
            return true;
        }
        if (key == WatchUi.KEY_UP) {
            onUp();
            return true;
        }
        return false;
    }

    // Notes when START is pressed, so that onSelect can tell it from a tap.
    function onKeyPressed(evt as WatchUi.KeyEvent) as Boolean {
        if (evt.getKey() == WatchUi.KEY_ENTER) {
            startPressedAt = System.getTimer();
        }
        return false;
    }

    function onSelect() as Boolean {
        if (System.getTimer() - startPressedAt > START_SELECT_MS) {
            // A tap.
            return true;
        }
        startPressedAt = -100000;
        if (getSpike().onStartPressed()) {
            showStopMenu();
        }
        return true;
    }

    function onBack() as Boolean {
        return getSpike().onBackPressed();
    }

    // Swipes and the menu gesture: nothing.
    function onNextPage() as Boolean {
        return true;
    }

    function onPreviousPage() as Boolean {
        return true;
    }

    function onMenu() as Boolean {
        return true;
    }

    (:debug)
    private function onUp() as Void {
        var spike = getSpike();
        if (spike.isRecording() && !spike.paused) {
            spike.simulateThrow();
        }
    }

    (:release)
    private function onUp() as Void {
    }

}

// The menu START opens during a round, as in the watch's own activities.
function showStopMenu() as Void {
    var menu = new WatchUi.Menu2({ :title => "Paused" });
    menu.addItem(new WatchUi.MenuItem("Resume", null, :resume, null));
    menu.addItem(new WatchUi.MenuItem("Save", null, :save, null));
    menu.addItem(new WatchUi.MenuItem("Discard", null, :discard, null));
    WatchUi.pushView(menu, new StopMenuDelegate(), WatchUi.SLIDE_UP);
}
