import Toybox.Activity;
import Toybox.ActivityRecording;
import Toybox.Application;
import Toybox.Attention;
import Toybox.FitContributor;
import Toybox.Lang;
import Toybox.Position;
import Toybox.SensorLogging;
import Toybox.System;
import Toybox.Time;
import Toybox.WatchUi;

// Ties the round, the GPS, the throw detector and the activity recording
// together, and writes the log lines the field test needs.
//
// The watch detects each throw from a spike in wrist motion and records it
// where it was thrown from, then asks for its type. START adds a throw the
// watch missed, and LAP, pressed at the basket, marks the basket, ends the
// hole and closes its lap. End and save ends the last hole the same way
// without opening a new lap.
//
// Log lines are kept short because the watch caps the log file at about 5 KB
// (plus one .BAK of the same size):
//   E,<event: LAUNCH STARTED SAVED DISCARDED>,<epoch>,<hole>,<total throws>,<battery %>,<free bytes>,<raw sensor log 1/0>,<samples/s>
//   T,<hole>,<throw>,<epoch>,<lat>,<lon>,<gps quality>,<peak mg>,<ax ay az>,<gx gy gz>,<peak deg/s>,<axis>,<ms over 2 g>,<mph x10>,<max axis mg>,<max axis deg/s>
//   A,<hole>,<throw>,<epoch>,<lat>,<lon>,<gps quality>
//   N,<epoch>,<peak mg>,<peak deg/s>,<axis>,<ms over 2 g>,<gx gy gz>
//   C,<hole>,<throw>,<type: 0 unconfirmed 1 backhand 2 forehand 4 other, X not a throw>
//   H,<hole ended>,<throws on it>,<total throws>,<lat>,<lon>,<gps quality>,<battery %>,<free bytes>,<putts>,<samples/s>
//   R,<hole reopened>
//   D,<hole>,<throw deleted>
// T is a detected throw and A one added with START. N is a smaller spike that
// was not taken as a throw. In T, a is the acceleration vector at the peak
// and g the gravity vector just before the spike, both in milli-g in the
// watch's axes; axis is the axis the wrist turned around fastest, with its
// sign. H marks the basket. An empty lat/lon means there was no GPS fix.
class Spike {
    const LAP_THROWS_FIELD_ID = 0;
    const TOTAL_THROWS_FIELD_ID = 1;
    // A fix older than this is not used as a position.
    const FIX_MAX_AGE_S = 5;
    const RAW_KEY = "raw";

    var round as Round;
    var tracker as Tracker;
    var detector as ThrowDetector;
    var status as String = "";
    // Record raw accelerometer and gyroscope data in the activity file.
    var rawLogging as Boolean = true;
    // Index in round.throws of the throw whose type is being asked, or -1.
    var pending as Number = -1;

    private var _session as ActivityRecording.Session?;
    private var _lapThrows as FitContributor.Field?;
    private var _totalThrows as FitContributor.Field?;
    // Throws on the current hole already counted in an earlier lap. Nonzero
    // only after a hole is reopened, since its LAP has already closed a lap.
    private var _lapBase as Number = 0;
    private var _confirmOpen as Boolean = false;

    function initialize() {
        round = new Round();
        tracker = new Tracker(method(:onFix));
        detector = new ThrowDetector(method(:onSwing));
        var raw = Storage.getValue(RAW_KEY);
        if (raw instanceof Boolean) {
            rawLogging = raw;
        }
        logEvent("LAUNCH");
    }

    function isRecording() as Boolean {
        return _session != null;
    }

    function onFix() as Void {
        WatchUi.requestUpdate();
    }

    // What START does right now, for its label on the bezel.
    function startLabel() as String {
        return _session == null ? "START" : "ADD THROW";
    }

    // What BACK/LAP does right now. Null when it does nothing.
    function lapLabel() as String? {
        if (_session == null) {
            return "EXIT";
        }
        return round.throwsThisHole() == 0 ? null : "END HOLE";
    }

    function toggleRawLogging() as Void {
        rawLogging = !rawLogging;
        Storage.setValue(RAW_KEY, rawLogging);
    }

    // START: begins the round, or adds a throw the watch missed.
    function onStartPressed() as Void {
        if (_session == null) {
            beginSession();
            return;
        }
        var fix = freshFix();
        var i = recordThrow(fix, null);
        System.println("A," + round.hole + "," + round.throwsThisHole() + "," + Time.now().value()
            + "," + position(fix));
        ask(i);
    }

    // BACK/LAP, pressed at the basket: marks it and ends the hole. Returns
    // false to let the app exit.
    function onBackPressed() as Boolean {
        if (_session == null) {
            return false;
        }
        var ended = round.hole;
        var throws = round.throwsThisHole();
        if (throws == 0) {
            status = "No throws yet";
            buzz(400);
            WatchUi.requestUpdate();
            return true;
        }
        var fix = markBasket();
        var session = _session;
        if (session != null) {
            session.addLap();
        }
        _lapBase = 0;
        status = fix == null ? "No GPS: basket not marked"
            : "Hole " + ended + ": " + throws + (throws == 1 ? " throw" : " throws")
                + ", " + round.puttsOnHole(ended) + " putt" + (round.puttsOnHole(ended) == 1 ? "" : "s");
        buzz(500);
        WatchUi.requestUpdate();
        return true;
    }

    // Ends the current hole with the basket where the wearer stands, sets the
    // lap's throw count and logs H. The caller closes the lap. Returns the fix
    // used, or null without one.
    private function markBasket() as Fix? {
        var ended = round.hole;
        var throws = round.throwsThisHole();
        var fix = freshFix();
        updateFields();
        round.endHole(fix == null ? null : fix.lat, fix == null ? null : fix.lon);
        var stats = System.getSystemStats();
        System.println("H," + ended + "," + throws + "," + round.totalThrows() + "," + position(fix)
            + "," + stats.battery.format("%.1f") + "," + stats.freeMemory + "," + round.puttsOnHole(ended)
            + "," + detector.measuredRate);
        return fix;
    }

    // A spike of wrist motion from the detector.
    function onSwing(s as Swing) as Void {
        if (_session == null) {
            return;
        }
        if (!s.isThrow) {
            System.println("N," + Time.now().value() + "," + s.peakMg + "," + s.peakDps + "," + s.axis
                + "," + s.durMs + "," + s.gx + " " + s.gy + " " + s.gz);
            return;
        }
        var fix = freshFix();
        var i = recordThrow(fix, s);
        System.println("T," + round.hole + "," + round.throwsThisHole() + "," + Time.now().value()
            + "," + position(fix) + "," + s.peakMg + "," + s.ax + " " + s.ay + " " + s.az
            + "," + s.gx + " " + s.gy + " " + s.gz + "," + s.peakDps + "," + s.axis + "," + s.durMs
            + "," + s.mphX10 + "," + s.maxAxisMg + "," + s.maxAxisDps);
        ask(i);
    }

    // Stores a throw on the current hole. An earlier throw still waiting for
    // its type keeps the type Unconfirmed.
    private function recordThrow(fix as Fix?, s as Swing?) as Number {
        closeConfirm();
        var i = round.addThrow(fix == null ? null : fix.lat, fix == null ? null : fix.lon,
            fix == null ? 0 : fix.quality, Time.now().value(),
            s == null ? 0 : s.peakMg, s == null ? 0 : s.peakDps, s == null ? 0 : s.mphX10);
        updateFields();
        status = fix == null ? "No GPS fix" : "";
        return i;
    }

    // Long buzz and the type question for throw i.
    private function ask(i as Number) as Void {
        pending = i;
        buzz(800);
        var menu = new WatchUi.Menu2({ :title => "Throw " + round.throwsThisHole() + "?" });
        menu.addItem(new WatchUi.MenuItem("Backhand", null, Round.TYPE_BACKHAND, null));
        menu.addItem(new WatchUi.MenuItem("Forehand", null, Round.TYPE_FOREHAND, null));
        menu.addItem(new WatchUi.MenuItem("Other", "Thumber, roller...", Round.TYPE_OTHER, null));
        menu.addItem(new WatchUi.MenuItem("Not a throw", null, :none, null));
        WatchUi.pushView(menu, new ConfirmDelegate(), WatchUi.SLIDE_UP);
        _confirmOpen = true;
        WatchUi.requestUpdate();
    }

    // The answer to the type question: a type, or :none for not a throw.
    // The question view has already been closed.
    function confirm(answer as Number or Symbol) as Void {
        _confirmOpen = false;
        var i = pending;
        pending = -1;
        if (i < 0 || i >= round.throws.size()) {
            return;
        }
        var h = round.throws[i][0] as Number;
        var line = "C," + h + "," + (round.throwsOn(h).indexOf(i) + 1) + ",";
        if (answer == :none) {
            round.removeThrow(i);
            updateFields();
            System.println(line + "X");
            status = "Throw removed";
        } else {
            round.setType(i, answer as Number);
            System.println(line + answer);
        }
        WatchUi.requestUpdate();
    }

    // The type question was closed with BACK: the throw stays Unconfirmed.
    function confirmSkipped() as Void {
        _confirmOpen = false;
        pending = -1;
        WatchUi.requestUpdate();
    }

    private function closeConfirm() as Void {
        if (_confirmOpen) {
            WatchUi.popView(WatchUi.SLIDE_IMMEDIATE);
        }
        _confirmOpen = false;
        pending = -1;
    }

    function deleteLastThrow() as Void {
        var hole = round.hole;
        var n = round.throwsThisHole();
        if (round.removeLastThrow()) {
            System.println("D," + hole + "," + n);
            status = "Throw " + n + " deleted";
            updateFields();
        } else {
            status = "No throw to delete";
        }
        WatchUi.requestUpdate();
    }

    // Reopens the hole just ended, while no throw is recorded on the next.
    function reopenHole() as Void {
        if (round.reopenHole()) {
            // Its LAP already closed a lap; this lap counts only new throws.
            _lapBase = round.throwsThisHole();
            System.println("R," + round.hole);
            status = "Hole " + round.hole + " reopened";
            updateFields();
        } else {
            status = "Can't reopen";
        }
        WatchUi.requestUpdate();
    }

    function canReopen() as Boolean {
        return round.hole > 1 && round.throwsThisHole() == 0;
    }

    // Ends the round. With save, a hole that has throws is ended first, with
    // the basket where the wearer stands, so the last hole needs no LAP and the
    // activity has no empty lap at the end.
    function endRound(save as Boolean) as Void {
        closeConfirm();
        detector.stop();
        var session = _session;
        if (session != null) {
            if (save && round.throwsThisHole() > 0) {
                markBasket();
            }
            updateFields();
            session.stop();
            if (save) {
                session.save();
            } else {
                session.discard();
            }
        }
        _session = null;
        _lapBase = 0;
        _lapThrows = null;
        _totalThrows = null;
        logEvent(save ? "SAVED" : "DISCARDED");
        status = (save ? "Saved: " : "Discarded: ") + round.holesCompleted() + " holes";
        round.active = false;
        buzz(600);
        WatchUi.requestUpdate();
    }

    // Called when the app closes.
    function shutdown() as Void {
        detector.stop();
        tracker.disable();
    }

    private function beginSession() as Void {
        round.start();
        var sport = Activity.SPORT_GENERIC;
        if (Activity has :SPORT_DISC_GOLF) {
            sport = Activity.SPORT_DISC_GOLF;
        }
        var options = {
            :name => "Disc Golf",
            :sport => sport,
            :subSport => Activity.SUB_SPORT_GENERIC
        };
        if (rawLogging) {
            var sensors = { :accelerometer => { :enabled => true } };
            if (detector.gyro) {
                sensors[:gyroscope] = { :enabled => true };
            }
            options[:sensorLogger] = new SensorLogging.SensorLogger(sensors);
        }
        var session = ActivityRecording.createSession(options);
        _lapThrows = session.createField("throws", LAP_THROWS_FIELD_ID, FitContributor.DATA_TYPE_UINT8,
            { :mesgType => FitContributor.MESG_TYPE_LAP, :units => "throws" });
        _totalThrows = session.createField("total_throws", TOTAL_THROWS_FIELD_ID, FitContributor.DATA_TYPE_UINT16,
            { :mesgType => FitContributor.MESG_TYPE_SESSION, :units => "throws" });
        session.start();
        _session = session;
        detector.start();
        status = "";
        logEvent("STARTED");
        buzz(200);
        WatchUi.requestUpdate();
    }

    private function updateFields() as Void {
        var lap = _lapThrows;
        if (lap != null) {
            var n = round.throwsThisHole() - _lapBase;
            lap.setData(n < 0 ? 0 : n);
        }
        var total = _totalThrows;
        if (total != null) {
            total.setData(round.totalThrows());
        }
    }

    // The latest fix, if it is recent enough to use as a position.
    private function freshFix() as Fix? {
        var fix = tracker.last;
        if (fix == null || fix.quality < Position.QUALITY_POOR
                || Time.now().value() - fix.ts > FIX_MAX_AGE_S) {
            return null;
        }
        return fix;
    }

    // "lat,lon,quality" for the log, or ",,0" without a fix.
    private static function position(fix as Fix?) as String {
        if (fix == null) {
            return ",,0";
        }
        return fix.lat.format("%.7f") + "," + fix.lon.format("%.7f") + "," + fix.quality;
    }

    // Simulator and debug builds only: a fake throw for trying the flow.
    (:debug)
    function simulateThrow() as Void {
        var s = new Swing();
        s.isThrow = true;
        s.peakMg = 6200;
        s.peakDps = 1450;
        s.axis = "-z";
        s.durMs = 120;
        s.mphX10 = 215;
        s.gz = 980;
        onSwing(s);
    }

    private function logEvent(event as String) as Void {
        var stats = System.getSystemStats();
        System.println("E," + event + "," + Time.now().value() + "," + round.hole + "," + round.totalThrows()
            + "," + stats.battery.format("%.1f") + "," + stats.freeMemory + "," + (rawLogging ? 1 : 0)
            + "," + detector.measuredRate);
    }

    private function buzz(ms as Number) as Void {
        if (Attention has :vibrate) {
            Attention.vibrate([new Attention.VibeProfile(75, ms)]);
        }
    }
}

// The throw-type question. BACK leaves the throw Unconfirmed.
class ConfirmDelegate extends WatchUi.Menu2InputDelegate {

    function initialize() {
        Menu2InputDelegate.initialize();
    }

    function onSelect(item as WatchUi.MenuItem) as Void {
        WatchUi.popView(WatchUi.SLIDE_DOWN);
        getSpike().confirm(item.getId() as Number or Symbol);
    }

    function onBack() as Void {
        WatchUi.popView(WatchUi.SLIDE_DOWN);
        getSpike().confirmSkipped();
    }
}
