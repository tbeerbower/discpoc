import Toybox.Lang;
import Toybox.System;
import Toybox.WatchUi;

// Buttons for every page. START marks and BACK/LAP marks the basket on the
// instruction and data pages; on the time page both return to the
// instruction page. DOWN, a swipe up or a tap goes to the next page, a swipe
// down to the previous one, and UP (short or long press) opens the menu.
// While a hole summary is shown, LAP reopens the hole (UNDO) and any other
// button or a touch closes it.
//
// A tap on the screen reaches the app as a select, the same as START, but
// without a key press before it. A select only marks when the START key was
// pressed just before, so touching the screen never marks.
var startPressedAt as Number = -100000;
const START_SELECT_MS = 500;

class SpikeDelegate extends WatchUi.BehaviorDelegate {

    private var _page as Page;

    function initialize(page as Page) {
        BehaviorDelegate.initialize();
        _page = page;
    }

    function onKey(evt as WatchUi.KeyEvent) as Boolean {
        // Handled as a key so that a swipe down does not open the menu. Other
        // keys go to the behaviour handlers below, which also close the
        // hole summary; doing it here too could act on one press twice.
        if (evt.getKey() == WatchUi.KEY_UP) {
            return onMenu();
        }
        return false;
    }

    function onSwipe(evt as WatchUi.SwipeEvent) as Boolean {
        return closedSummary();
    }

    // True when a hole summary was showing and is now closed: the press is
    // used up. Every handler checks this, because START, BACK/LAP and DOWN
    // reach their behaviour handlers without always passing through onKey.
    private function closedSummary() as Boolean {
        var spike = getSpike();
        if (spike.summaryHole == null) {
            return false;
        }
        spike.dismissSummary(true);
        return true;
    }

    function onSelect() as Boolean {
        if (closedSummary()) {
            return true;
        }
        if (System.getTimer() - startPressedAt > START_SELECT_MS) {
            // A tap: go to the next page, as DOWN does.
            showPage(((_page + 1) % PAGE_COUNT) as Page, WatchUi.SLIDE_UP);
            return true;
        }
        startPressedAt = -100000;
        if (_page == PAGE_TIME) {
            showPage(PAGE_INSTRUCTIONS, WatchUi.SLIDE_DOWN);
        } else {
            getSpike().onStartPressed();
        }
        return true;
    }

    function onBack() as Boolean {
        var spike = getSpike();
        if (spike.summaryHole != null) {
            spike.undoHoleEnd();
            return true;
        }
        if (_page == PAGE_TIME) {
            showPage(PAGE_INSTRUCTIONS, WatchUi.SLIDE_DOWN);
            return true;
        }
        return spike.onBackPressed();
    }

    function onNextPage() as Boolean {
        if (closedSummary()) {
            return true;
        }
        showPage(((_page + 1) % PAGE_COUNT) as Page, WatchUi.SLIDE_UP);
        return true;
    }

    function onPreviousPage() as Boolean {
        if (closedSummary()) {
            return true;
        }
        showPage(((_page + PAGE_COUNT - 1) % PAGE_COUNT) as Page, WatchUi.SLIDE_DOWN);
        return true;
    }

    function onMenu() as Boolean {
        var spike = getSpike();
        spike.prepareMenu();
        var menu = new WatchUi.Menu2({ :title => "Disc Golf" });
        if (spike.isRecording()) {
            menu.addItem(new WatchUi.MenuItem("Undo last mark", null, :undo, null));
            if (spike.round.throwsThisHole() > 0) {
                menu.addItem(new WatchUi.MenuItem("End hole here", "Last mark = basket", :endHole, null));
            }
            menu.addItem(new WatchUi.MenuItem("End and save", null, :save, null));
            menu.addItem(new WatchUi.MenuItem("Resume later", null, :pause, null));
            menu.addItem(new WatchUi.MenuItem("Discard round", null, :discard, null));
        } else if (spike.resumed) {
            menu.addItem(new WatchUi.MenuItem("Discard stored round", null, :discard, null));
        }
        menu.addItem(new WatchUi.MenuItem("GPS mode", spike.tracker.modeLabel, :gps, null));
        WatchUi.pushView(menu, new SpikeMenuDelegate(), WatchUi.SLIDE_UP);
        return true;
    }

    // Notes when START is pressed, so that onSelect can tell it from a tap.
    function onKeyPressed(evt as WatchUi.KeyEvent) as Boolean {
        if (evt.getKey() == WatchUi.KEY_ENTER) {
            startPressedAt = System.getTimer();
        }
        return false;
    }

    private function showPage(page as Page, transition as WatchUi.SlideType) as Void {
        WatchUi.switchToView(new SpikeView(page), new SpikeDelegate(page), transition);
    }

}
