import Toybox.Activity;
import Toybox.ActivityRecording;
import Toybox.Attention;
import Toybox.FitContributor;
import Toybox.Lang;
import Toybox.Math;
import Toybox.Position;
import Toybox.System;
import Toybox.Time;
import Toybox.Timer;
import Toybox.WatchUi;

// Ties the round, the GPS and the activity recording together, supplies the
// on-screen text, and writes the log lines the field protocol needs.
//
// START marks the tee and then every lie. LAP marks the basket and ends the
// hole. On the hole summary LAP reopens the hole, keeping the basket mark as
// a lie; the menu's "End hole here" ends a hole whose basket was marked with
// START.
//
// Log lines are kept short because the watch caps the log file at about 5 KB
// (plus one .BAK of the same size):
//   E,<event: LAUNCH STARTED RESUMED PAUSED SAVED DISCARDED MODE>,<epoch>,<hole>,<total throws>,<battery %>,<free bytes>,<gps mode>
//   M,<hole>,<mark number, 1 = tee>,<epoch of fix>,<lat>,<lon>,<quality>
//   F,<hole>,<mark number>,<dLat dLon>,...
//   H,<hole ended>,<throws on it>,<total throws>,<battery %>,<free bytes>
//   U,<hole>,<marks now on it>
// A mark is the latest fix at the button press, stored at once. The next few
// fixes after it are logged in an F line for accuracy analysis only, each as
// an offset from the mark in units of 0.0000001 degree; they are not used and
// the player need not stand still for them. The basket of a hole is its last
// M line before its H line.
class Spike {
    const LAP_THROWS_FIELD_ID = 0;
    const TOTAL_THROWS_FIELD_ID = 1;
    const SUMMARY_MS = 30000;
    // A fix older than this is not used for a mark.
    const FIX_MAX_AGE_S = 3;

    var round as Round;
    var tracker as Tracker;
    var status as String = "";
    var resumed as Boolean = false;
    // The hole whose summary is on screen, or null.
    var summaryHole as Number?;

    private var _session as ActivityRecording.Session?;
    private var _lapThrows as FitContributor.Field?;
    private var _totalThrows as FitContributor.Field?;
    // The mark whose follow-up fixes are being collected for the F line.
    private var _followHole as Number = 0;
    private var _followMark as Number = 0;
    private var _followBase as Fix?;
    // True after a hole ends until the next tee is marked. The lap for a hole
    // is closed at the next tee rather than at LAP, so that ending the round
    // after the last hole does not leave an empty trailing lap, and so that
    // the hole can still be reopened with Undo.
    private var _lapPending as Boolean = false;
    private var _summaryTimer as Timer.Timer?;

    function initialize() {
        round = new Round();
        tracker = new Tracker(method(:onFix));
        resumed = round.load();
        logEvent("LAUNCH");
    }

    function isRecording() as Boolean {
        return _session != null;
    }

    // Short heading for the instruction page.
    function headline() as String {
        if (_session == null && resumed) {
            return "Round paused";
        }
        return "Hole " + round.hole;
    }

    // What to do next, for the instruction page.
    function instructions() as String {
        if (_session == null) {
            if (resumed) {
                return "Press START to continue at hole " + round.hole
                    + ", or press UP to discard the round. Press LAP to exit.";
            }
            if (tracker.last == null) {
                return "Waiting for GPS. When the dot turns green, stand on the tee and press START. Press LAP to exit.";
            }
            return "Stand on the tee and press START to begin the round and mark the tee. Press LAP to exit.";
        }
        var marks = round.marksThisHole();
        if (marks == 0) {
            return "Stand on the tee and press START to mark it.";
        }
        return "Make your " + Round.ordinal(marks)
            + " throw, then stand at your disc and press START to mark your lie, or LAP if it's in the basket.";
    }

    // What START does right now, as a label for its indicator on the data
    // page (one or two words, shown one per line). Null when it does nothing.
    function startLabel() as String? {
        if (_session == null) {
            return resumed ? "RESUME" : "MARK TEE";
        }
        return round.marksThisHole() == 0 ? "MARK TEE" : "MARK LIE";
    }

    // What BACK/LAP does right now. Null when the button does nothing.
    function lapLabel() as String? {
        if (_session == null) {
            return "EXIT";
        }
        return round.marksThisHole() == 0 ? null : "IN BASKET";
    }

    function onFix() as Void {
        WatchUi.requestUpdate();
    }

    // START: begins the round with the first tee mark, resumes a paused
    // round, or marks the tee or where a throw landed.
    function onStartPressed() as Void {
        if (summaryHole != null) {
            return;
        }
        if (_session == null) {
            if (resumed) {
                beginSession();
                return;
            }
            if (freshFix() == null) {
                noFix();
                return;
            }
            beginSession();
        }
        mark();
    }

    // BACK/LAP: marks the basket and ends the hole. Returns false to let the
    // app exit.
    function onBackPressed() as Boolean {
        if (_session == null) {
            return false;
        }
        if (summaryHole != null) {
            return true;
        }
        if (round.marksThisHole() == 0) {
            status = "Mark the tee first";
            buzz(400);
            WatchUi.requestUpdate();
            return true;
        }
        if (mark()) {
            endHole();
        }
        return true;
    }

    // Ends the current hole, taking its last mark as the basket. Also used by
    // the menu when the basket was marked with START.
    function endHole() as Void {
        var ended = round.hole;
        var throws = round.throwsThisHole();
        if (!round.endHole()) {
            return;
        }
        var lap = _lapThrows;
        if (lap != null) {
            lap.setData(throws);
        }
        _lapPending = true;
        round.save();
        var stats = System.getSystemStats();
        System.println("H," + ended + "," + throws + "," + round.totalThrows
            + "," + stats.battery.format("%.1f") + "," + stats.freeMemory);
        status = "";
        showSummary(ended);
        buzz(500);
    }

    // Removes the last mark, or reopens the hole just ended if its next tee
    // is not marked yet.
    function undo() as Void {
        if (round.undoMark()) {
            status = "Mark removed";
        } else if (_lapPending && round.reopenHole()) {
            _lapPending = false;
            status = "Hole " + round.hole + " reopened";
        } else {
            status = "Nothing to undo";
            WatchUi.requestUpdate();
            return;
        }
        var lap = _lapThrows;
        if (lap != null) {
            lap.setData(round.throwsThisHole());
        }
        var total = _totalThrows;
        if (total != null) {
            total.setData(round.totalThrows);
        }
        round.save();
        System.println("U," + round.hole + "," + round.marksThisHole());
        WatchUi.requestUpdate();
    }

    // LAP on the hole summary: the hole was ended by mistake. Reopens it with
    // the basket mark kept as a lie.
    function undoHoleEnd() as Void {
        dismissSummary(false);
        undo();
    }

    // Called before the menu opens: closes the hole summary, so menu actions
    // never race with it.
    function prepareMenu() as Void {
        dismissSummary(false);
    }

    function endRound(save as Boolean) as Void {
        tracker.flush();
        dismissSummary(false);
        closeSession(save);
        logEvent(save ? "SAVED" : "DISCARDED");
        status = (save ? "Saved: " : "Discarded: ") + round.holesCompleted() + " holes";
        round.active = false;
        round.clearStored();
        resumed = false;
        buzz(600);
        WatchUi.requestUpdate();
    }

    // "Resume later": saves the activity recorded so far and keeps the round
    // in storage, so START continues it at the same hole, now or after the
    // app has been closed. The rest of the round is recorded as a second
    // activity.
    function pauseRound() as Void {
        if (_session == null) {
            return;
        }
        tracker.flush();
        dismissSummary(false);
        closeSession(true);
        round.save();
        resumed = true;
        status = "";
        logEvent("PAUSED");
        buzz(600);
        WatchUi.requestUpdate();
    }

    // Hole summary, closed by any button, a touch, or after 30 seconds.
    private function showSummary(h as Number) as Void {
        summaryHole = h;
        var timer = new Timer.Timer();
        timer.start(method(:onSummaryTimeout), SUMMARY_MS, false);
        _summaryTimer = timer;
        WatchUi.requestUpdate();
    }

    function onSummaryTimeout() as Void {
        dismissSummary(true);
    }

    // Closes the hole summary. After every ninth hole, offerEnd asks whether
    // to end the round or play on.
    function dismissSummary(offerEnd as Boolean) as Void {
        var h = summaryHole;
        if (h == null) {
            return;
        }
        var timer = _summaryTimer;
        if (timer != null) {
            timer.stop();
        }
        _summaryTimer = null;
        summaryHole = null;
        WatchUi.requestUpdate();
        if (offerEnd && h % 9 == 0 && _session != null) {
            var menu = new WatchUi.Menu2({ :title => h + " holes done" });
            menu.addItem(new WatchUi.MenuItem("Play hole " + (h + 1), null, :continue, null));
            menu.addItem(new WatchUi.MenuItem("End and save", null, :save, null));
            WatchUi.pushView(menu, new NinthHoleDelegate(), WatchUi.SLIDE_UP);
        }
    }

    private function noFix() as Void {
        status = "No GPS fix";
        buzz(400);
        WatchUi.requestUpdate();
    }

    private function closeSession(save as Boolean) as Void {
        var session = _session;
        if (session != null) {
            var total = _totalThrows;
            if (total != null) {
                total.setData(round.totalThrows);
            }
            // With no hole in progress the open lap is still the last ended
            // hole, and its throw count is already set.
            var lap = _lapThrows;
            if (lap != null && round.marksThisHole() > 0) {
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
        _lapPending = false;
        _lapThrows = null;
        _totalThrows = null;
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

    // The latest fix, if it is recent and good enough to mark with.
    private function freshFix() as Fix? {
        var fix = tracker.last;
        if (fix == null || fix.quality < Position.QUALITY_POOR
                || Time.now().value() - fix.ts > FIX_MAX_AGE_S) {
            return null;
        }
        return fix;
    }

    // Stores the latest fix as the next mark on this hole, with a short buzz.
    // Returns false, with "No GPS fix" shown, when there is no usable fix.
    private function mark() as Boolean {
        var fix = freshFix();
        if (fix == null) {
            noFix();
            return false;
        }
        var markNum = round.marksThisHole() + 1;
        System.println(markLine(round.hole, markNum, fix));
        // Log the fixes that follow this mark, for analysis only. A capture
        // still running for the previous mark is written out first.
        tracker.flush();
        _followHole = round.hole;
        _followMark = markNum;
        _followBase = fix;
        tracker.capture(method(:onFollowUp));

        var session = _session;
        if (_lapPending && session != null) {
            session.addLap();
        }
        _lapPending = false;
        round.addMark(fix.lat, fix.lon, fix.quality, fix.ts);
        var lap = _lapThrows;
        if (lap != null) {
            lap.setData(round.throwsThisHole());
        }
        var total = _totalThrows;
        if (total != null) {
            total.setData(round.totalThrows);
        }
        round.save();
        status = "";
        buzz(150);
        WatchUi.requestUpdate();
        return true;
    }

    function onFollowUp(single as Fix?, fixes as Array<Fix>) as Void {
        var base = _followBase;
        _followBase = null;
        if (base != null && fixes.size() > 0) {
            System.println(fixLine(_followHole, _followMark, base, fixes));
        }
    }

    // The log line for a mark; see the format notes at the top.
    static function markLine(hole as Number, markNum as Number, fix as Fix) as String {
        return "M," + hole + "," + markNum + "," + fix.ts
            + "," + fix.lat.format("%.7f") + "," + fix.lon.format("%.7f") + "," + fix.quality;
    }

    // The log line for the fixes that followed a mark, as offsets from it.
    static function fixLine(hole as Number, markNum as Number, base as Fix, fixes as Array<Fix>) as String {
        var line = "F," + hole + "," + markNum;
        for (var i = 0; i < fixes.size(); i++) {
            line += "," + offset(fixes[i].lat, base.lat) + " " + offset(fixes[i].lon, base.lon);
        }
        return line;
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
