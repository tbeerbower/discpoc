import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.Position;
import Toybox.WatchUi;

// The one screen: GPS indicator, labelled HOLE / THROW / LAST THROW fields,
// a two-line hint, and a marker beside the DOWN button for help.
class SpikeView extends WatchUi.View {

    // Angle of the DOWN button on the bezel, counter-clockwise from 3 o'clock.
    const DOWN_BUTTON_DEG = 208;

    function initialize() {
        View.initialize();
    }

    function onUpdate(dc as Dc) as Void {
        var spike = getSpike();
        var round = spike.round;
        var tracker = spike.tracker;
        var w = dc.getWidth();
        var h = dc.getHeight();
        var cx = w / 2;

        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();

        drawGps(dc, cx, h * 0.10);
        drawHelpMarker(dc, w, h);

        if (!spike.isRecording()) {
            dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
            text(dc, cx, h * 0.36, Graphics.FONT_LARGE, spike.resumed ? "Hole " + round.hole : "Disc Golf");
            if (!spike.resumed && !spike.status.equals("")) {
                dc.setColor(Graphics.COLOR_ORANGE, Graphics.COLOR_TRANSPARENT);
                text(dc, cx, h * 0.54, Graphics.FONT_TINY, spike.status);
            }
        } else {
            var marked = round.throwsThisHole();
            field(dc, w * 0.30, h, 0.20, "HOLE", round.hole.toString(), null, Graphics.COLOR_WHITE);
            field(dc, w * 0.70, h, 0.20, "THROW", marked == 0 ? null : marked.toString(), null, Graphics.COLOR_WHITE);
            if (tracker.isCapturing()) {
                var remaining = tracker.WINDOW - tracker.capturedCount();
                field(dc, cx, h, 0.45, "HOLD STILL", remaining.toString(), null, Graphics.COLOR_ORANGE);
            } else {
                var feet = spike.lastFeet;
                field(dc, cx, h, 0.45, "LAST THROW", feet == null ? null : feet.format("%d"), "ft", Graphics.COLOR_WHITE);
            }
        }

        var hints = spike.hintLines();
        var first = hints[0];
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        if (spike.isRecording() && !tracker.isCapturing() && !spike.status.equals("")) {
            first = spike.status;
            dc.setColor(Graphics.COLOR_ORANGE, Graphics.COLOR_TRANSPARENT);
        }
        text(dc, cx, h * 0.72, Graphics.FONT_TINY, first);
        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        text(dc, cx, h * 0.815, Graphics.FONT_TINY, hints[1]);
    }

    // A small label with a large value under it. A null value shows as "--".
    private function field(dc as Dc, x as Numeric, h as Number, yFrac as Float, label as String,
            value as String?, units as String?, color as Graphics.ColorType) as Void {
        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        text(dc, x, h * yFrac, Graphics.FONT_XTINY, label);
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        var y = h * (yFrac + 0.115);
        if (value == null) {
            // Number fonts are not guaranteed to have a dash glyph.
            text(dc, x, y, Graphics.FONT_LARGE, "--");
        } else if (units == null) {
            text(dc, x, y, Graphics.FONT_NUMBER_MEDIUM, value);
        } else {
            var gap = 4;
            var valueW = dc.getTextWidthInPixels(value, Graphics.FONT_NUMBER_MEDIUM);
            var unitsW = dc.getTextWidthInPixels(units, Graphics.FONT_TINY);
            var left = x.toNumber() - (valueW + gap + unitsW) / 2;
            dc.drawText(left, y.toNumber(), Graphics.FONT_NUMBER_MEDIUM, value,
                Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
            dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
            dc.drawText(left + valueW + gap, y.toNumber() + 5, Graphics.FONT_TINY, units,
                Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
        }
    }

    // Coloured dot plus "GPS": green is usable or better, yellow poor, red none.
    private function drawGps(dc as Dc, cx as Number, y as Float) as Void {
        var fix = getSpike().tracker.last;
        var quality = fix == null ? 0 : fix.quality;
        var color = Graphics.COLOR_RED;
        if (quality >= Position.QUALITY_USABLE) {
            color = Graphics.COLOR_GREEN;
        } else if (quality == Position.QUALITY_POOR) {
            color = Graphics.COLOR_YELLOW;
        }
        var label = "GPS";
        var labelW = dc.getTextWidthInPixels(label, Graphics.FONT_XTINY);
        var radius = 5;
        var left = cx - (labelW + 2 * radius + 5) / 2;
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.fillCircle(left + radius, y.toNumber(), radius);
        dc.drawText(left + 2 * radius + 5, y.toNumber(), Graphics.FONT_XTINY, label,
            Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    // A bar on the bezel beside the DOWN button with a "?" next to it.
    private function drawHelpMarker(dc as Dc, w as Number, h as Number) as Void {
        var cx = w / 2;
        var cy = h / 2;
        var r = w / 2;
        dc.setColor(Graphics.COLOR_BLUE, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(5);
        dc.drawArc(cx, cy, r - 3, Graphics.ARC_COUNTER_CLOCKWISE, DOWN_BUTTON_DEG - 9, DOWN_BUTTON_DEG + 9);
        dc.setPenWidth(1);
        var rad = Math.toRadians(DOWN_BUTTON_DEG);
        var x = cx + (r - 20) * Math.cos(rad);
        var y = cy - (r - 20) * Math.sin(rad);
        dc.drawText(x.toNumber(), y.toNumber(), Graphics.FONT_TINY, "?",
            Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

    private function text(dc as Dc, x as Numeric, y as Float, font as Graphics.FontDefinition, str as String) as Void {
        dc.drawText(x.toNumber(), y.toNumber(), font, str, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

}
