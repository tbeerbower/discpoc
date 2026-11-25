import Toybox.Activity;
import Toybox.ActivityRecording;
import Toybox.Application;
import Toybox.Attention;
import Toybox.FitContributor;
import Toybox.Lang;
import Toybox.Math;
import Toybox.Position;
import Toybox.SensorLogging;
import Toybox.System;
import Toybox.Time;
import Toybox.Timer;
import Toybox.WatchUi;

// Ties the round, the GPS, the throw detector and the activity recording
// together, and writes the log lines the field test needs.
//
// The watch detects each throw from a spike in wrist motion, records it
// where it was thrown from with a type guessed from the wrist angle, and
// asks whether it was a throw: START yes, LAP no, and no answer within
// CONFIRM_S seconds (or a next throw first) counts as yes. START adds a throw the
// watch missed, and LAP, pressed at the basket, marks the basket, ends the
// hole and closes its lap. End and save ends the last hole the same way
// without opening a new lap.
//
// The watch caps the log file at about 5 KB and keeps one older .BAK of the
// same size, so a round must stay well under 5 KB to survive whole. Lines are
// kept short: times are seconds since STARTED, and positions are metres east
// and north of the first fix of the round, which O gives once.
//   E,<event: LAUNCH STARTED SAVED DISCARDED>,<epoch>,<hole>,<total throws>,<battery %>,<free bytes>,<raw sensor log 1/0>,<samples/s>
//   O,<lat>,<lon>
//   T,<hole>,<throw>,<s>,<east m>,<north m>,<gps quality>,<peak mg>,<gx gy gz>,<peak deg/s>,<axis>,<ms over 2 g>,<type>
//   A,<hole>,<throw>,<s>,<east m>,<north m>,<gps quality>
//   N,<s>,<peak mg>,<peak deg/s>,<ms over 2 g>
//   C,<hole>,<throw>,<how: Y START, T timed out, N next throw or round ended, X not a throw>
//   H,<hole ended>,<throws on it>,<total throws>,<east m>,<north m>,<gps quality>,<battery %>,<putts>
//   R,<hole reopened>
//   D,<hole>,<throw deleted>
// T is a detected throw, with its type 1 backhand, 2 forehand or 4 other, and
// A a backhand added with START, which needs no C. N is a spike of at least
// N_MIN_MG (or N_MIN_DPS) that was not taken as a throw. In T, g is the
// gravity vector just before the spike in milli-g in the watch's axes; axis
// is the axis the wrist turned around fastest, with its sign. H marks the
// basket. An empty position means there was no GPS fix.
//
// The activity file carries the round too, so it can be read without the log:
//   record (every second): hole, hole_throws (throws on that hole so far) and
//     throw_type (type of the hole's latest throw: 1 backhand, 2 forehand,
//     4 other, plus 16 when added with START), throw_lat and throw_lon
//     (where the hole's latest throw was made, in semicircles like the
//     record's own position; invalid without a fix). A throw is where
//     hole_throws goes up; where it goes down, the hole's latest throws were
//     removed. The watch may save a record only every few seconds (smart
//     recording), so the throw's own position is kept rather than relying
//     on the record's.
//   lap (one per LAP): hole, throws and putts.
//   session: total_throws and total_putts.
class Spike {
    const LAP_THROWS_FIELD_ID = 0;
    const TOTAL_THROWS_FIELD_ID = 1;
    const REC_HOLE_FIELD_ID = 2;
    const REC_THROWS_FIELD_ID = 3;
    const REC_TYPE_FIELD_ID = 4;
    const LAP_HOLE_FIELD_ID = 5;
    const LAP_PUTTS_FIELD_ID = 6;
    const TOTAL_PUTTS_FIELD_ID = 7;
    const REC_LAT_FIELD_ID = 8;
    const REC_LON_FIELD_ID = 9;
    // The FIT invalid value for a signed 32-bit field.
    const NO_POSITION = 0x7FFFFFFF;
    // Added to throw_type for a throw added with START.
    const ADDED_FLAG = 16;
    // A fix older than this is not used as a position.
    const FIX_MAX_AGE_S = 5;
    const RAW_KEY = "raw";
    // Seconds to answer the throw question before it counts as a throw.
    const CONFIRM_S = 5;
    // Smaller spikes are not logged: walking reaches them all the time.
    const N_MIN_MG = 3000;
    const N_MIN_DPS = 500;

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
    private var _recHole as FitContributor.Field?;
    private var _recThrows as FitContributor.Field?;
    private var _recType as FitContributor.Field?;
    private var _recLat as FitContributor.Field?;
    private var _recLon as FitContributor.Field?;
    private var _lapHole as FitContributor.Field?;
    private var _lapPutts as FitContributor.Field?;
    private var _totalPutts as FitContributor.Field?;
    // Throws on the current hole already counted in an earlier lap. Nonzero
    // only after a hole is reopened, since its LAP has already closed a lap.
    private var _lapBase as Number = 0;
    private var _confirmOpen as Boolean = false;
    private var _confirmTimer as Timer.Timer?;
    // Seconds left on the throw question, shown as a countdown.
    var confirmLeft as Number = 0;
    // Epoch seconds when the round started; log times count from it.
    private var _startS as Number = 0;
    // First fix of the round; log positions are metres from it.
    private var _originLat as Double?;
    private var _originLon as Double?;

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
        // A throw the wearer adds is certain, so there is no question. Its
        // style is unknown; most missed throws are putts, usually backhand.
        var fix = freshFix();
        recordThrow(fix, null, Round.TYPE_BACKHAND);
        var n = round.throwsThisHole();
        System.println("A," + round.hole + "," + n + "," + seconds() + "," + position(fix));
        if (status.equals("")) {
            status = "Throw " + n + " added";
        }
        buzz(300);
        WatchUi.requestUpdate();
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
        setField(_lapPutts, 0);
        updateFields();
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
        detector.throwsOnHole = 0;
        setField(_lapPutts, round.puttsOnHole(ended));
        setField(_totalPutts, round.totalPutts());
        System.println("H," + ended + "," + throws + "," + round.totalThrows() + "," + position(fix)
            + "," + System.getSystemStats().battery.format("%.0f") + "," + round.puttsOnHole(ended));
        return fix;
    }

    // A spike of wrist motion from the detector.
    function onSwing(s as Swing) as Void {
        if (_session == null) {
            return;
        }
        if (!s.isThrow) {
            if (s.peakMg >= N_MIN_MG || s.peakDps >= N_MIN_DPS) {
                System.println("N," + seconds() + "," + s.peakMg + "," + s.peakDps + "," + s.durMs);
            }
            return;
        }
        var fix = freshFix();
        var type = detector.typeOf(s);
        var i = recordThrow(fix, s, type);
        System.println("T," + round.hole + "," + round.throwsThisHole() + "," + seconds()
            + "," + position(fix) + "," + s.peakMg + "," + s.gx + " " + s.gy + " " + s.gz
            + "," + s.peakDps + "," + s.axis + "," + s.durMs + "," + type);
        ask(i);
    }

    // Stores a throw on the current hole. An earlier throw still waiting for
    // an answer counts as a throw.
    private function recordThrow(fix as Fix?, s as Swing?, type as Number) as Number {
        closeConfirm();
        var i = round.addThrow(fix == null ? null : fix.lat, fix == null ? null : fix.lon,
            fix == null ? 0 : fix.quality, Time.now().value(),
            s == null ? 0 : s.peakMg, s == null ? 0 : s.peakDps, s == null ? 0 : s.mphX10);
        round.setType(i, type);
        setField(_recType, type + (s == null ? ADDED_FLAG : 0));
        setField(_recLat, fix == null ? NO_POSITION : semicircles(fix.lat));
        setField(_recLon, fix == null ? NO_POSITION : semicircles(fix.lon));
        updateFields();
        status = fix == null ? "No GPS fix" : "";
        return i;
    }

    // Strong alert and the yes/no question for throw i.
    private function ask(i as Number) as Void {
        pending = i;
        alert();
        WatchUi.pushView(new ConfirmView(round.throwsThisHole()), new ConfirmDelegate(), WatchUi.SLIDE_UP);
        _confirmOpen = true;
        confirmLeft = CONFIRM_S;
        var timer = new Timer.Timer();
        timer.start(method(:onConfirmTick), 1000, true);
        _confirmTimer = timer;
        WatchUi.requestUpdate();
    }

    // The answer from the question screen: START (yes) or LAP (no).
    function answer(yes as Boolean) as Void {
        if (_confirmOpen) {
            WatchUi.popView(WatchUi.SLIDE_DOWN);
            resolve(yes ? "Y" : null);
        }
    }

    // Once a second while the question is open: counts down, and at zero
    // takes it as a throw.
    function onConfirmTick() as Void {
        if (!_confirmOpen) {
            return;
        }
        confirmLeft -= 1;
        if (confirmLeft > 0) {
            WatchUi.requestUpdate();
            return;
        }
        WatchUi.popView(WatchUi.SLIDE_DOWN);
        resolve("T");
    }

    // Closes an open question, counting its throw.
    private function closeConfirm() as Void {
        if (_confirmOpen) {
            WatchUi.popView(WatchUi.SLIDE_IMMEDIATE);
            resolve("N");
        }
    }

    // Settles the pending throw: kept, logged with how it was settled, or
    // removed when how is null.
    private function resolve(how as String?) as Void {
        var timer = _confirmTimer;
        if (timer != null) {
            timer.stop();
        }
        _confirmTimer = null;
        _confirmOpen = false;
        var i = pending;
        pending = -1;
        if (i < 0 || i >= round.throws.size()) {
            return;
        }
        var h = round.throws[i][0] as Number;
        var line = "C," + h + "," + (round.throwsOn(h).indexOf(i) + 1) + ",";
        if (how == null) {
            round.removeThrow(i);
            updateFields();
            System.println(line + "X");
            status = "Throw removed";
        } else {
            System.println(line + how);
        }
        WatchUi.requestUpdate();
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
                // The lap keeps the ended hole's values: no updateFields(),
                // which would move them on to the next hole.
                markBasket();
            } else {
                updateFields();
            }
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
        _recHole = null;
        _recThrows = null;
        _recType = null;
        _recLat = null;
        _recLon = null;
        _lapHole = null;
        _lapPutts = null;
        _totalPutts = null;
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
        _recHole = session.createField("hole", REC_HOLE_FIELD_ID, FitContributor.DATA_TYPE_UINT8,
            { :mesgType => FitContributor.MESG_TYPE_RECORD });
        _recThrows = session.createField("hole_throws", REC_THROWS_FIELD_ID, FitContributor.DATA_TYPE_UINT8,
            { :mesgType => FitContributor.MESG_TYPE_RECORD, :units => "throws" });
        _recType = session.createField("throw_type", REC_TYPE_FIELD_ID, FitContributor.DATA_TYPE_UINT8,
            { :mesgType => FitContributor.MESG_TYPE_RECORD });
        _recLat = session.createField("throw_lat", REC_LAT_FIELD_ID, FitContributor.DATA_TYPE_SINT32,
            { :mesgType => FitContributor.MESG_TYPE_RECORD, :units => "semicircles" });
        _recLon = session.createField("throw_lon", REC_LON_FIELD_ID, FitContributor.DATA_TYPE_SINT32,
            { :mesgType => FitContributor.MESG_TYPE_RECORD, :units => "semicircles" });
        _lapHole = session.createField("hole", LAP_HOLE_FIELD_ID, FitContributor.DATA_TYPE_UINT8,
            { :mesgType => FitContributor.MESG_TYPE_LAP });
        _lapPutts = session.createField("putts", LAP_PUTTS_FIELD_ID, FitContributor.DATA_TYPE_UINT8,
            { :mesgType => FitContributor.MESG_TYPE_LAP, :units => "putts" });
        _totalPutts = session.createField("total_putts", TOTAL_PUTTS_FIELD_ID, FitContributor.DATA_TYPE_UINT16,
            { :mesgType => FitContributor.MESG_TYPE_SESSION, :units => "putts" });
        setField(_recType, 0);
        setField(_recLat, NO_POSITION);
        setField(_recLon, NO_POSITION);
        setField(_lapPutts, 0);
        setField(_totalPutts, 0);
        updateFields();
        session.start();
        _session = session;
        _startS = Time.now().value();
        _originLat = null;
        _originLon = null;
        detector.throwsOnHole = 0;
        detector.start();
        status = "";
        logEvent("STARTED");
        buzz(200);
        WatchUi.requestUpdate();
    }

    // Brings the throw counts in the activity file up to date.
    private function updateFields() as Void {
        var n = round.throwsThisHole();
        detector.throwsOnHole = n;
        setField(_lapThrows, n - _lapBase < 0 ? 0 : n - _lapBase);
        setField(_totalThrows, round.totalThrows());
        setField(_recHole, round.hole);
        setField(_recThrows, n);
        setField(_lapHole, round.hole);
    }

    // Degrees to FIT semicircles (2^31 per 180 degrees).
    private static function semicircles(deg as Double) as Number {
        return (deg * 2147483648.0d / 180.0d).toNumber();
    }

    private static function setField(field as FitContributor.Field?, value as Number) as Void {
        if (field != null) {
            field.setData(value);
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

    // Seconds since the round started, for the log.
    private function seconds() as Number {
        return Time.now().value() - _startS;
    }

    // "east,north,quality" for the log: whole metres from the round's first
    // fix, which is logged once as O. ",,0" without a fix.
    private function position(fix as Fix?) as String {
        if (fix == null) {
            return ",,0";
        }
        var lat0 = _originLat;
        var lon0 = _originLon;
        if (lat0 == null || lon0 == null) {
            lat0 = fix.lat;
            lon0 = fix.lon;
            _originLat = lat0;
            _originLon = lon0;
            System.println("O," + lat0.format("%.7f") + "," + lon0.format("%.7f"));
        }
        var east = (fix.lon - lon0) * 111320.0d * Math.cos(Math.toRadians(lat0));
        var north = (fix.lat - lat0) * 110574.0d;
        return Math.round(east).toNumber() + "," + Math.round(north).toNumber() + "," + fix.quality;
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

    // Three full-strength pulses and a beep where the watch can beep and
    // its sounds are on, so a detected throw is hard to miss.
    private function alert() as Void {
        if (Attention has :vibrate) {
            Attention.vibrate([
                new Attention.VibeProfile(100, 300),
                new Attention.VibeProfile(0, 150),
                new Attention.VibeProfile(100, 300),
                new Attention.VibeProfile(0, 150),
                new Attention.VibeProfile(100, 300)
            ]);
        }
        if (Attention has :playTone) {
            Attention.playTone(Attention.TONE_LOUD_BEEP);
        }
    }
}
