import Toybox.Lang;
import Toybox.WatchUi;

// The main menu, opened with UP.
class SpikeMenuDelegate extends WatchUi.Menu2InputDelegate {

    function initialize() {
        Menu2InputDelegate.initialize();
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var id = item.getId();
        if (id == :undo) {
            WatchUi.popView(WatchUi.SLIDE_DOWN);
            getSpike().undo();
        } else if (id == :endHole) {
            WatchUi.popView(WatchUi.SLIDE_DOWN);
            getSpike().endHole();
        } else if (id == :gps) {
            getSpike().tracker.toggleMode();
            getSpike().logMode();
            WatchUi.popView(WatchUi.SLIDE_DOWN);
        } else if (id == :save) {
            WatchUi.switchToView(new WatchUi.Confirmation("Save round?"), new EndRoundDelegate(:save), WatchUi.SLIDE_IMMEDIATE);
        } else if (id == :pause) {
            WatchUi.switchToView(new WatchUi.Confirmation("Resume later?"), new EndRoundDelegate(:pause), WatchUi.SLIDE_IMMEDIATE);
        } else if (id == :discard) {
            WatchUi.switchToView(new WatchUi.Confirmation("Discard round?"), new EndRoundDelegate(:discard), WatchUi.SLIDE_IMMEDIATE);
        }
    }

}

// Confirms :save, :discard or :pause and then carries it out.
class EndRoundDelegate extends WatchUi.ConfirmationDelegate {

    private var _action as Symbol;

    function initialize(action as Symbol) {
        ConfirmationDelegate.initialize();
        _action = action;
    }

    function onResponse(response as WatchUi.Confirm) as Boolean {
        if (response == WatchUi.CONFIRM_YES) {
            if (_action == :pause) {
                getSpike().pauseRound();
            } else {
                getSpike().endRound(_action == :save);
            }
        }
        return true;
    }

}

// After every ninth hole: play on or end the round. BACK plays on.
class NinthHoleDelegate extends WatchUi.Menu2InputDelegate {

    function initialize() {
        Menu2InputDelegate.initialize();
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        WatchUi.popView(WatchUi.SLIDE_DOWN);
        if (item.getId() == :save) {
            getSpike().endRound(true);
        }
    }

}
