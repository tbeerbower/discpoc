import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.Position;
import Toybox.System;
import Toybox.Timer;
import Toybox.WatchUi;

// The pages, in the order DOWN or a swipe up moves through them.
enum Page {
    PAGE_INSTRUCTIONS,
    PAGE_DATA,
    PAGE_TIME
}
const PAGE_COUNT = 3;

// One page of the app. Whatever the page, an ended hole shows its summary.
//
// Indicators sit beside the buttons that do something: a green bar at START
// and a yellow one at BACK/LAP, and a bar with three dots at UP for the menu,
// which is always there. On the instruction page the text names the buttons
// in the bars' colours, so the bars carry no words; elsewhere a short label
// sits against the bezel beside each bar.
class SpikeView extends WatchUi.View {

    // Button positions on the bezel, in degrees counter-clockwise from 3 o'clock.
    const START_BUTTON_DEG = 31;
    const LAP_BUTTON_DEG = 332;
    const UP_BUTTON_DEG = 178;
    // Half the angular length of a button indicator bar.
    const BAR_HALF_DEG = 10;
    const START_COLOR = Graphics.COLOR_GREEN;
    const LAP_COLOR = Graphics.COLOR_YELLOW;

    private var _page as Page;
    private var _timer as Timer.Timer?;
    private var _labelFont as Graphics.FontType?;

    function initialize(page as Page) {
        View.initialize();
        _page = page;
    }

    function onShow() as Void {
        if (_page == PAGE_TIME) {
            var timer = new Timer.Timer();
            timer.start(method(:onTick), 1000, true);
            _timer = timer;
        }
    }

    function onHide() as Void {
        var timer = _timer;
        if (timer != null) {
            timer.stop();
        }
        _timer = null;
    }

    function onTick() as Void {
        WatchUi.requestUpdate();
    }

    function onUpdate(dc as Dc) as Void {
        var spike = getSpike();
        var w = dc.getWidth();
        var h = dc.getHeight();

        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();

        if (spike.summaryHole != null) {
            drawSummary(dc, w, h, spike.summaryHole as Number);
            drawButton(dc, w, h, START_BUTTON_DEG, "", START_COLOR, false);
            drawButton(dc, w, h, LAP_BUTTON_DEG, "UNDO", LAP_COLOR, true);
        } else {
            if (_page == PAGE_INSTRUCTIONS) {
                drawInstructions(dc, w, h);
            } else if (_page == PAGE_DATA) {
                drawData(dc, w, h);
            } else {
                drawTime(dc, w, h);
            }
            drawPageArrow(dc, w, h);
            if (_page != PAGE_TIME) {
                var words = _page == PAGE_DATA;
                drawButton(dc, w, h, START_BUTTON_DEG, spike.startLabel(), START_COLOR, words);
                drawButton(dc, w, h, LAP_BUTTON_DEG, spike.lapLabel(), LAP_COLOR, words);
            }
        }
        drawMenuIndicator(dc, w, h);
    }

    // GPS, a heading (or a status message in orange), then what to do next.
    private function drawInstructions(dc as Dc, w as Number, h as Number) as Void {
        var spike = getSpike();
        var cx = w / 2;
        drawGps(dc, cx, h * 0.075);
        if (spike.status.equals("")) {
            dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
            centered(dc, cx, h * 0.29, Graphics.FONT_MEDIUM, spike.headline());
        } else {
            dc.setColor(Graphics.COLOR_ORANGE, Graphics.COLOR_TRANSPARENT);
            centered(dc, cx, h * 0.29, Graphics.FONT_SMALL, spike.status);
        }
        drawRichText(dc, spike.instructions(), cx, h * 0.36, w * 0.78, h * 0.44,
            [Graphics.FONT_SMALL, Graphics.FONT_TINY, Graphics.FONT_XTINY] as Array<Graphics.FontDefinition>);
    }

    // Centred, word-wrapped text in the largest listed font that fits the
    // box, with the button names START and LAP in their bars' colours.
    private function drawRichText(dc as Dc, str as String, cx as Number, top as Float, width as Float,
            height as Float, fonts as Array<Graphics.FontDefinition>) as Void {
        var words = splitWords(str);
        var font = fonts[fonts.size() - 1];
        var lines = [] as Array<Array<String>>;
        for (var i = 0; i < fonts.size(); i++) {
            font = fonts[i];
            lines = wrap(dc, words, font, width);
            if (lines.size() * Graphics.getFontHeight(font) <= height) {
                break;
            }
        }
        var lineH = Graphics.getFontHeight(font);
        var spaceW = dc.getTextWidthInPixels(" ", font);
        var y = top + (height - lines.size() * lineH) / 2 + lineH / 2;
        var justify = Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER;
        for (var i = 0; i < lines.size(); i++) {
            var line = lines[i];
            var lineW = (line.size() - 1) * spaceW;
            for (var j = 0; j < line.size(); j++) {
                lineW += dc.getTextWidthInPixels(line[j], font);
            }
            var x = cx - lineW / 2;
            for (var j = 0; j < line.size(); j++) {
                var word = line[j];
                var key = 0;
                var color = Graphics.COLOR_WHITE;
                if (word.find("START") == 0) {
                    key = 5;
                    color = START_COLOR;
                } else if (word.find("LAP") == 0) {
                    key = 3;
                    color = LAP_COLOR;
                }
                if (key > 0) {
                    // Colour the button name, not punctuation after it.
                    var name = word.substring(0, key) as String;
                    dc.setColor(color, Graphics.COLOR_TRANSPARENT);
                    dc.drawText(x, y.toNumber(), font, name, justify);
                    var rest = word.substring(key, word.length()) as String;
                    dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
                    dc.drawText(x + dc.getTextWidthInPixels(name, font), y.toNumber(), font, rest, justify);
                } else {
                    dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
                    dc.drawText(x, y.toNumber(), font, word, justify);
                }
                x += dc.getTextWidthInPixels(word, font) + spaceW;
            }
            y += lineH;
        }
    }

    // Greedy word wrap into lines no wider than width.
    private function wrap(dc as Dc, words as Array<String>, font as Graphics.FontDefinition,
            width as Float) as Array<Array<String>> {
        var spaceW = dc.getTextWidthInPixels(" ", font);
        var lines = [] as Array<Array<String>>;
        var line = [] as Array<String>;
        var lineW = 0;
        for (var i = 0; i < words.size(); i++) {
            var wordW = dc.getTextWidthInPixels(words[i], font);
            if (line.size() > 0 && lineW + spaceW + wordW > width) {
                lines.add(line);
                line = [] as Array<String>;
                lineW = 0;
            }
            lineW += (line.size() > 0 ? spaceW : 0) + wordW;
            line.add(words[i]);
        }
        if (line.size() > 0) {
            lines.add(line);
        }
        return lines;
    }

    // HOLE and THROWS large in a ruled box, LAST THROW smaller below.
    private function drawData(dc as Dc, w as Number, h as Number) as Void {
        var spike = getSpike();
        var round = spike.round;
        var cx = w / 2;
        drawGps(dc, cx, h * 0.075);
        if (!spike.status.equals("")) {
            dc.setColor(Graphics.COLOR_ORANGE, Graphics.COLOR_TRANSPARENT);
            centered(dc, cx, h * 0.2, Graphics.FONT_TINY, spike.status);
        }
        // Centred left of the screen centre to stay clear of the button
        // labels on the right.
        var dx = (w * 0.44).toNumber();
        var top = h * 0.31;
        var bottom = h * 0.61;
        rule(dc, dx, top, w * 0.32);
        rule(dc, dx, bottom, w * 0.32);
        dc.drawLine(dx, top.toNumber(), dx, bottom.toNumber());
        var throws = round.marksThisHole() == 0 ? null : round.throwsThisHole().toString();
        field(dc, dx - w * 0.16, h * 0.355, h * 0.49, "HOLE", round.hole.toString(), null,
            Graphics.FONT_NUMBER_HOT, Graphics.COLOR_WHITE, w * 0.32 - 12);
        field(dc, dx + w * 0.16, h * 0.355, h * 0.49, "THROWS", throws, null,
            Graphics.FONT_NUMBER_HOT, Graphics.COLOR_WHITE, w * 0.32 - 12);
        var feet = round.lastThrowFeet();
        field(dc, dx, h * 0.655, h * 0.745, "LAST THROW", feet == null ? null : feet.format("%d"), "ft",
            Graphics.FONT_NUMBER_MILD, Graphics.COLOR_WHITE, w * 0.5);
    }

    private function drawTime(dc as Dc, w as Number, h as Number) as Void {
        var cx = w / 2;
        var now = System.getClockTime();
        var hour = now.hour;
        var suffix = null;
        if (!System.getDeviceSettings().is24Hour) {
            suffix = hour < 12 ? "AM" : "PM";
            hour = hour % 12;
            if (hour == 0) {
                hour = 12;
            }
        }
        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        centered(dc, cx, h * 0.28, Graphics.FONT_XTINY, "TIME");
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        centered(dc, cx, h * 0.48, Graphics.FONT_NUMBER_HOT, hour + ":" + now.min.format("%02d"));
        if (suffix != null) {
            dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
            centered(dc, cx, h * 0.68, Graphics.FONT_SMALL, suffix);
        }
    }

    // Throws on the hole, its tee-to-basket length and the round total.
    private function drawSummary(dc as Dc, w as Number, h as Number, hole as Number) as Void {
        var round = getSpike().round;
        var cx = w / 2;
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        centered(dc, cx, h * 0.15, Graphics.FONT_MEDIUM, "Hole " + hole);
        field(dc, cx, h * 0.27, h * 0.39, "THROWS", round.throwsOnHole(hole).toString(), null,
            Graphics.FONT_NUMBER_HOT, Graphics.COLOR_WHITE, w * 0.5);
        // The box sits left of centre to stay clear of the UNDO label, and
        // each value shrinks if needed to leave a gap at the divider.
        var dx = (w * 0.45).toNumber();
        var cell = w * 0.35;
        var top = h * 0.52;
        var bottom = h * 0.78;
        rule(dc, dx, top, cell);
        rule(dc, dx, bottom, cell);
        dc.drawLine(dx, top.toNumber(), dx, bottom.toNumber());
        var length = round.holeLengthFeet(hole);
        field(dc, dx - cell / 2, h * 0.58, h * 0.68, "LENGTH", length == null ? null : length.format("%d"), "ft",
            Graphics.FONT_NUMBER_MILD, Graphics.COLOR_WHITE, cell - 12);
        field(dc, dx + cell / 2, h * 0.58, h * 0.68, "TOTAL", round.totalThrows.toString(), null,
            Graphics.FONT_NUMBER_MILD, Graphics.COLOR_WHITE, cell - 12);
        // "START to continue", with START in the START bar's colour.
        var font = Graphics.FONT_XTINY;
        var word = "START";
        var rest = " to continue";
        var wordW = dc.getTextWidthInPixels(word, font);
        var left = cx - (wordW + dc.getTextWidthInPixels(rest, font)) / 2;
        var y = (h * 0.86).toNumber();
        var just = Graphics.TEXT_JUSTIFY_LEFT | Graphics.TEXT_JUSTIFY_VCENTER;
        dc.setColor(START_COLOR, Graphics.COLOR_TRANSPARENT);
        dc.drawText(left, y, font, word, just);
        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(left + wordW, y, font, rest, just);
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
