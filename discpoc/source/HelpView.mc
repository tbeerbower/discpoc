import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

// Full-screen help for the current situation. The text is fixed when the
// view opens; any button closes it.
class HelpView extends WatchUi.View {

    private var _text as String;

    function initialize(text as String) {
        View.initialize();
        _text = text;
    }

    function onUpdate(dc as Dc) as Void {
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();
        // A rectangle that fits inside the round screen. TextArea wraps the
        // text and uses the largest listed font that fits.
        var area = new WatchUi.TextArea({
            :text => _text,
            :color => Graphics.COLOR_WHITE,
            :font => [Graphics.FONT_SMALL, Graphics.FONT_TINY, Graphics.FONT_XTINY],
            :locX => WatchUi.LAYOUT_HALIGN_CENTER,
            :locY => WatchUi.LAYOUT_VALIGN_CENTER,
            :width => dc.getWidth() * 0.74,
            :height => dc.getHeight() * 0.64,
            :justification => Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER
        });
        area.draw(dc);
    }

}

class HelpDelegate extends WatchUi.BehaviorDelegate {

    function initialize() {
        BehaviorDelegate.initialize();
    }

    function onBack() as Boolean {
        return close();
    }

    function onSelect() as Boolean {
        return close();
    }

    function onNextPage() as Boolean {
        return close();
    }

    function onPreviousPage() as Boolean {
        return close();
    }

    private function close() as Boolean {
        WatchUi.popView(WatchUi.SLIDE_DOWN);
        return true;
    }

}
