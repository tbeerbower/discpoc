import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.Position;
import Toybox.System;
import Toybox.WatchUi;

// The pages, in the order DOWN or a swipe up moves through them.
enum Page {
    PAGE_DATA,
    PAGE_LIST
}
const PAGE_COUNT = 2;

// One page of the app: the hole and throw count, or the list of throws on
// the hole.
//
// Indicators sit beside the buttons that do something: a green bar at START
// and a yellow one at BACK/LAP, each with a short label against the bezel,
// and a bar with three dots at UP for the menu, which is always there.
class SpikeView extends WatchUi.View {

    // Button positions on the bezel, in degrees counter-clockwise from 3 o'clock.
    const START_BUTTON_DEG = 31;
    const LAP_BUTTON_DEG = 332;
    const UP_BUTTON_DEG = 178;
    // Half the angular length of a button indicator bar.
    const BAR_HALF_DEG = 10;
    const START_COLOR = Graphics.COLOR_GREEN;
    const LAP_COLOR = Graphics.COLOR_YELLOW;
    // Rows that fit on the list page.
    const LIST_ROWS = 6;

    private var _page as Page;
    private var _labelFont as Graphics.FontType?;

    function initialize(page as Page) {
        View.initialize();
        _page = page;
    }

    function onUpdate(dc as Dc) as Void {
        var spike = getSpike();
        var w = dc.getWidth();
        var h = dc.getHeight();

        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();

        drawGps(dc, w / 2, h * 0.075);
        if (_page == PAGE_DATA) {
            drawData(dc, w, h);
        } else {
            drawList(dc, w, h);
        }
        drawPageArrow(dc, w, h);
        drawButton(dc, w, h, START_BUTTON_DEG, spike.startLabel(), START_COLOR, true);
        drawButton(dc, w, h, LAP_BUTTON_DEG, spike.lapLabel(), LAP_COLOR, true);
        drawMenuIndicator(dc, w, h);
    }

    // HOLE and THROWS large in a ruled box, the round total below, and any
    // status message above in orange.
    private function drawData(dc as Dc, w as Number, h as Number) as Void {
        var spike = getSpike();
        var round = spike.round;
        var cx = w / 2;
        if (!spike.status.equals("")) {
            dc.setColor(Graphics.COLOR_ORANGE, Graphics.COLOR_TRANSPARENT);
            centered(dc, cx, h * 0.2, Graphics.FONT_TINY, spike.status);
        }
        // Centred left of the screen centre to stay clear of the button
        // labels on the right.
        var dx = (w * 0.44).toNumber();
        var top = h * 0.32;
        var bottom = h * 0.66;
        rule(dc, dx, top, w * 0.32);
        rule(dc, dx, bottom, w * 0.32);
        dc.drawLine(dx, top.toNumber(), dx, bottom.toNumber());
        var recording = spike.isRecording();
        field(dc, dx - w * 0.16, h * 0.375, h * 0.52, "HOLE", recording ? round.hole.toString() : null, null,
            Graphics.FONT_NUMBER_HOT, Graphics.COLOR_WHITE, w * 0.32 - 12);
        field(dc, dx + w * 0.16, h * 0.375, h * 0.52, "THROWS", recording ? round.throwsThisHole().toString() : null, null,
            Graphics.FONT_NUMBER_HOT, Graphics.COLOR_WHITE, w * 0.32 - 12);
        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        if (recording) {
            centered(dc, dx, h * 0.73, Graphics.FONT_XTINY, "Total " + round.totalThrows());
        } else {
            centered(dc, dx, h * 0.73, Graphics.FONT_XTINY, "START to begin");
        }
    }

    // The throws on the current hole, or on the hole just ended until the
    // next throw: number, type, distance and peak rotation. The last
    // LIST_ROWS are shown.
    private function drawList(dc as Dc, w as Number, h as Number) as Void {
        var round = getSpike().round;
        var hole = round.hole;
        if (round.throwsThisHole() == 0 && hole > 1) {
            hole -= 1;
        }
        var list = round.throwsOn(hole);
        var cx = (w * 0.46).toNumber();
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        centered(dc, w / 2, h * 0.18, Graphics.FONT_SMALL, "Hole " + hole);
        if (list.size() == 0) {
            dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
            centered(dc, cx, h * 0.5, Graphics.FONT_TINY, "No throws yet");
            return;
        }
        var first = list.size() > LIST_ROWS ? list.size() - LIST_ROWS : 0;
        var rowH = h * 0.09;
        for (var k = first; k < list.size(); k++) {
            var i = list[k];
            var t = round.throws[i];
            var feet = round.throwFeet(i);
            var dps = t[7] as Number;
            var row = (k + 1) + "  " + (round.isPutt(i) ? "Putt" : Round.typeName(t[5] as Number))
                + "  " + (feet == null ? "--" : feet.format("%d") + " ft")
                + "  " + (dps > 0 ? dps + "°/s" : "--");
            dc.setColor(t[5] == Round.TYPE_UNCONFIRMED ? Graphics.COLOR_LT_GRAY : Graphics.COLOR_WHITE,
                Graphics.COLOR_TRANSPARENT);
            centered(dc, cx, h * 0.3 + (k - first) * rowH, Graphics.FONT_XTINY, row);
        }
    }

    // A horizontal dark rule centred on cx.
    private function rule(dc as Dc, cx as Number, y as Float, halfWidth as Float) as Void {
        dc.setColor(Graphics.COLOR_DK_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawLine(cx - halfWidth.toNumber(), y.toNumber(), cx + halfWidth.toNumber(), y.toNumber());
    }

    // A small label with a value under it. A null value shows as "--".
    private function field(dc as Dc, x as Numeric, labelY as Float, valueY as Float, label as String,
            value as String?, units as String?, font as Graphics.FontDefinition, color as Graphics.ColorType,
            maxW as Numeric) as Void {
        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        centered(dc, x, labelY, Graphics.FONT_XTINY, label);
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        if (value == null) {
            // Number fonts are not guaranteed to have a dash glyph.
            centered(dc, x, valueY, Graphics.FONT_LARGE, "--");
            return;
        }
        var gap = 4;
        var unitsW = units == null ? 0 : gap + dc.getTextWidthInPixels(units, Graphics.FONT_XTINY);
        // Step down to smaller fonts until the value fits in maxW.
        var fonts = [font, Graphics.FONT_LARGE, Graphics.FONT_MEDIUM, Graphics.FONT_SMALL] as Array<Graphics.FontDefinition>;
        var valueW = 0;
        for (var i = 0; i < fonts.size(); i++) {
            font = fonts[i];
            valueW = dc.getTextWidthInPixels(value, font);
            if (valueW + unitsW <= maxW) {
                break;
            }
        }
        if (units == null) {
            centered(dc, x, valueY, font, value);
        } else {
            var left = x.toNumber() - (valueW + unitsW) / 2;
            dc.drawText(left, valueY.toNumber(), font, value,
                Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER);
            dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
            dc.drawText(left + valueW + gap, valueY.toNumber() + 5, Graphics.FONT_XTINY, units,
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

    // Small down-pointing triangle at the bottom: more pages below.
    private function drawPageArrow(dc as Dc, w as Number, h as Number) as Void {
        var cx = w / 2;
        var y = (h * 0.92).toNumber();
        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.fillPolygon([[cx - 7, y - 4], [cx + 7, y - 4], [cx, y + 4]] as Array<Graphics.Point2D>);
    }

    // A bar on the bezel beside the UP button with three dots, as on the
    // watch's own activity screens: press UP for the menu.
    private function drawMenuIndicator(dc as Dc, w as Number, h as Number) as Void {
        var cx = w / 2;
        var cy = h / 2;
        var r = w / 2;
        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(4);
        dc.drawArc(cx, cy, r - 6, Graphics.ARC_COUNTER_CLOCKWISE, UP_BUTTON_DEG - BAR_HALF_DEG, UP_BUTTON_DEG + BAR_HALF_DEG);
        dc.setPenWidth(1);
        for (var i = -1; i <= 1; i++) {
            var rad = Math.toRadians(UP_BUTTON_DEG + i * 4);
            dc.fillCircle((cx + (r - 17) * Math.cos(rad)).toNumber(), (cy - (r - 17) * Math.sin(rad)).toNumber(), 2);
        }
    }

    // A coloured bar on the bezel beside a right-hand button. With
    // withLabel, the label is drawn beside it in a small font, one word per
    // line, each line ending just inside the bezel's curve. Nothing is drawn
    // for a null label.
    private function drawButton(dc as Dc, w as Number, h as Number, deg as Number, label as String?,
            color as Graphics.ColorType, withLabel as Boolean) as Void {
        if (label == null) {
            return;
        }
        var cx = w / 2;
        var cy = h / 2;
        var r = w / 2;
        dc.setColor(color, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(4);
        dc.drawArc(cx, cy, r - 6, Graphics.ARC_COUNTER_CLOCKWISE, deg - BAR_HALF_DEG, deg + BAR_HALF_DEG);
        dc.setPenWidth(1);
        if (!withLabel) {
            return;
        }
        var font = labelFont();
        var lines = splitWords(label);
        var lineH = dc.getTextDimensions("X", font)[1];
        var edge = r - 13;
        var midY = cy - edge * Math.sin(Math.toRadians(deg));
        for (var i = 0; i < lines.size(); i++) {
            var y = midY + (i - (lines.size() - 1) / 2.0) * lineH;
            var dy = y - cy;
            var x = cx + Math.sqrt(edge * edge - dy * dy);
            dc.drawText(x.toNumber(), y.toNumber(), font, lines[i],
                Graphics.TEXT_JUSTIFY_RIGHT | Graphics.TEXT_JUSTIFY_VCENTER);
        }
    }

    // A condensed font smaller than the smallest built-in one, where the
    // watch has scalable fonts; otherwise the smallest built-in font.
    private function labelFont() as Graphics.FontType {
        var font = _labelFont;
        if (font == null) {
            font = Graphics.FONT_XTINY;
            if (Graphics has :getVectorFont) {
                var vector = Graphics.getVectorFont({ :face => ["RobotoCondensedBold"], :size => 12 });
                if (vector != null) {
                    font = vector;
                }
            }
            _labelFont = font;
        }
        return font;
    }

    // Splits on single spaces.
    private function splitWords(str as String) as Array<String> {
        var words = [] as Array<String>;
        var rest = str;
        var i = rest.find(" ");
        while (i != null) {
            if (i > 0) {
                words.add(rest.substring(0, i) as String);
            }
            rest = rest.substring(i + 1, rest.length()) as String;
            i = rest.find(" ");
        }
        if (rest.length() > 0) {
            words.add(rest);
        }
        return words;
    }

    private function centered(dc as Dc, x as Numeric, y as Float, font as Graphics.FontDefinition, str as String) as Void {
        dc.drawText(x.toNumber(), y.toNumber(), font, str, Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
    }

}
