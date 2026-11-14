import Toybox.Activity;
import Toybox.ActivityRecording;
import Toybox.Attention;
import Toybox.FitContributor;
import Toybox.Lang;
import Toybox.Math;
import Toybox.System;
import Toybox.Time;
import Toybox.WatchUi;

// Ties the round, the GPS and the activity recording together, supplies the
// on-screen prompts, and writes the log lines the field protocol needs.
//
// Log lines are kept short because the watch caps the log file at about 5 KB
// (plus one .BAK of the same size):
//   E,<event>,<epoch>,<hole>,<total throws>,<battery %>,<free bytes>,<gps mode>
//   M,<hole>,<throw, 0 = basket>,<epoch of last fix>,<lat>,<lon>,<worst quality>,<dLat dLon>,...
//   H,<hole completed>,<throws on it>,<total throws>,<battery %>,<free bytes>
//   U,<hole>,<throws now marked on it>
// In an M line, lat/lon is the fix that was current at the button press and
// each "dLat dLon" pair is one captured fix as an offset from it in units of
// 0.0000001 degree.
class Spike {
    const LAP_THROWS_FIELD_ID = 0;
    const TOTAL_THROWS_FIELD_ID = 1;

    var round as Round;
    var tracker as Tracker;
    var status as String = "";
    var resumed as Boolean = false;
    // Distance of the last completed throw in feet, between averaged marks.
    // Null until a lie is marked, and again once the next tee is marked.
    var lastFeet as Float?;

    private var _session as ActivityRecording.Session?;
    private var _lapThrows as FitContributor.Field?;
    private var _totalThrows as FitContributor.Field?;
    private var _basketPending as Boolean = false;

    function initialize() {
        round = new Round();
        tracker = new Tracker(method(:onFix));
        resumed = round.load();
        if (resumed) {
            status = "Resume: START";
        }
        logEvent("LAUNCH");
    }

    // Two short lines for the bottom of the main screen.
    function hintLines() as Array<String> {
        if (_session == null) {
            return [resumed ? "START: resume" : "START: begin round", ""];
        }
        if (tracker.isCapturing()) {
            return ["Wait for the buzz", ""];
        }
        if (round.throwsThisHole() == 0) {
            var first = "Stand on tee pad";
            if (round.hole > 1) {
                var n = round.throwsOnHole(round.hole - 1);
                first = "Hole " + (round.hole - 1) + ": " + n + (n == 1 ? " throw" : " throws");
            }
            return [first, "START: mark tee"];
        }
        return ["START: mark lie", "LAP: in basket"];
    }

    // Longer help for the current situation, shown by the DOWN button.
    function helpText() as String {
        if (_session == null) {
            if (resumed) {
                return "An unfinished round was found. Press START to continue at hole " + round.hole
                    + ". Hold UP for the menu to discard it.";
            }
            return "Press START to begin a round. Recording starts right away. Hold UP for the menu.";
        }
        if (tracker.isCapturing()) {
            return "Stand still until the watch buzzes. It is averaging your GPS position.";
        }
        var n = round.throwsThisHole();
        if (n == 0) {
            return "Stand on the tee pad for hole " + round.hole
                + " and press START to mark it before your first throw.";
        }
        return "After throw " + n + ", stand behind your disc and press START to mark your lie."
            + " If it is in the basket, stand at the basket and press LAP.";
    }

    function isRecording() as Boolean {
        return _session != null;
    }

    function onFix() as Void {
        WatchUi.requestUpdate();
    }

    // START button: begins (or resumes) the round, then marks throws.
    function onStartPressed() as Void {
        if (tracker.isCapturing()) {
            return;
        }
        if (_session == null) {
            beginSession();
            return;
        }
        _basketPending = false;
        requestMark();
    }

    // BACK/LAP button. Returns false to let the app exit.
    function onBackPressed() as Boolean {
        if (_session == null) {
            return false;
        }
        if (tracker.isCapturing()) {
            return true;
        }
        if (round.throwsThisHole() == 0) {
            status = "Mark the tee first";
            buzz(400);
            WatchUi.requestUpdate();
            return true;
        }
        _basketPending = true;
        requestMark();
        return true;
    }

    function undo() as Void {
        if (round.undoThrow()) {
            round.save();
            lastFeet = null;
            status = "Undone";
            System.println("U," + round.hole + "," + round.throwsThisHole());
        } else {
            status = "Nothing to undo";
        }
        WatchUi.requestUpdate();
    }

    function endRound(save as Boolean) as Void {
        var session = _session;
        if (session != null) {
            var total = _totalThrows;
            if (total != null) {
                total.setData(round.totalThrows);
            }
            var lap = _lapThrows;
            if (lap != null) {
                lap.setData(round.throwsThisHole());
            }
            session.stop();
            if (save) {
                session.save();
            } else {
                session.discard();
            }
        }
        _session = null;
        _lapThrows = null;
        _totalThrows = null;
        logEvent(save ? "SAVED" : "DISCARDED");
        status = (save ? "Saved: " : "Discarded: ") + round.holesCompleted() + " holes";
        round.active = false;
        round.clearStored();
        resumed = false;
        lastFeet = null;
        buzz(600);
        WatchUi.requestUpdate();
    }

    private function beginSession() as Void {
        if (!round.active) {
            round.start();
        }
        var sport = Activity.SPORT_GENERIC;
        if (Activity has :SPORT_DISC_GOLF) {
            sport = Activity.SPORT_DISC_GOLF;
        }
        var session = ActivityRecording.createSession({
            :name => "Disc Golf",
            :sport => sport,
            :subSport => Activity.SUB_SPORT_GENERIC
        });
        _lapThrows = session.createField("throws", LAP_THROWS_FIELD_ID, FitContributor.DATA_TYPE_UINT8,
            { :mesgType => FitContributor.MESG_TYPE_LAP, :units => "throws" });
        _totalThrows = session.createField("total_throws", TOTAL_THROWS_FIELD_ID, FitContributor.DATA_TYPE_UINT16,
            { :mesgType => FitContributor.MESG_TYPE_SESSION, :units => "throws" });
        session.start();
        _session = session;
        round.save();
        status = "";
        logEvent(resumed ? "RESUMED" : "STARTED");
        buzz(200);
        WatchUi.requestUpdate();
    }

    private function requestMark() as Void {
        if (tracker.last == null) {
            status = "No GPS fix";
            buzz(400);
        } else {
            status = "Hold still";
            buzz(100);
            tracker.capture(method(:onCaptured));
        }
        WatchUi.requestUpdate();
    }

    function onCaptured(single as Fix?, fixes as Array<Fix>) as Void {
        if (fixes.size() == 0) {
            status = "No GPS fix";
            buzz(400);
            WatchUi.requestUpdate();
            return;
        }
        var avg = Fix.average(fixes, fixes.size());
        var base = single != null ? single : fixes[0];
        var throwLabel = _basketPending ? 0 : round.throwNum;
        System.println(markLine(round.hole, throwLabel, base, fixes));

        // Distance of the throw that ended here; null when this is the tee.
        var feet = null;
        var prev = round.lastThrowMark();
        if (prev != null) {
            feet = Round.metersToFeet(Round.distanceM(prev[2] as Double, prev[3] as Double, avg.lat, avg.lon));
        }

        if (_basketPending) {
            var holed = round.hole;
            var throws = round.throwsThisHole();
            var lap = _lapThrows;
            if (lap != null) {
                lap.setData(throws);
            }
            round.completeHole(avg.lat, avg.lon, avg.quality, avg.ts);
            var session = _session;
            if (session != null) {
                session.addLap();
            }
            var stats = System.getSystemStats();
            System.println("H," + holed + "," + throws + "," + round.totalThrows
                + "," + stats.battery.format("%.1f") + "," + stats.freeMemory);
        } else {
            round.addThrow(avg.lat, avg.lon, avg.quality, avg.ts);
        }
        var total = _totalThrows;
        if (total != null) {
            total.setData(round.totalThrows);
        }
        lastFeet = feet;
        _basketPending = false;
        round.save();
        status = "";
        buzz(250);
        WatchUi.requestUpdate();
    }

    // One compact log line for a mark; see the format notes at the top.
    static function markLine(hole as Number, throwLabel as Number, base as Fix, fixes as Array<Fix>) as String {
        var worst = base.quality;
        var deltas = "";
        for (var i = 0; i < fixes.size(); i++) {
            var f = fixes[i];
            if (f.quality < worst) {
                worst = f.quality;
            }
            deltas += "," + offset(f.lat, base.lat) + " " + offset(f.lon, base.lon);
        }
        return "M," + hole + "," + throwLabel + "," + fixes[fixes.size() - 1].ts
            + "," + base.lat.format("%.7f") + "," + base.lon.format("%.7f") + "," + worst + deltas;
    }

    // Difference a - b in units of 0.0000001 degree.
    static function offset(a as Double, b as Double) as Number {
        return Math.round((a - b) * 10000000.0d).toNumber();
    }

    function logMode() as Void {
        logEvent("MODE");
    }

    private function logEvent(event as String) as Void {
        var stats = System.getSystemStats();
        System.println("E," + event + "," + Time.now().value() + "," + round.hole + "," + round.totalThrows
            + "," + stats.battery.format("%.1f") + "," + stats.freeMemory + "," + tracker.modeLabel);
    }

    private function buzz(ms as Number) as Void {
        if (Attention has :vibrate) {
            Attention.vibrate([new Attention.VibeProfile(75, ms)]);
        }
    }
}
