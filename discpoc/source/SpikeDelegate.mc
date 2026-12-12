import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

// Buttons. START begins the round, and during it pauses the round and opens
// the Resume / Save / Discard menu. BACK/LAP ends the hole at the basket (and
// exits before the round). DOWN undoes the last throw or basket. UP does
// nothing, except in simulator builds, where it opens a menu to fake a
// throw, fist bump or hip slap. Swipes and taps do nothing.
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
        logKey(key);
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

    // Swipes: nothing. Some watches send UP only as a previous-page or menu
    // behaviour, so in simulator builds those open the Simulate menu too.
    function onNextPage() as Boolean {
        return true;
    }

    function onPreviousPage() as Boolean {
        onUp();
        return true;
    }

    function onMenu() as Boolean {
        onUp();
        return true;
    }

    (:debug)
    private function logKey(key as Number) as Void {
        System.println("KEY," + key);
    }

    (:release)
    private function logKey(key as Number) as Void {
    }

    (:debug)
    private function onUp() as Void {
        var spike = getSpike();
        System.println("UP,recording=" + spike.isRecording() + ",paused=" + spike.paused);
        if (spike.isRecording() && !spike.paused) {
            var menu = new WatchUi.Menu2({ :title => "Simulate" });
            menu.addItem(new WatchUi.MenuItem("Throw", null, :throw, null));
            menu.addItem(new WatchUi.MenuItem("Fist bump x3", "Missed throw", :mark, null));
            menu.addItem(new WatchUi.MenuItem("Hip slap x3", "Basket", :basket, null));
            WatchUi.pushView(menu, new SimulateMenuDelegate(), WatchUi.SLIDE_UP);
        }
    }

    (:release)
    private function onUp() as Void {
        System.println("UP,release build: no Simulate menu");
    }

}

// The menu START opens during a round, as in the watch's own activities.
// Above the items, the round's totals take turns, as on the watch's own
// activity stop screen.
function showStopMenu() as Void {
    var summary = new RoundSummary();
    var menu = new WatchUi.Menu2({ :title => summary });
    menu.addItem(new WatchUi.MenuItem("Resume", null, :resume, null));
    menu.addItem(new WatchUi.MenuItem("Save", null, :save, null));
    menu.addItem(new WatchUi.MenuItem("Discard", null, :discard, null));
    summary.start();
    WatchUi.pushView(menu, new StopMenuDelegate(summary), WatchUi.SLIDE_UP);
}

// Simulator builds only: the UP menu that fakes wrist motion.
(:debug)
class SimulateMenuDelegate extends WatchUi.Menu2InputDelegate {

    function initialize() {
        Menu2InputDelegate.initialize();
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        WatchUi.popView(WatchUi.SLIDE_DOWN);
        getSpike().simulate(item.getId() as Symbol);
    }

}
