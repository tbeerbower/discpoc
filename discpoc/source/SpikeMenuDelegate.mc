import Toybox.Lang;
import Toybox.WatchUi;

// The Resume / Save / Discard menu shown while the round is paused. BACK
// resumes, as in the watch's own activities.
class StopMenuDelegate extends WatchUi.Menu2InputDelegate {

    function initialize() {
        Menu2InputDelegate.initialize();
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var id = item.getId();
        if (id == :save) {
            WatchUi.popView(WatchUi.SLIDE_DOWN);
            getSpike().endRound(true);
        } else if (id == :discard) {
            WatchUi.switchToView(new WatchUi.Confirmation("Discard round?"), new DiscardDelegate(),
                WatchUi.SLIDE_IMMEDIATE);
        } else {
            WatchUi.popView(WatchUi.SLIDE_DOWN);
            getSpike().resume();
        }
    }

    function onBack() as Void {
        WatchUi.popView(WatchUi.SLIDE_DOWN);
        getSpike().resume();
    }

}

// Discards the round on Yes. On No the round stays paused and the menu
// comes back.
class DiscardDelegate extends WatchUi.ConfirmationDelegate {

    function initialize() {
        ConfirmationDelegate.initialize();
    }

    function onResponse(response as WatchUi.Confirm) as Boolean {
        if (response == WatchUi.CONFIRM_YES) {
            getSpike().endRound(false);
        } else {
            showStopMenu();
        }
        return true;
    }

}
