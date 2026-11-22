import Toybox.Graphics;
import Toybox.Lang;
import Toybox.WatchUi;

// The question after a detected throw: START confirms it and LAP discards
// it, and a countdown shows when it will be confirmed on its own. The type
// guessed for it is recorded but not shown, so the only question is whether
// it was a throw.
class ConfirmView extends WatchUi.View {
    // Button positions on the bezel, as in SpikeView.
    const START_BUTTON_DEG = 31;
    const LAP_BUTTON_DEG = 332;

    private var _number as Number;

    function initialize(number as Number) {
        View.initialize();
        _number = number;
    }

    function onUpdate(dc as Dc) as Void {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var cx = w / 2;
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();
        centered(dc, cx, h * 0.28, Graphics.FONT_MEDIUM, "Throw " + _number);
        centered(dc, cx, h * 0.39, Graphics.FONT_SMALL, "detected");
        dc.setColor(Graphics.COLOR_GREEN, Graphics.COLOR_TRANSPARENT);
        centered(dc, cx, h * 0.54, Graphics.FONT_XTINY, "START to confirm");
        bar(dc, w, h, START_BUTTON_DEG);
        dc.setColor(Graphics.COLOR_YELLOW, Graphics.COLOR_TRANSPARENT);
        centered(dc, cx, h * 0.65, Graphics.FONT_XTINY, "LAP to discard");
        bar(dc, w, h, LAP_BUTTON_DEG);
        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        centered(dc, cx, h * 0.8, Graphics.FONT_SMALL, getSpike().confirmLeft.toString());
    }

    private function bar(dc as Dc, w as Number, h as Number, deg as Number) as Void {
        dc.setPenWidth(6);
        dc.drawArc(w / 2, h / 2, w / 2 - 6, Graphics.ARC_COUNTER_CLOCKWISE, deg - 10, deg + 10);
        dc.setPenWidth(1);
    }

    private function centered(dc as Dc, x as Number, y as Float, font as Graphics.FontDefinition, text as String) as Void {
        dc.drawText(x, y.toNumber(), font, text, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }
}

// START (or a tap) is yes, BACK/LAP is no. Other buttons do nothing here.
class ConfirmDelegate extends WatchUi.BehaviorDelegate {

    function initialize() {
        BehaviorDelegate.initialize();
    }

    function onSelect() as Boolean {
        getSpike().answer(true);
        return true;
    }

    function onBack() as Boolean {
        getSpike().answer(false);
        return true;
    }

    function onMenu() as Boolean {
        return true;
    }

    function onNextPage() as Boolean {
        return true;
    }

    function onPreviousPage() as Boolean {
        return true;
    }
}
