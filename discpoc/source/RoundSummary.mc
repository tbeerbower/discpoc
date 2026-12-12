import Toybox.Activity;
import Toybox.Graphics;
import Toybox.Lang;
import Toybox.System;
import Toybox.Timer;
import Toybox.WatchUi;

// The title of the Resume / Save / Discard menu: one round total at a time,
// changing every STEP_MS, as on the watch's own activity stop screen.
// HOLES (holes with throws, the one in play included, since Save ends it),
// THROWS, TIME (the activity timer) and DISTANCE (walked, from the GPS).
class RoundSummary extends WatchUi.Drawable {
    const STEP_MS = 2500;
    const COUNT = 4;

    private var _index as Number = 0;
    private var _timer as Timer.Timer?;

    function initialize() {
        Drawable.initialize({});
    }

    function start() as Void {
        if (_timer == null) {
            var timer = new Timer.Timer();
            timer.start(method(:onStep), STEP_MS, true);
            _timer = timer;
        }
    }

    function stop() as Void {
        var timer = _timer;
        if (timer != null) {
            timer.stop();
        }
        _timer = null;
    }

    function onStep() as Void {
        _index = (_index + 1) % COUNT;
        WatchUi.requestUpdate();
    }

    function draw(dc as Dc) as Void {
        var label = "";
        var value = "";
        var round = getSpike().round;
        if (_index == 0) {
            label = "HOLES";
            value = (round.holesCompleted() + (round.throwsThisHole() > 0 ? 1 : 0)).toString();
        } else if (_index == 1) {
            label = "THROWS";
            value = round.totalThrows().toString();
        } else if (_index == 2) {
            label = "TIME";
            value = formatTime();
        } else {
            label = "DISTANCE";
            value = formatDistance();
        }
        var w = dc.getWidth();
        var h = dc.getHeight();
        var labelFont = Graphics.FONT_XTINY;
        var valueFont = Graphics.FONT_MEDIUM;
        var labelH = Graphics.getFontHeight(labelFont);
        var valueH = Graphics.getFontHeight(valueFont);
        var top = (h - labelH - valueH) / 2;
        if (top < 0) {
            top = 0;
        }
        dc.setColor(Graphics.COLOR_LT_GRAY, Graphics.COLOR_TRANSPARENT);
        dc.drawText(w / 2, top, labelFont, label, Graphics.TEXT_JUSTIFY_CENTER);
        dc.setColor(Graphics.COLOR_WHITE, Graphics.COLOR_TRANSPARENT);
        dc.drawText(w / 2, top + labelH, valueFont, value, Graphics.TEXT_JUSTIFY_CENTER);
    }

    // The activity timer as h:mm:ss, or m:ss under an hour.
    private function formatTime() as String {
        var info = Activity.getActivityInfo();
        var s = 0;
        if (info != null && info.timerTime != null) {
            s = (info.timerTime as Number) / 1000;
        }
        var h = s / 3600;
        var m = (s % 3600) / 60;
        var sec = s % 60;
        if (h > 0) {
            return Lang.format("$1$:$2$:$3$", [h, m.format("%02d"), sec.format("%02d")]);
        }
        return Lang.format("$1$:$2$", [m, sec.format("%02d")]);
    }

    // Distance walked, in the units the watch is set to.
    private function formatDistance() as String {
        var info = Activity.getActivityInfo();
        var m = 0.0f;
        if (info != null && info.elapsedDistance != null) {
            m = (info.elapsedDistance as Float).toFloat();
        }
        if (System.getDeviceSettings().distanceUnits == System.UNIT_STATUTE) {
            return Lang.format("$1$ mi", [(m / 1609.344f).format("%.2f")]);
        }
        return Lang.format("$1$ km", [(m / 1000.0f).format("%.2f")]);
    }
}
