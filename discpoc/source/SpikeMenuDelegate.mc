import Toybox.Lang;
import Toybox.WatchUi;

// The Resume / Save / Discard menu shown while the round is paused, with the
// round's totals rotating above it. BACK resumes, as in the watch's own
// activities.
class StopMenuDelegate extends WatchUi.Menu2InputDelegate {

    private var _summary as RoundSummary;

    function initialize(summary as RoundSummary) {
        Menu2InputDelegate.initialize();
        _summary = summary;
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        _summary.stop();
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
        _summary.stop();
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
