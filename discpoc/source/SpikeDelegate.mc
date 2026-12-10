import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

// Buttons for both pages. START begins the round, then adds a throw the
// watch missed; BACK/LAP ends the hole at the basket (and exits before the
// round). DOWN, a swipe or a tap changes page, and UP (short or long press)
// opens the menu.
//
// A tap on the screen reaches the app as a select, the same as START, but
// without a key press before it. A select only counts as START when the
// START key was pressed just before, so touching the screen never adds a
// throw.
var startPressedAt as Number = -100000;
const START_SELECT_MS = 500;

class SpikeDelegate extends WatchUi.BehaviorDelegate {

    private var _page as Page;

    function initialize(page as Page) {
        BehaviorDelegate.initialize();
        _page = page;
    }

    function onKey(evt as WatchUi.KeyEvent) as Boolean {
        // Handled as a key so that a swipe down does not open the menu.
        if (evt.getKey() == WatchUi.KEY_UP) {
            return onMenu();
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
            // A tap: change page, as DOWN does.
            return onNextPage();
        }
        startPressedAt = -100000;
        getSpike().onStartPressed();
        return true;
    }

    function onBack() as Boolean {
        return getSpike().onBackPressed();
    }

    function onNextPage() as Boolean {
        showPage(((_page + 1) % PAGE_COUNT) as Page, WatchUi.SLIDE_UP);
        return true;
    }

    function onPreviousPage() as Boolean {
        showPage(((_page + PAGE_COUNT - 1) % PAGE_COUNT) as Page, WatchUi.SLIDE_DOWN);
        return true;
    }

    function onMenu() as Boolean {
        var spike = getSpike();
        var menu = new WatchUi.Menu2({ :title => "Disc Golf" });
        if (spike.isRecording()) {
            if (spike.round.throwsThisHole() > 0) {
                menu.addItem(new WatchUi.MenuItem("Delete last throw", null, :delete, null));
            }
            if (spike.canReopen()) {
                menu.addItem(new WatchUi.MenuItem("Reopen hole " + (spike.round.hole - 1), null, :reopen, null));
            }
            menu.addItem(new WatchUi.MenuItem("End and save", null, :save, null));
            menu.addItem(new WatchUi.MenuItem("Discard round", null, :discard, null));
            addDebugItems(menu);
        } else {
            menu.addItem(new WatchUi.ToggleMenuItem("Raw sensor log", "Into the activity file", :raw,
                spike.rawLogging, null));
        }
        WatchUi.pushView(menu, new SpikeMenuDelegate(), WatchUi.SLIDE_UP);
        return true;
    }

    (:debug)
    private function addDebugItems(menu as WatchUi.Menu2) as Void {
        menu.addItem(new WatchUi.MenuItem("Simulate throw", "Debug build only", :simulate, null));
    }

    (:release)
    private function addDebugItems(menu as WatchUi.Menu2) as Void {
    }

    private function showPage(page as Page, transition as WatchUi.SlideType) as Void {
        WatchUi.switchToView(new SpikeView(page), new SpikeDelegate(page), transition);
    }

}
