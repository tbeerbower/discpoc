import Toybox.Lang;
import Toybox.WatchUi;

// The main menu, opened with UP.
class SpikeMenuDelegate extends WatchUi.Menu2InputDelegate {

    function initialize() {
        Menu2InputDelegate.initialize();
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        var id = item.getId();
        if (id == :delete) {
            WatchUi.popView(WatchUi.SLIDE_DOWN);
            getSpike().deleteLastThrow();
        } else if (id == :reopen) {
            WatchUi.popView(WatchUi.SLIDE_DOWN);
            getSpike().reopenHole();
        } else if (id == :raw) {
            getSpike().toggleRawLogging();
        } else if (id == :save) {
            WatchUi.switchToView(new WatchUi.Confirmation("Save round?"), new EndRoundDelegate(:save), WatchUi.SLIDE_IMMEDIATE);
        } else if (id == :discard) {
            WatchUi.switchToView(new WatchUi.Confirmation("Discard round?"), new EndRoundDelegate(:discard), WatchUi.SLIDE_IMMEDIATE);
        } else {
            WatchUi.popView(WatchUi.SLIDE_DOWN);
            handleDebug(id);
        }
    }

    (:debug)
    private function handleDebug(id as Object?) as Void {
        if (id == :simulate) {
            getSpike().simulateThrow();
        }
    }

    (:release)
    private function handleDebug(id as Object?) as Void {
    }

}

// Confirms :save or :discard and then carries it out.
class EndRoundDelegate extends WatchUi.ConfirmationDelegate {

    private var _action as Symbol;

    function initialize(action as Symbol) {
        ConfirmationDelegate.initialize();
        _action = action;
    }

    function onResponse(response as WatchUi.Confirm) as Boolean {
        if (response == WatchUi.CONFIRM_YES) {
            getSpike().endRound(_action == :save);
        }
        return true;
    }

}
