import Toybox.Graphics;
import Toybox.Lang;
import Toybox.Math;
import Toybox.Position;
import Toybox.WatchUi;

// The one screen. During the round: HOLE and THROW (throws on this hole),
// one above the other, as large as the round screen allows. The size is
// chosen for two digits, so it doesn't change going from hole 9 to 10.
// Before the round: the GPS dot, a START hint and the last round's result.
class SpikeView extends WatchUi.View {

    // START button position on the bezel, degrees counter-clockwise from 3 o'clock.
    const START_BUTTON_DEG = 31;
    const BAR_HALF_DEG = 10;
    // Widest two-digit values, to size the numbers.
    const SIZING_TEXT = ["88", "00", "44"] as Array<String>;

    private var _font as Graphics.FontType?;
    private var _digitH as Number = 0;
    private var _sizedFor as Number = 0;

    function initialize() {
        View.initialize();
    }

    function onUpdate(dc as Dc) as Void {
        var spike = getSpike();
        var w = dc.getWidth();
        var h = dc.getHeight();
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_BLACK);
        dc.clear();
        if (spike.isRecording()) {
            drawRound(dc, w, h);
        } else {
            drawIdle(dc, w, h);
        }
    }

    private function drawRound(dc as Dc, w as Number, h as Number) as Void {
        var round = getSpike().round;
        var font = numberFont(dc);
        var cx = w / 2;
        var cy = h / 2;
        var pad = (h * 0.04).toNumber();
        var labelFont = Graphics.FONT_XTINY;
        var labelH = Graphics.getFontHeight(labelFont);
        var topValueY = cy - pad / 2 - _digitH;
        var bottomValueY = cy + pad / 2;

        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, topValueY - labelH / 2, labelFont, "HOLE",
            Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        dc.drawText(cx, bottomValueY + _digitH + labelH / 2, labelFont, "THROW",
            Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        dc.setColor(Graphics.COLOR_DK_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawLine(cx - w / 4, cy, cx + w / 4, cy);

        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        drawNumber(dc, cx, topValueY, font, round.hole);
        drawNumber(dc, cx, bottomValueY, font, round.throwsThisHole());
    }

    // A number with the top of its digits at y. drawText's y is the top of
    // the line, and the digits sit on the baseline, ascent below it.
    private function drawNumber(dc as Dc, cx as Number, y as Number, font as Graphics.FontType, value as Number) as Void {
        var ascent = Graphics.getFontAscent(font);
        dc.drawText(cx, y - (ascent - _digitH), font, value.toString(), Graphics.TEXT_JUSTIFY_CENTER);
    }

    private function drawIdle(dc as Dc, w as Number, h as Number) as Void {
        var spike = getSpike();
        var cx = w / 2;
        drawGps(dc, cx, h * 0.2);
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(cx, h / 2, Graphics.FONT_MEDIUM, "START to begin",
            Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        if (!spike.status.equals("")) {
            dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
            dc.drawText(cx, h * 0.68, Graphics.FONT_TINY, spike.status,
                Graphics.TEXT_JUSTIFY_CENTER | Graphics.TEXT_JUSTIFY_VCENTER);
        }
        // Green bar beside START.
        var r = w / 2;
        dc.setColor(Graphics.COLOR_GREEN, Graphics.COLOR_TRANSPARENT);
        dc.setPenWidth(4);
        dc.drawArc(cx, h / 2, r - 6, Graphics.ARC_COUNTER_CLOCKWISE,
            START_BUTTON_DEG - BAR_HALF_DEG, START_BUTTON_DEG + BAR_HALF_DEG);
        dc.setPenWidth(1);
    }

    // The largest font in which two two-digit numbers, stacked with their
    // labels, fit inside the round screen. Worked out once per screen size.
    private function numberFont(dc as Dc) as Graphics.FontType {
        var w = dc.getWidth();
        var h = dc.getHeight();
        var font = _font;
        if (font != null && _sizedFor == w * 10000 + h) {
            return font;
        }
        font = null;
        if (Graphics has :getVectorFont) {
            // Scalable fonts: the largest size that fits.
            var lo = 20;
            var hi = h;
            while (lo < hi) {
                var mid = (lo + hi + 1) / 2;
                var f = vectorFont(mid);
                if (f != null && fits(dc, f, w, h)) {
                    lo = mid;
                } else {
                    hi = mid - 1;
                }
            }
            font = vectorFont(lo);
        }
        if (font == null) {
            var fonts = [Graphics.FONT_NUMBER_THAI_HOT, Graphics.FONT_NUMBER_HOT, Graphics.FONT_NUMBER_MEDIUM,
                Graphics.FONT_NUMBER_MILD, Graphics.FONT_LARGE] as Array<Graphics.FontDefinition>;
            font = fonts[fonts.size() - 1];
            for (var i = 0; i < fonts.size(); i++) {
                if (fits(dc, fonts[i], w, h)) {
                    font = fonts[i];
                    break;
                }
            }
        }
        _font = font;
        _digitH = digitHeight(font);
        _sizedFor = w * 10000 + h;
        return font;
    }

    private function vectorFont(size as Number) as Graphics.VectorFont? {
        return Graphics.getVectorFont({ :face => ["RobotoCondensedBold", "RobotoRegular"], :size => size });
    }

    // Height of the digits: the font's ascent less the space above them.
    // Number fonts carry little; text fonts leave room for accents.
    private function digitHeight(font as Graphics.FontType) as Number {
        return (Graphics.getFontAscent(font) * 0.92).toNumber();
    }

    // Whether the stacked layout fits: the labels inside the top and bottom
    // edges, and each number narrower than the screen at its outer edge.
    private function fits(dc as Dc, font as Graphics.FontType, w as Number, h as Number) as Boolean {
        var digitH = digitHeight(font);
        var pad = h * 0.04;
        var labelH = Graphics.getFontHeight(Graphics.FONT_XTINY);
        var r = w / 2.0;
        // From the centre to the outer edge of a number, and of its label.
        var toNumberEdge = pad / 2 + digitH;
        var toLabelEdge = toNumberEdge + labelH;
        if (toLabelEdge > r * 0.94) {
            return false;
        }
        var chord = 2 * Math.sqrt(r * r - toNumberEdge * toNumberEdge);
        var widest = 0;
        for (var i = 0; i < SIZING_TEXT.size(); i++) {
            var tw = dc.getTextWidthInPixels(SIZING_TEXT[i], font);
            if (tw > widest) {
                widest = tw;
            }
        }
        return widest + w * 0.06 <= chord;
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

}
